#!/usr/bin/env python3
"""Colab の GPU で Wan2.2 TI2V-5B の動画を生成してダウンロードする。"""
import argparse
import json
import random
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

REMOTE_SCRIPT = Path(__file__).with_name("remote_wan22.py")
DEFAULT_NEGATIVE = "low quality, blurry, static, distorted, watermark, subtitles, text"
FPS = 24


def frames(seconds):
    """Wan のフレーム数は 4n+1。"""
    return round(seconds * FPS / 4) * 4 + 1


def parse_args():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prompt", action="append", required=True, help="英語推奨。複数指定可")
    parser.add_argument("--negative", default=DEFAULT_NEGATIVE)
    parser.add_argument("--width", type=int, default=1280)
    parser.add_argument("--height", type=int, default=704)
    parser.add_argument("--seconds", type=float, default=2)
    parser.add_argument("--steps", type=int, default=20)
    parser.add_argument("--seed", type=int, help="省略時はランダム")
    parser.add_argument("--gpu", default="T4", choices=["T4", "L4", "G4", "H100", "A100"])
    parser.add_argument("--out", type=Path, default=Path.home() / "Videos/colab-video-gen")
    parser.add_argument("--auth", default="adc", choices=["adc", "oauth2"])
    args = parser.parse_args()
    if args.width % 32 or args.height % 32 or min(args.width, args.height) < 32:
        parser.error("--width と --height は32の倍数")
    if args.seconds <= 0 or args.steps < 1:
        parser.error("--seconds と --steps は正の値")
    return args


def main():
    args = parse_args()
    config = {
        "prompts": args.prompt,
        "negative": args.negative,
        "width": args.width,
        "height": args.height,
        "length": frames(args.seconds),
        "steps": args.steps,
        "seed": args.seed if args.seed is not None else random.randrange(2**32),
    }
    session = f"vidgen-{time.strftime('%Y%m%d-%H%M%S')}"
    colab = ["colab", f"--auth={args.auth}"]
    args.out.mkdir(parents=True, exist_ok=True)
    print(f"seed: {config['seed']}", flush=True)

    # kill されても finally で VM を止める
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    signal.signal(signal.SIGHUP, lambda *_: sys.exit(129))

    failed = False
    created = False
    try:
        subprocess.run([*colab, "new", "-s", session, "--gpu", args.gpu], check=True)
        created = True
        with tempfile.TemporaryDirectory() as tmp:
            script = Path(tmp) / "remote.py"
            header = f"import json\nCONFIG = json.loads({json.dumps(config)!r})\n"
            script.write_text(header + REMOTE_SCRIPT.read_text())
            # --timeout は「無出力の秒数」。モデル取得中は出力がないため長めにする
            subprocess.run([*colab, "exec", "-s", session, "-f", str(script), "--timeout", "1800"],
                           check=True)
        for index in range(len(args.prompt)):
            local = args.out / f"{session}_{index}.mp4"
            subprocess.run([*colab, "download", "-s", session, f"/content/out/clip{index}.mp4", str(local)],
                           check=True)
            print(f"保存: {local}", flush=True)
    except subprocess.CalledProcessError as error:
        failed = True
        print(f"失敗: colab {error.cmd[2]} (終了コード {error.returncode})", file=sys.stderr)
    finally:
        stop = [*colab, "stop", "-s", session]
        # new が途中で中断しても VM が残り得るため、停止は常に試す
        if subprocess.run(stop).returncode != 0:
            failed = True
            if created:
                print(f"停止を確認できません。手動で実行: {' '.join(stop)}", file=sys.stderr)
            else:
                print(f"確保が完了していません。残りがないか確認: {' '.join(colab)} sessions", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
