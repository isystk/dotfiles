---
name: character-maker
description: 解説動画・ブログ・資料で使うキャラクター画像（背景が透明の PNG）を、公開ツール character-maker で作るスキル。環境設定（clone と依存の導入）、人物・ポーズ・表情を指定した書き出し、まとめての生成、ブラウザでの選択画面の起動に使う。「キャラ画像を作って」「キャラクターを生成して」「困った顔の男性の画像がほしい」「うさぎ・ねこの画像を作って」「キャラメーカーを開いて」等の依頼で使用する。写実的な画像や AI による画像生成は対象外。
---

# character-maker

https://github.com/isystk/character-maker を使い、キャラクターの画像を作ります。人は男の子、女の子、成人男性・女性、老人男性・女性、動物はうさぎ、ねこです。同じ指定からは同じ絵ができ、生成に AI やクレジットは使いません。

## 環境設定

Node.js 22 以上、git、npm が必要です（ブラウザの画面を開くときは make も使います）。

```bash
bash ~/.claude/skills/character-maker/scripts/setup.sh
```

`~/.cache/character-maker`（環境変数 `CHARACTER_MAKER_DIR` で変更可）に取得し、依存を入れて検査します。再実行すると最新になります。`render.sh` が「環境がありません」と出たら実行します。このフォルダのコードは直接編集しません（更新が止まります）。

## 画像を作る

1. 指定できる値を確認します。人物ごとに髪型と服の候補が違います。

```bash
bash ~/.claude/skills/character-maker/scripts/render.sh --list
```

2. 設定の JSON を書きます。必須は `person` だけです。配列にするとまとめて書き出します。

```json
[
  { "name": "son", "person": "adultMan", "facing": "diagonal", "pose": "point", "expression": "puzzled" },
  { "name": "mother", "person": "oldWoman", "flip": true, "recipe": { "hair": "bun", "glasses": "round" } },
  { "name": "neko", "person": "cat", "view": "face", "recipe": { "fur": "black" } },
  { "name": "damage", "person": "adultMan", "item": "flip", "text": "被害額\n470億円", "mark": "sweat" }
]
```

3. 書き出します。高さの既定は 2048px です（`--height 1080` などで変更）。

```bash
bash ~/.claude/skills/character-maker/scripts/render.sh 設定.json 出力フォルダ
```

4. 出力した PNG を開いて目で確認してから、ユーザーに渡します。出力先はそのプロジェクトの決まりに合わせます。

指定の扱い:

- 持ち物は `item`（flip・money・document）、漫符は `mark`（exclaim・question・sweat・anger）で指定し、同時に使えます。`text` は `flip` の文字です。持ち物があると、ポーズの腕の形は反映されません（座る姿勢と頭の傾きは残ります）。
- 知らない値や、その人物に無い値はエラーになり、1件でも誤りがあると何も書き出しません。
- 画面の「設定を保存」で作った JSON もそのまま使えます。
- `name` を省くと `character-<人物>-<向き>-<ポーズ>-<表情>.png` になります。同じ名前のファイルは上書きします。
- 同じ人物を複数の場面で使うときは、同じ `recipe` を指定します。

## ブラウザの画面で選ぶ

見た目をユーザーが選びたいときは、画面を開きます。配信は標準入力が閉じると止まるので、Claude が起動するときは入力を開いたままにしてバックグラウンドで実行し、終わったらそのタスクを停止します。

```bash
tail -f /dev/null | make -C ~/.cache/character-maker up     # http://127.0.0.1:8765/（PORT=番号で変更）
```

ユーザーが端末で自分で起動するときは `make -C ~/.cache/character-maker up` だけで足り、Ctrl+C で止めます。

## キャラを増やす・直す

変更は `~/.cache` とは別の場所に clone して行い、GitHub に push してから `setup.sh` を再実行します。

- 向きを変えても同じ人に見えるようにします（目・まゆ・口の形と色を向き間で共通にします）。
- 参考画像が他者のキャラらしいときは、利用の許可を確認します。無ければ画風だけを取り入れた独自デザインにします。
- 検査が通っても重ね順や色に違和感が残るので、拡大画像で確認します。手前に出る手足は服や肌と同じ色にします。
- `make sheets` と `make talk`（Remotion）は、WSL では `No available ports found` で失敗することがあります。`node_modules/@remotion/renderer/dist/get-port.js` の timeout 時の値を `available` にします（`npm ci` で消えます）。画像の書き出しには影響しません。
