#!/usr/bin/env python3
"""PC のスピーカー出力（システム音声）を録音する。

Windows の WASAPI loopback を、WSL から powershell.exe 経由で呼び出す。
PowerShell の Add-Type で C# を埋め込み、Core Audio COM を直接使う（exe・DLL の追加は不要）。
停止方法は「秒数指定」「停止ファイル（run audio-rec stop）」「Ctrl+C」。
Mac は未対応。
"""
import argparse
import os
import platform
import shutil
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

WORK_NAME = "audio-rec"
STOP_TIMEOUT = 20  # 停止要求後、powershell の終了を待つ秒数

# PowerShell 側スクリプト。日本語はエンコーディングで壊れるので ASCII のみ。
REC_PS1 = r"""param(
    [double]$Seconds = 0,
    [string]$Out,
    [string]$StopFile,
    [string]$Status,
    [string]$Mic = ''
)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

public static class LoopbackRecorder
{
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    class MMDeviceEnumeratorComObject { }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator
    {
        [PreserveSig] int EnumAudioEndpoints(int dataFlow, int stateMask, out IntPtr devices);
        [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice
    {
        [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams,
            [MarshalAs(UnmanagedType.IUnknown)] out object iface);
    }

    [ComImport, Guid("1CB9AD4C-DBFA-4C32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioClient
    {
        [PreserveSig] int Initialize(int shareMode, int streamFlags, long bufferDuration, long periodicity,
            IntPtr format, IntPtr sessionGuid);
        [PreserveSig] int GetBufferSize(out uint frames);
        [PreserveSig] int GetStreamLatency(out long latency);
        [PreserveSig] int GetCurrentPadding(out uint padding);
        [PreserveSig] int IsFormatSupported(int shareMode, IntPtr format, out IntPtr closest);
        [PreserveSig] int GetMixFormat(out IntPtr format);
        [PreserveSig] int GetDevicePeriod(out long defaultPeriod, out long minPeriod);
        [PreserveSig] int Start();
        [PreserveSig] int Stop();
        [PreserveSig] int Reset();
        [PreserveSig] int SetEventHandle(IntPtr handle);
        [PreserveSig] int GetService(ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object service);
    }

    [ComImport, Guid("C8ADBD64-E71E-48A0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioCaptureClient
    {
        [PreserveSig] int GetBuffer(out IntPtr data, out int frames, out int flags, out long devicePos, out long qpcPos);
        [PreserveSig] int ReleaseBuffer(int frames);
        [PreserveSig] int GetNextPacketSize(out int frames);
    }

    const int AUDCLNT_STREAMFLAGS_LOOPBACK = 0x00020000;
    const int AUDCLNT_BUFFERFLAGS_SILENT = 0x2;

    static void Check(int hr, string what)
    {
        if (hr < 0) throw new Exception(what + " failed: 0x" + hr.ToString("X8"));
    }

    class Channel
    {
        string name;
        IAudioClient client;
        IAudioCaptureClient cap;
        FileStream fs;
        int blockAlign, sampleRate;
        long framesWritten, dataSizePos, gapLimit;
        byte[] zeros = new byte[65536];
        bool started;

        public Channel(int dataFlow, bool loopback, string path, string name)
        {
            this.name = name;
            try
            {
                IMMDeviceEnumerator en = (IMMDeviceEnumerator)new MMDeviceEnumeratorComObject();
                IMMDevice dev;
                Check(en.GetDefaultAudioEndpoint(dataFlow, 0, out dev), "GetDefaultAudioEndpoint");

                Guid iidClient = new Guid("1CB9AD4C-DBFA-4C32-B178-C2F568A703B2");
                object o;
                Check(dev.Activate(ref iidClient, 23, IntPtr.Zero, out o), "Activate");
                client = (IAudioClient)o;

                IntPtr pFmt;
                Check(client.GetMixFormat(out pFmt), "GetMixFormat");
                blockAlign = Marshal.ReadInt16(pFmt, 12);
                sampleRate = Marshal.ReadInt32(pFmt, 4);
                int fmtSize = 18 + (ushort)Marshal.ReadInt16(pFmt, 16);
                byte[] fmt = new byte[fmtSize];
                Marshal.Copy(pFmt, fmt, 0, fmtSize);

                int flags = loopback ? AUDCLNT_STREAMFLAGS_LOOPBACK : 0;
                Check(client.Initialize(0, flags, 10000000L, 0, pFmt, IntPtr.Zero), "Initialize");
                Marshal.FreeCoTaskMem(pFmt);

                Guid iidCap = new Guid("C8ADBD64-E71E-48A0-A4DE-185C395CD317");
                Check(client.GetService(ref iidCap, out o), "GetService");
                cap = (IAudioCaptureClient)o;

                gapLimit = sampleRate / 10;   // 100ms
                fs = new FileStream(path, FileMode.Create, FileAccess.ReadWrite, FileShare.Read);
                BinaryWriter w = new BinaryWriter(fs);
                w.Write(new byte[] { 0x52, 0x49, 0x46, 0x46 });   // RIFF
                w.Write((uint)0);
                w.Write(new byte[] { 0x57, 0x41, 0x56, 0x45 });   // WAVE
                w.Write(new byte[] { 0x66, 0x6D, 0x74, 0x20 });   // fmt
                w.Write((uint)fmtSize);
                w.Write(fmt);
                w.Write(new byte[] { 0x64, 0x61, 0x74, 0x61 });   // data
                dataSizePos = fs.Position;
                w.Write((uint)0);
            }
            catch (Exception e)
            {
                Close();
                throw new Exception(name + ": " + e.Message);
            }
        }

        public void Start()
        {
            Check(client.Start(), name + " Start");
            started = true;
        }

        public void Pump()
        {
            int packet;
            Check(cap.GetNextPacketSize(out packet), "GetNextPacketSize");
            while (packet != 0)
            {
                IntPtr data; int frames; int flags; long dp; long qp;
                Check(cap.GetBuffer(out data, out frames, out flags, out dp, out qp), "GetBuffer");
                int bytes = frames * blockAlign;
                if ((flags & AUDCLNT_BUFFERFLAGS_SILENT) != 0 || data == IntPtr.Zero)
                {
                    WriteZeros((long)bytes);
                }
                else
                {
                    byte[] buf = new byte[bytes];
                    Marshal.Copy(data, buf, 0, bytes);
                    fs.Write(buf, 0, bytes);
                }
                framesWritten += frames;
                Check(cap.ReleaseBuffer(frames), "ReleaseBuffer");
                Check(cap.GetNextPacketSize(out packet), "GetNextPacketSize");
            }
        }

        // loopback is silent-by-absence: fill gaps so length matches wall clock
        public void FillGap(double elapsedSec, bool final)
        {
            long expected = (long)(elapsedSec * sampleRate);
            long gap = expected - framesWritten;
            if (gap > (final ? 0 : gapLimit))
            {
                WriteZeros(gap * blockAlign);
                framesWritten += gap;
            }
        }

        void WriteZeros(long bytes)
        {
            while (bytes > 0)
            {
                int n = (int)Math.Min((long)zeros.Length, bytes);
                fs.Write(zeros, 0, n);
                bytes -= n;
            }
        }

        public void Close()
        {
            if (started) { try { client.Stop(); } catch (Exception) { } started = false; }
            if (fs != null)
            {
                BinaryWriter w = new BinaryWriter(fs);
                fs.Flush();
                fs.Seek(4, SeekOrigin.Begin);
                w.Write((uint)(fs.Length - 8));
                fs.Seek(dataSizePos, SeekOrigin.Begin);
                w.Write((uint)(framesWritten * blockAlign));
                w.Flush();
                fs.Dispose();
                fs = null;
            }
        }
    }

    public static void Run(double seconds, string outPath, string stopFile, string micPath)
    {
        Channel spk = null, mic = null;
        try
        {
            spk = new Channel(0, true, outPath, "speaker");
            if (!string.IsNullOrEmpty(micPath)) mic = new Channel(1, false, micPath, "mic");
            spk.Start();
            if (mic != null) mic.Start();
            Stopwatch sw = Stopwatch.StartNew();
            while (true)
            {
                if (File.Exists(stopFile)) break;
                if (seconds > 0 && sw.Elapsed.TotalSeconds >= seconds) break;
                spk.Pump();
                spk.FillGap(sw.Elapsed.TotalSeconds, false);
                if (mic != null) { mic.Pump(); mic.FillGap(sw.Elapsed.TotalSeconds, false); }
                Thread.Sleep(10);
            }
            double total = sw.Elapsed.TotalSeconds;
            spk.Pump();
            spk.FillGap(total, true);
            if (mic != null) { mic.Pump(); mic.FillGap(total, true); }
        }
        finally
        {
            if (spk != null) spk.Close();
            if (mic != null) mic.Close();
        }
    }
}
'@
try {
    [LoopbackRecorder]::Run($Seconds, $Out, $StopFile, $Mic)
    'OK' | Set-Content -Path $Status -Encoding ascii
} catch {
    $_.Exception.Message | Set-Content -Path $Status -Encoding utf8
}
"""


