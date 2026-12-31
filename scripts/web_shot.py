#!/usr/bin/env python3
"""Web ページを画像（PNG）または PDF に保存する。

初回実行時に専用 venv（~/.local/share/web-shot/venv）へ Playwright と Chromium を導入し、
以降はその Python で自分自身を再実行する。
"""
import argparse
import asyncio
import math
import os
import re
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path
from urllib.parse import urlsplit

VENV_DIR = Path(os.environ.get("WEB_SHOT_VENV", Path.home() / ".local" / "share" / "web-shot" / "venv"))
REEXEC_ENV = "WEB_SHOT_VENV_ACTIVE"
LOCAL_HOSTS = {"localhost", "127.0.0.1", "::1"}
UNSUPPORTED_SUFFIXES = {".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".svg"}
DEFAULT_WIDTH = 1280
VIEWPORT_HEIGHT = 800
MOBILE_DEVICE = "iPhone 13"
MAX_PARALLEL = 4
LOAD_TIMEOUT_MS = 30_000
IDLE_TIMEOUT_MS = 5_000
# ページ側の処理が終わらないときに打ち切る、1ページあたりの上限
CAPTURE_TIMEOUT_S = 90
# 無限スクロールのページで終わらなくなるのを防ぐ
MAX_SCROLL_STEPS = 50
# Chromium はこの高さを超えた画像を正しく描画できないことがある
MAX_IMAGE_PX = 16384
PDF_MARGIN_MM = 10
# A4 の幅から左右の余白を除いた長さ（96dpi）
PDF_CONTENT_PX = (210 - PDF_MARGIN_MM * 2) / 25.4 * 96

SCROLL_STEP_JS = """() => {
    window.scrollBy({ top: window.innerHeight, behavior: 'instant' });
    return window.scrollY + window.innerHeight >= document.documentElement.scrollHeight - 1;
}"""


def warn(message):
    print(f"⚠️  {message}", file=sys.stderr)


def normalize_url(raw):
    """スキームの省略を補う（ローカルは http、それ以外は https）。"""
    url = raw.strip()
    if not re.match(r"[A-Za-z][A-Za-z0-9+.-]*://", url):
        is_local = urlsplit(f"//{url}").hostname in LOCAL_HOSTS
        url = f"{'http' if is_local else 'https'}://{url}"
    parts = urlsplit(url)
    if parts.scheme not in ("http", "https") or not parts.hostname:
        raise ValueError(f"URL が正しくありません: {raw!r}")
    return url


def plan_outputs(urls, out, pdf, now):
    """URL ごとの保存先を決める。自動で付ける名前は既存ファイルと重ならないようにする。"""
    suffix = ".pdf" if pdf else ".png"
    out_path = Path(out).expanduser() if out else Path()
    out_suffix = out_path.suffix.lower()

    if out and not out_path.is_dir():
        if out_suffix in UNSUPPORTED_SUFFIXES:
            raise ValueError(f"保存できる形式は .png と .pdf です: {out}")
        if out_suffix in (".png", ".pdf"):
            if len(urls) > 1:
                raise ValueError("URL が複数のときは、-o にフォルダを指定してください")
            if pdf and out_suffix == ".png":
                raise ValueError("--pdf と .png の出力先は同時に指定できません")
            return [out_path]

    outputs = []
    for url in urls:
        host = re.sub(r"[^\w.-]+", "-", urlsplit(url).netloc.rpartition("@")[2]).strip("-")
        base = f"{host}_{now:%Y%m%d-%H%M%S}"
        path = out_path / f"{base}{suffix}"
        number = 2
        while path in outputs or path.exists():
            path = out_path / f"{base}_{number}{suffix}"
            number += 1
        outputs.append(path)
    return outputs


def pdf_scale(width):
    """画面幅のレイアウトのまま A4 に収める倍率（Playwright の許容範囲は 0.1〜2）。"""
    return min(2, max(0.1, PDF_CONTENT_PX / width))


def have_playwright():
    try:
        import playwright.async_api  # noqa: F401
        return True
    except ImportError:
        return False


def ensure_deps():
    """専用 venv に Playwright を導入する。導入済みなら何もしない。"""
    venv_python = VENV_DIR / "bin" / "python"
    if venv_python.exists():
        check = subprocess.run([str(venv_python), "-c", "import playwright.async_api"], capture_output=True)
        if check.returncode == 0:
            return venv_python

    print(f"初回セットアップ: Playwright を {VENV_DIR} にインストールします", file=sys.stderr)
    VENV_DIR.parent.mkdir(parents=True, exist_ok=True)
    if shutil.which("uv"):
        create = ["uv", "venv", "--python", "python3", str(VENV_DIR)]
        install = ["uv", "pip", "install", "--python", str(venv_python), "playwright"]
    else:
        create = [sys.executable, "-m", "venv", str(VENV_DIR)]
        install = [str(venv_python), "-m", "pip", "install", "playwright"]

    # 壊れた venv は作り直す。指定ミスで別のフォルダを消さないよう、venv であることを確かめる
    if VENV_DIR.exists() and any(VENV_DIR.iterdir()):
        if not (VENV_DIR / "pyvenv.cfg").exists():
            sys.exit(f"❌ venv ではないフォルダのため、作り直せません: {VENV_DIR}")
        shutil.rmtree(VENV_DIR)

    # 標準出力には保存結果だけを出す
    if subprocess.run(create, stdout=sys.stderr).returncode != 0:
        sys.exit("❌ venv の作成に失敗しました。uv または python3（venv 対応）を確認してください。")
    if subprocess.run(install, stdout=sys.stderr).returncode != 0:
        sys.exit("❌ Playwright のインストールに失敗しました。")
    return venv_python


def install_browser(python):
    print("Chromium をダウンロードします（初回と Playwright の更新後のみ）", file=sys.stderr)
    command = [str(python), "-m", "playwright", "install", "--only-shell", "chromium"]
    if subprocess.run(command, stdout=sys.stderr).returncode != 0:
        sys.exit("❌ Chromium のダウンロードに失敗しました。")


async def launch_browser(p):
    from playwright.async_api import Error

    try:
        return await p.chromium.launch()
    except Error as e:
        if "Executable doesn't exist" not in str(e):
            raise
    install_browser(sys.executable)
    return await p.chromium.launch()


async def wait_until(page, state, timeout):
    """読み込みを待つ。時間切れなら False を返す。"""
    from playwright.async_api import TimeoutError as PlaywrightTimeout

    try:
        await page.wait_for_load_state(state, timeout=timeout)
        return True
    except PlaywrightTimeout:
        return False


async def scroll_through(page):
    """最下部まで順に表示し、遅延読み込みの画像を読み込ませてから先頭へ戻す。"""
    for _ in range(MAX_SCROLL_STEPS):
        reached_bottom = await page.evaluate(SCROLL_STEP_JS)
        await page.wait_for_timeout(100)
        if reached_bottom:
            break
    else:
        warn(f"ページが長いため、途中までしかスクロールしていません: {page.url}")
    await wait_until(page, "networkidle", IDLE_TIMEOUT_MS)
    await page.evaluate("window.scrollTo({ top: 0, behavior: 'instant' })")
    await page.wait_for_timeout(100)


async def capture(browser, url, path, args, device):
    context = await browser.new_context(**device)
    try:
        page = await context.new_page()
        response = await page.goto(url, wait_until="commit", timeout=LOAD_TIMEOUT_MS)
        if response and response.status >= 400:
            warn(f"HTTP {response.status} が返りました: {url}")
        if await wait_until(page, "load", LOAD_TIMEOUT_MS):
            await wait_until(page, "networkidle", IDLE_TIMEOUT_MS)
        else:
            warn(f"読み込みが終わらないため、表示済みの内容で保存します: {url}")

        if not args.viewport_only:
            await scroll_through(page)
        if args.wait:
            await page.wait_for_timeout(args.wait * 1000)

        path.parent.mkdir(parents=True, exist_ok=True)
        if path.suffix.lower() == ".pdf":
            # 印刷用 CSS ではなく、画面の見た目で保存する
            await page.emulate_media(media="screen")
            margin = dict.fromkeys(("top", "right", "bottom", "left"), f"{PDF_MARGIN_MM}mm")
            await page.pdf(path=path, format="A4", print_background=True, margin=margin,
                           scale=pdf_scale(device["viewport"]["width"]))
        else:
            if not args.viewport_only:
                height = await page.evaluate("document.documentElement.scrollHeight * devicePixelRatio")
                if height > MAX_IMAGE_PX:
                    warn(f"高さが {MAX_IMAGE_PX}px を超えるため、下の方が正しく写らない場合があります"
                         f"（--pdf なら制限なし）: {url}")
            await page.screenshot(path=path, full_page=not args.viewport_only)
    finally:
        await context.close()


async def capture_all(urls, outputs, args):
    """並列で保存し、失敗した件数を返す。"""
    from playwright.async_api import Error, async_playwright

    async with async_playwright() as p:
        try:
            browser = await launch_browser(p)
        except Error as e:
            print(f"❌ ブラウザを起動できませんでした: {e}", file=sys.stderr)
            print(f"   ライブラリ不足の場合: sudo {sys.executable} -m playwright install-deps chromium", file=sys.stderr)
            return len(urls)

        device = (dict(p.devices[MOBILE_DEVICE]) if args.mobile
                  else {"viewport": {"width": args.width or DEFAULT_WIDTH, "height": VIEWPORT_HEIGHT}})
        limit = asyncio.Semaphore(MAX_PARALLEL)

        async def run(url, path):
            async with limit:
                try:
                    await asyncio.wait_for(capture(browser, url, path, args, device), CAPTURE_TIMEOUT_S + args.wait)
                except asyncio.TimeoutError:
                    print(f"❌ 時間切れのため保存できませんでした: {url}", file=sys.stderr)
                    return False
                except (Error, OSError) as e:
                    print(f"❌ 保存に失敗しました: {url}: {str(e).splitlines()[0]}", file=sys.stderr)
                    return False
                print(f"✅ 保存: {path.resolve()}", flush=True)
                return True

        results = await asyncio.gather(*(run(u, o) for u, o in zip(urls, outputs)))
        await browser.close()
    return results.count(False)


def positive_int(value):
    number = int(value)
    if number < 1:
        raise argparse.ArgumentTypeError("1 以上で指定してください")
    return number


def seconds(value):
    number = float(value)
    if not math.isfinite(number) or number < 0:
        raise argparse.ArgumentTypeError("0 以上の秒数で指定してください")
    return number


def main():
    parser = argparse.ArgumentParser(prog="run web-shot", description="Web ページを画像（PNG）または PDF に保存する")
    parser.add_argument("urls", nargs="*", metavar="URL", help="保存するページ（https:// は省略可。複数指定可）")
    parser.add_argument("-o", "--out", help="出力ファイル（.png / .pdf）またはフォルダ（省略時はカレント）")
    parser.add_argument("--pdf", action="store_true", help="PDF（A4）で保存する")
    size = parser.add_mutually_exclusive_group()
    size.add_argument("-w", "--width", type=positive_int, help=f"画面幅（既定 {DEFAULT_WIDTH}）")
    size.add_argument("--mobile", action="store_true", help=f"スマホ表示で保存する（{MOBILE_DEVICE} 相当）")
    parser.add_argument("--viewport-only", action="store_true", help="ページ全体ではなく、最初に見える範囲だけを保存する")
    parser.add_argument("--wait", type=seconds, default=0, metavar="秒", help="保存前に追加で待つ秒数")
    parser.add_argument("--setup", action="store_true", help="Playwright と Chromium の導入だけ行う")
    args = parser.parse_intermixed_args()

    if args.setup:
        install_browser(ensure_deps())
        print("✅ セットアップ完了", file=sys.stderr)
        return
    if not args.urls:
        parser.error("URL を指定してください（例: run web-shot https://example.com）")
    try:
        urls = [normalize_url(u) for u in args.urls]
        outputs = plan_outputs(urls, args.out, args.pdf, datetime.now())
    except ValueError as e:
        parser.error(str(e))
    if args.viewport_only and outputs[0].suffix.lower() == ".pdf":
        parser.error("--viewport-only は PDF では使えません")

    if not have_playwright():
        if os.environ.get(REEXEC_ENV) == "1":
            sys.exit("❌ Playwright を読み込めません。`run web-shot --setup` を試してください。")
        venv_python = ensure_deps()
        os.environ[REEXEC_ENV] = "1"
        os.execv(str(venv_python), [str(venv_python), str(Path(__file__).resolve()), *sys.argv[1:]])

    sys.exit(1 if asyncio.run(capture_all(urls, outputs, args)) else 0)


if __name__ == "__main__":
    main()
