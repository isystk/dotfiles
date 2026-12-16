---
name: tradingview-capture
description: agent-browser のブラウザで開いたTradingViewを CDP（Chrome DevTools Protocol）で操作し、チャート画面のスクリーンショット（PNG）と短い動画（MP4）を撮るスキル。日付へ移動・ドラッグ・ホイール・キー入力・ボタンのクリック（設定画面の切替など）で、インジケータが見える画面を作ってから撮る。「TradingViewの画面をキャプチャして」「インジケータ表示を撮って」「チャートを過去へ動かして撮影して」「解説動画用にチャート画面を録画して」等の依頼で使用する。チャートの価格データだけが欲しい場合は TradingView MCP（get_historical_data）を使う。
---

# TradingView Capture Skill（CDP直結方式）

## Goal

agent-browser のブラウザ（ログイン保存済みプロファイル）でTradingViewを開いた状態から、チャート画面を操作して、解説動画・記事用の素材（PNG／MP4）を撮る。
価格データの取得ではなく、**画面に映る見た目**（自作インジケータのゾーン・ラベル・ダイアログ等）を撮るためのスキル。

## 方式の概要

1. `agent-browser --headed open https://www.tradingview.com/chart/` で TradingView のチャートを開く。プロファイル（`AGENT_BROWSER_PROFILE`）と起動引数（`AGENT_BROWSER_ARGS=--disable-gpu`）は `~/.setenv.local` の環境変数で渡る
   - 初回、またはログインが切れたときは、社長が agent-browser のブラウザで TradingView にログインする（AI はパスワードを入力しない）。ログインはプロファイルに保存される
2. `scripts/tv.mjs` が CDP へ直結する（依存パッケージなし。Node 22+ の標準 WebSocket を使う）。CDP ポートは起動ごとに変わるため、`--port` 省略時は `agent-browser get cdp-url` から自動取得する
3. 静止画は `Page.captureScreenshot`、動画は `Page.startScreencast` のフレームを ffmpeg で MP4 にする

## コマンド（`node ~/.claude/skills/tradingview-capture/scripts/tv.mjs [--port <CDPポート>] <command>`）

- `targets`: 開いているタブ一覧
- `wake`: 前面化・フォーカスエミュレーション（他のコマンドも自動で実行する）
- `shot <out.png> [--pane] [--scale 2] [--clip x,y,w,h]`: 撮影。`--pane` はチャート領域のみ。`--scale 2` で高解像度
- `goto-date YYYY-MM-DD`: 「日付へ移動」（Alt+G）で過去の日付へ
- `click x y [回数]` / `click-text "文言"`: 座標クリック／画面上の文言でクリック（例: `click-text "OK"`）
- `move x y`: マウスを移動（十字カーソルのツールチップを消すには、右パネル上 `move 1700 700` へ）
- `drag x0 y0 x1 y1` / `wheel x y dx dy`: チャートのパン、価格軸の縮小（価格軸の右端 x≈1465 を縦にドラッグ）
- `key alt+g ctrl+a Enter ...` / `text "文字"`: キー入力・文字入力
- `nav <URL>`: ページ遷移（例: `?symbol=BINANCE:ETHUSDT&interval=240`）
- `eval "<JS>"`: ページ内でJSを評価
- `record <out.mp4> <秒> [fps]`: 画面録画。**録画中に別プロセスで操作する**（例: `(sleep 1; node tv.mjs wheel ...) & node tv.mjs record ...`）

## 既知のハマりどころ（実測。省略しない）

- **右サイドバー等の SVG アイコンが崩れる**: WSL2 の headed Chrome の GPU 描画が原因。`--disable-gpu`（`AGENT_BROWSER_ARGS`）で直る
- **チャート本体が描画されない（スクショが古いまま）**: ウィンドウが背面・他のウィンドウに隠れているとChromeが描画を止める。`tv.mjs` は毎回 `wake`（`/json/activate` ＋ `Page.bringToFront` ＋ `Emulation.setFocusEmulationEnabled` ＋ `Page.setWebLifecycleState active`）を行う。これを入れる前は、画面の気配値だけ動いてチャートが固まり、日付移動・ドラッグ・設定の切替が「効かない」ように見えた。それでも固まる場合は、ユーザーにタブを手動でリロードしてもらう
- **`Page.reload` を送ると、ページが読み込み中のまま止まりスクショが取れなくなることがある**。リロードは使わず、ユーザーに頼む
- **TradingViewは1アカウント1セッション**。Windows 側 Chrome など別のブラウザ／端末で開くと「セッションが切断されました」ダイアログが出てチャートが止まる。ダイアログの「接続」を押すと他方のセッションが切れるため、**押す前に必ずユーザーに確認する**
- 設定ダイアログの変更は「OK」を押すまでチャートに反映されない。確認用に変更した設定は、必ず元に戻す（元の値をダイアログで確認してから戻す）
- 自作Pineインジケータのボックスのラベルは、ボックスの右端の位置に固定される。画面外や端で、ラベルが欠けて見えることがある
- チャートの縦軸の範囲（オートスケール）はボックスを含まないので、価格軸を縮小しないと、現在の価格から離れたゾーンは見えない
- ホストのffmpeg（`/usr/bin/ffmpeg`）で動画化する。スクリーンキャストのフレーム間隔は一定でないため、実時間より再生が速い／遅いことがある。実時間に合わせたい場合は、フレーム数と秒数から `fps` を指定する
- 撮影物は `tmp/{プロジェクト名}/` に出す（Git管理外）
- 座標の例（価格軸 x≈1465、右パネル `move 1700 700`）は Windows 側 Chrome の画面幅での実測値。agent-browser のブラウザ（既定 1280x720）では画面の大きさが異なるので、まず `shot` で撮って位置を確かめてから座標を決める

## 注意（規約・安全）

- TradingViewの利用規約は、自動売買などの用途や、自動でのデータ収集（スクレイピング等）を禁止している。このスキルは、**自分のアカウントの自分の画面を、動画・記事用に撮る用途に限る**。大量・高頻度の取得、データの抽出、自動売買への利用はしない
- TradingViewの内部APIは叩かない（画面の操作と撮影のみ）
- 撮影素材をそのまま公開する場合は、TradingViewの画面の利用条件を別途確認する

## 手順

1. `agent-browser --headed open https://www.tradingview.com/chart/` でチャートを開き、`agent-browser get cdp-url` で接続先が取れることを確認。プロファイルが使われていない（未ログイン）なら、`echo $AGENT_BROWSER_PROFILE` で環境変数を確認する
2. `tv.mjs targets` でチャートのタブがあるか確認
3. `tv.mjs shot /tmp/x.png --pane` で現状を撮り、Readで画像を確認する（セッション切断ダイアログが出ていないか見る）
4. 必要な操作（`goto-date`、`drag`、`click-text` 等）→ 撮影。操作のたびに撮影して確認する
5. 動画が必要な場合は `record` を使う
6. 変更した設定は元に戻す。結果（保存先パス）を報告する。撮影が終わったら `agent-browser close` でブラウザを閉じる
