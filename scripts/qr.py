#!/usr/bin/env python3
"""文字列や URL から QR コードを生成する。

出力ファイルを指定すると画像（拡張子で PNG / SVG などを判別）を保存し、
省略すると端末に表示する。
"""
import argparse
import sys
from pathlib import Path

try:
    import segno
except ImportError:
    print("❌ segno が未インストールです。次のコマンドで導入してください:")
    print("   python3 -m pip install segno")
    sys.exit(1)

DEFAULT_SCALE = 10


def main():
    parser = argparse.ArgumentParser(prog="run qr", description="文字列や URL から QR コードを生成する")
    parser.add_argument("text", help="QR コードにする文字列・URL")
    parser.add_argument("output", nargs="?", help="出力ファイル（.png / .svg）。省略すると端末に表示")
    parser.add_argument("-s", "--scale", type=int, default=DEFAULT_SCALE,
                        help=f"1 モジュールの大きさ（既定 {DEFAULT_SCALE}）")
    args = parser.parse_args()

    if not args.text:
        parser.error("文字列が空です")
    if args.scale < 1:
        parser.error("--scale は 1 以上で指定してください")

    try:
        qr = segno.make_qr(args.text)
        if args.output is None:
            qr.terminal(compact=True)
            return
        output = Path(args.output).expanduser()
        qr.save(str(output), scale=args.scale)
    except (ValueError, OSError) as e:
        print(f"❌ エラー: {e}", file=sys.stderr)
        sys.exit(1)
    print(f"✅ QRコードを作成しました: {output}")


if __name__ == "__main__":
    main()
