#!/usr/bin/env python3
"""音声・動画ファイルをローカル Whisper（faster-whisper）で文字起こしする。

初回実行時に専用 venv（~/.local/share/transcribe/venv）へ faster-whisper を導入し、
以降はその Python で自分自身を再実行する。
"""
import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

VENV_DIR = Path(os.environ.get("TRANSCRIBE_VENV", Path.home() / ".local" / "share" / "transcribe" / "venv"))
MODEL_DIR = Path(os.environ.get("TRANSCRIBE_MODEL_DIR", Path.home() / ".cache" / "transcribe" / "models"))
REEXEC_ENV = "TRANSCRIBE_VENV_ACTIVE"
DEFAULT_MODEL = "small"
DEFAULT_LANGUAGE = "ja"
# faster-whisper 1.2.1 は av.open(metadata_errors=...) を使うが av 19 で廃止されたため av<19 に固定する
INSTALL_SPECS = ["faster-whisper", "av<19"]
DEP_CHECK = (
    "import faster_whisper; "
    "from importlib.metadata import version; "
    "assert int(version('av').split('.')[0]) < 19"
)


def have_faster_whisper():
    try:
        import faster_whisper  # noqa: F401
        return True
    except ImportError:
        return False


def ensure_deps():
    """専用 venv に faster-whisper を導入する。導入済みなら何もしない。"""
    venv_python = VENV_DIR / "bin" / "python"
    if venv_python.exists():
        check = subprocess.run([str(venv_python), "-c", DEP_CHECK], capture_output=True)
        if check.returncode == 0:
            return venv_python

    print(f"初回セットアップ: faster-whisper を {VENV_DIR} にインストールします（数分かかります）", file=sys.stderr)
    VENV_DIR.parent.mkdir(parents=True, exist_ok=True)

    if shutil.which("uv"):
        if not venv_python.exists():
            run = subprocess.run(["uv", "venv", "--python", "python3", str(VENV_DIR)])
            if run.returncode != 0:
                print("❌ venv の作成に失敗しました（uv venv）", file=sys.stderr)
                sys.exit(1)
        install = subprocess.run(["uv", "pip", "install", "--python", str(venv_python), *INSTALL_SPECS])
    else:
        if not venv_python.exists():
            run = subprocess.run([sys.executable, "-m", "venv", str(VENV_DIR)])
            if run.returncode != 0:
                print("❌ venv の作成に失敗しました（python3 -m venv）", file=sys.stderr)
                sys.exit(1)
        install = subprocess.run([str(venv_python), "-m", "pip", "install", *INSTALL_SPECS])

    if install.returncode != 0 or not venv_python.exists():
        print("❌ faster-whisper のインストールに失敗しました。", file=sys.stderr)
        print("   uv または python3（venv 対応）を確認してください。", file=sys.stderr)
        sys.exit(1)
    print("✅ セットアップ完了", file=sys.stderr)
    return venv_python


def fmt_ts(seconds, srt=False):
    """秒数を [mm:ss] 用（srt=True なら SRT の HH:MM:SS,mmm 用）に整形する。"""
    ms = int(round(seconds * 1000))
    h, rem = divmod(ms, 3600000)
    m, rem = divmod(rem, 60000)
    s, ms = divmod(rem, 1000)
    if srt:
        return f"{h:02d}:{m:02d}:{s:02d},{ms:03d}"
    if h:
        return f"{h}:{m:02d}:{s:02d}"
    return f"{m:02d}:{s:02d}"


def to_srt(segments):
    lines = []
    for i, (start, end, text) in enumerate(segments, 1):
        lines.append(str(i))
        lines.append(f"{fmt_ts(start, srt=True)} --> {fmt_ts(end, srt=True)}")
        lines.append(text)
        lines.append("")
    return "\n".join(lines)