def win_path(cmd_list):
    out = subprocess.run(cmd_list, capture_output=True, timeout=30, stdin=subprocess.DEVNULL)
    data = out.stdout
    # PowerShell 5.1 はリダイレクト時に UTF-8 で出力しないことがあるため、
    # 日本語 Windows のコードページ（cp932）でも読み直す
    for enc in ("utf-8", "cp932"):
        try:
            return data.decode(enc).strip()
        except (UnicodeDecodeError, LookupError):
            pass
    return data.decode("utf-8", "replace").strip()


def win_to_wsl(path):
    out = subprocess.run(["wslpath", "-u", path], capture_output=True, timeout=15)
    return out.stdout.decode("utf-8", "replace").strip()


def work_dirs():
    """作業ディレクトリ（Windows 形式, WSL 形式）を返す。取得できなければ (None, None)。"""
    temp = win_path(["powershell.exe", "-NoProfile", "-Command",
                     "[Console]::OutputEncoding=[Text.Encoding]::UTF8; $env:TEMP"])
    if not temp:
        return None, None
    win = temp.rstrip("\\") + "\\" + WORK_NAME
    wsl = win_to_wsl(win)
    if not wsl.startswith("/mnt/"):
        return None, None
    Path(wsl).mkdir(parents=True, exist_ok=True)
    return win, wsl


