#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["librosa"]
# ///
"""BGM の拍を librosa で推定し、拍の時刻（秒）の配列を JSON に書き出す。

使い方: run beats <BGM> <出力.json>
"""

import json
import sys

import librosa
import numpy as np

FPS = 30


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    src, dst = sys.argv[1:]
    samples, rate = librosa.load(src)
    tempo, beats = librosa.beat.beat_track(y=samples, sr=rate, units="time")
    if len(beats) < 2:
        sys.exit(f"拍を検出できませんでした: {src}")
    with open(dst, "w", encoding="utf-8") as f:
        json.dump([round(float(t), 3) for t in beats], f)
    print(f"BPM {float(np.atleast_1d(tempo)[0]):.1f} / 拍 {len(beats)} / 平均間隔 {np.diff(beats).mean() * FPS:.2f} frame（{FPS}fps）")


if __name__ == "__main__":
    main()