def collect_inputs(raw_paths):
    files = []
    for raw in raw_paths:
        path = Path(raw).expanduser()
        if path.is_file():
            files.append(path)
        elif path.exists():
            print(f"⚠️  ファイルではありません: {path}", file=sys.stderr)
        else:
            print(f"⚠️  見つかりません: {path}", file=sys.stderr)
    return files


def format_duration(seconds):
    seconds = int(seconds or 0)
    m, s = divmod(seconds, 60)
    return f"{m}分{s:02d}秒"


def main():
    parser = argparse.ArgumentParser(
        prog="run transcribe",
        description="音声・動画ファイルをローカル Whisper（faster-whisper）で文字起こしする",
    )
    parser.add_argument("inputs", nargs="*", help="音声・動画ファイル（wav / mp3 / m4a / mp4 など）")
    parser.add_argument("-o", "--out", help="出力先ディレクトリ（省略時は入力ファイルと同じ場所）")
    parser.add_argument("--srt", action="store_true", help="SRT 字幕ファイル（<名前>.srt）も出力する")
    parser.add_argument("-m", "--model", default=DEFAULT_MODEL,
                        help=f"Whisper モデル（tiny / base / small / medium / large-v3 など。既定 {DEFAULT_MODEL}）")
    parser.add_argument("-l", "--language", default=DEFAULT_LANGUAGE,
                        help=f"言語コード（既定 {DEFAULT_LANGUAGE}。auto で自動判定）")
    parser.add_argument("--setup", action="store_true", help="依存（faster-whisper）のインストールだけ行う")
    args = parser.parse_args()

    if args.setup:
        ensure_deps()
        return

    if not args.inputs:
        parser.error("入力ファイルを指定してください（例: run transcribe rec.wav）")

    if not have_faster_whisper():
        if os.environ.get(REEXEC_ENV) == "1":
            print("❌ faster_whisper を読み込めません。`run transcribe --setup` を試してください。", file=sys.stderr)
            sys.exit(1)
        venv_python = ensure_deps()
        os.environ[REEXEC_ENV] = "1"
        os.execv(str(venv_python), [str(venv_python), str(Path(__file__).resolve()), *sys.argv[1:]])

    files = collect_inputs(args.inputs)
    if not files:
        print("❌ 文字起こしできるファイルがありません。", file=sys.stderr)
        sys.exit(1)

    out_dir = Path(args.out).expanduser() if args.out else None
    if out_dir:
        out_dir.mkdir(parents=True, exist_ok=True)

    from faster_whisper import WhisperModel

    print(f"モデルを読み込み中: {args.model}（初回はダウンロードで時間がかかります）", file=sys.stderr)
    model = WhisperModel(args.model, device="cpu", compute_type="int8", download_root=str(MODEL_DIR))
    language = None if args.language == "auto" else args.language

    exit_code = 0
    for path in files:
        print(f"\n文字起こし中: {path}", file=sys.stderr)
        try:
            segments_iter, info = model.transcribe(
                str(path), language=language, vad_filter=True, beam_size=5,
            )
            if info.duration:
                print(f"長さ: {format_duration(info.duration)} / 検出言語: {info.language}", file=sys.stderr)
            segments = []
            for seg in segments_iter:
                text = seg.text.strip()
                if not text:
                    continue
                segments.append((seg.start, seg.end, text))
                print(f"[{fmt_ts(seg.start)}] {text}", flush=True)
        except Exception as e:
            print(f"❌ 文字起こしに失敗しました: {path}: {e}", file=sys.stderr)
            exit_code = 1
            continue

        dest_dir = out_dir or path.parent
        txt_path = dest_dir / f"{path.stem}.txt"
        txt_path.write_text("\n".join(text for _, _, text in segments) + ("\n" if segments else ""), encoding="utf-8")
        print(f"✅ 保存: {txt_path}")
        if args.srt:
            srt_path = dest_dir / f"{path.stem}.srt"
            srt_path.write_text(to_srt(segments), encoding="utf-8")
            print(f"✅ 保存: {srt_path}")

    sys.exit(exit_code)


if __name__ == "__main__":
    main()