def dir_writable(d):
    """d（未作成なら最も近い既存の親）に書き込めるか。"""
    d = Path(d).resolve()
    while not d.exists() and d != d.parent:
        d = d.parent
    return os.access(d, os.W_OK | os.X_OK)


def duration_text(path):
    if not shutil.which("ffprobe"):
        return ""
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration",
         "-of", "default=nw=1:nk=1", str(path)],
        capture_output=True, stdin=subprocess.DEVNULL,
    )
    try:
        return "%.1f 秒" % float(out.stdout.decode().strip())
    except ValueError:
        return ""


def preflight():
    if platform.system() == "Darwin":
        print("❌ Mac は未対応です（システム音声の録音には BlackHole 等の仮想デバイスが必要）。")
        sys.exit(1)
    if not shutil.which("powershell.exe"):
        print("❌ powershell.exe が見つかりません。Windows（WSL）でのみ使えます。")
        sys.exit(1)


def cmd_stop():
    preflight()
    win, wsl = work_dirs()
    if not wsl:
        print("❌ Windows の TEMP を取得できません。")
        sys.exit(1)
    (Path(wsl) / "stop").write_text("stop")
    print("停止を要求しました。")


def cmd_record(args):
    preflight()
    if not shutil.which("ffmpeg"):
        print("❌ ffmpeg が必要です（形式変換に使用）。")
        sys.exit(1)

    if args.output:
        output = Path(args.output).expanduser()
    else:
        output = Path("rec-%s.wav" % datetime.now().strftime("%Y%m%d-%H%M%S"))
        if not dir_writable(output.parent):
            output = Path.home() / output.name
            print(f"ℹ️  カレントに書き込めないため {output.parent} に保存します。")
    if not dir_writable(output.parent):
        print(f"❌ 保存先に書き込めません: {output.resolve().parent}（録音前に中止）")
        sys.exit(1)
    ext = output.suffix.lower()
    if ext not in (".wav", ".mp3"):
        print("❌ 出力は .wav または .mp3 を指定してください。")
        sys.exit(1)
    if args.seconds is not None and args.seconds <= 0:
        print("❌ --seconds は 1 以上で指定してください。")
        sys.exit(1)

    win, wsl = work_dirs()
    if not wsl:
        print("❌ Windows の TEMP を取得できません。")
        sys.exit(1)
    work = Path(wsl)
    stop_file = work / "stop"
    status_file = work / "status.txt"
    capture = work / "capture.wav"
    mic_file = work / "mic.wav"
    ps1 = work / "rec.ps1"
    for f in (stop_file, status_file, capture, mic_file):
        f.unlink(missing_ok=True)
    ps1.write_text(REC_PS1, encoding="ascii")

    cmd = [
        "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass",
        "-File", win + "\\rec.ps1",
        "-Seconds", str(args.seconds or 0),
        "-Out", win + "\\capture.wav",
        "-StopFile", win + "\\stop",
        "-Status", win + "\\status.txt",
    ]
    if args.mic:
        cmd += ["-Mic", win + "\\mic.wav"]
    # stdin を閉じ、新セッションで起動: Ctrl+C を子に直撃させず、WAV ヘッダの確定を待てるようにする
    proc = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL, start_new_session=True)

    limit = f"/{args.seconds}秒" if args.seconds else "（停止: Ctrl+C か run audio-rec stop）"
    print(f"🎙  録音中（{'スピーカー＋マイク' if args.mic else 'スピーカー'}）{limit}")
    start = time.monotonic()
    interrupted = False
    try:
        while proc.poll() is None:
            elapsed = time.monotonic() - start
            print(f"\r  {int(elapsed)} 秒", end="", flush=True)
            if args.seconds and elapsed > args.seconds + STOP_TIMEOUT:
                proc.kill()
                break
            time.sleep(0.5)
    except KeyboardInterrupt:
        interrupted = True
    print()

    if interrupted:
        stop_file.write_text("stop")
        try:
            proc.wait(timeout=STOP_TIMEOUT)
        except subprocess.TimeoutExpired:
            proc.kill()

    if not status_file.is_file():
        print("❌ 録音が異常終了しました（結果ファイルなし）。")
        sys.exit(1)
    status = status_file.read_text(encoding="utf-8-sig", errors="replace").strip()
    if status != "OK":
        print(f"❌ 録音に失敗しました: {status}")
        sys.exit(1)

    output.parent.mkdir(parents=True, exist_ok=True)
    if ext == ".wav":
        codec = ["-c:a", "pcm_s16le"]
    else:
        codec = ["-c:a", "libmp3lame", "-q:a", "2"]
    if args.mic:
        # normalize=0 で双方の音量を保ち、alimiter で重なったときの音割れを抑える
        src = ["-i", str(capture), "-i", str(mic_file), "-filter_complex",
               "[0:a][1:a]amix=inputs=2:duration=longest:normalize=0,alimiter=limit=0.95[a]",
               "-map", "[a]"]
    else:
        src = ["-i", str(capture)]
    conv = subprocess.run(
        ["ffmpeg", "-nostdin", "-loglevel", "error", "-y", *src, *codec, str(output)],
        capture_output=True, text=True,
    )
    if conv.returncode != 0:
        print(f"❌ 変換に失敗しました: {conv.stderr.strip()}")
        print(f"   生データ: {capture}")
        sys.exit(1)

    for f in (capture, mic_file, stop_file, status_file):
        f.unlink(missing_ok=True)
    print(f"✅ 保存: {output.resolve()} {duration_text(output)}".rstrip())


def main():
    # "stop" は argparse の位置引数と衝突するので先に判定する
    if len(sys.argv) == 2 and sys.argv[1] == "stop":
        cmd_stop()
        return

    parser = argparse.ArgumentParser(
        prog="run audio-rec",
        description="PC のスピーカー出力（システム音声）を録音する（Windows/WSL）。"
                    " 停止は -s 秒数 / Ctrl+C / 別端末で `run audio-rec stop`。--mic で自分の声も合成。",
    )
    parser.add_argument("output", nargs="?", help="出力ファイル（.wav / .mp3）。省略時は rec-日時.wav")
    parser.add_argument("-m", "--mic", action="store_true",
                        help="既定のマイクも同時に録音して合成する（会議向け。スピーカー出力だと相手の声が"
                             "マイクにも回り込むため、ヘッドホン推奨）")
    parser.add_argument("-s", "--seconds", type=float, help="録音する秒数（省略時は停止するまで）")
    cmd_record(parser.parse_args())


if __name__ == "__main__":
    main()
