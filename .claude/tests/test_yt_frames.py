"""scripts/yt_frames.py のテスト（ffmpeg で作った動画を実際に処理する）。"""
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[2] / "scripts" / "yt_frames.py"
LINE_RE = re.compile(r"^\[(\d+):(\d\d)\] (.+\.jpg)$", re.M)


def make_video(path, colors, seconds):
    """colors の色を seconds 秒ずつ並べた動画を作る。"""
    cmd = ["ffmpeg", "-loglevel", "error", "-y"]
    for color in colors:
        cmd += ["-f", "lavfi", "-i", f"color=c={color}:s=320x240:r=10:d={seconds}"]
    cmd += ["-filter_complex", f"concat=n={len(colors)}:v=1:a=0", "-pix_fmt", "yuv420p", str(path)]
    subprocess.run(cmd, check=True)


@unittest.skipUnless(shutil.which("ffmpeg") and shutil.which("ffprobe"), "ffmpeg が必要")
class YtFramesTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        self.video = self.tmp / "in.mp4"
        self.out = self.tmp / "out"

    def run_script(self, *args):
        return subprocess.run([sys.executable, str(SCRIPT), *args], capture_output=True, text=True)

    def frames(self, *args):
        proc = self.run_script(str(self.video), "-o", str(self.out), *args)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        return [(int(m) * 60 + int(s), Path(p)) for m, s, p in LINE_RE.findall(proc.stdout)]

    def test_場面の切り替わりごとに時刻と画像を出力する(self):
        make_video(self.video, ["red", "green", "blue"], 4)
        result = self.frames()
        self.assertEqual([t for t, _ in result], [0, 4, 8])
        self.assertTrue(all(p.is_file() for _, p in result))

    def test_変化のない動画は1枚にまとめる(self):
        make_video(self.video, ["red"], 20)
        self.assertEqual(len(self.frames()), 1)

    def test_上限を超える場合は均等に間引く(self):
        make_video(self.video, ["red", "green", "blue", "yellow", "black", "white"], 2)
        result = self.frames("-n", "3")
        self.assertEqual(len(result), 3)
        self.assertEqual((result[0][0], result[-1][0]), (0, 10))
        self.assertEqual(len(list(self.out.glob("frame_*.jpg"))), 3)

    def test_範囲指定では元動画の時刻を出力する(self):
        make_video(self.video, ["red", "green", "blue"], 4)
        self.assertEqual([t for t, _ in self.frames("--start", "0:04", "--end", "8")], [4])

    def test_再実行で前回の画像を残さない(self):
        make_video(self.video, ["red", "green", "blue"], 4)
        self.frames()
        self.frames("-n", "1")
        self.assertEqual(len(list(self.out.glob("frame_*.jpg"))), 1)

    def test_存在しないファイルはエラー(self):
        proc = self.run_script(str(self.tmp / "none.mp4"))
        self.assertEqual(proc.returncode, 1)
        self.assertIn("見つかりません", proc.stderr)


if __name__ == "__main__":
    unittest.main()
