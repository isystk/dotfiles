---
name: colab-video-gen
description: Google Colab の GPU で動画生成モデル Wan2.2 を動かし、テキストプロンプトから短い動画素材(MP4、音声なし)を生成してローカルに保存するスキル。「動画素材を作って」「YouTube 用の素材動画を生成」「Colab で動画生成」等の依頼で使用する。動画1本の企画・台本・編集は対象外。
---

# Colab Video Gen Skill

## 概要

公式の Colab CLI で GPU ランタイムを確保し、VM 内の ComfyUI で Wan2.2 TI2V-5B を実行して MP4 をダウンロードする。終了時にランタイムを停止する。

## 前提(初回のみ、ユーザーが実行)

```bash
uv tool install google-colab-cli
gcloud auth application-default login --scopes=openid,https://www.googleapis.com/auth/cloud-platform,https://www.googleapis.com/auth/userinfo.email,https://www.googleapis.com/auth/colaboratory
```

認証はブラウザ操作が必要なため、Claude は実行せずユーザーに依頼する。WSL ではキーリングがなく既定の oauth2 はトークンを保存できないので ADC を使う。

## 使い方

```bash
python3 ~/.claude/skills/colab-video-gen/scripts/generate.py --prompt "<英語のプロンプト>" [--prompt "..."]
```

- 日本語の依頼は英語のプロンプトに直して渡す。被写体・構図(画面中央、全身など)・画風・カメラの動きを具体的に書く
- 複数カットは `--prompt` を並べて1回で実行する(環境構築とモデル取得が1回で済む)
- `--negative` 除外したい要素
- `--width 1280 --height 704`(既定、720p)32の倍数。`--seconds 2`、`--steps 20`、`--seed N`(省略時ランダム)
- `--gpu T4`、`--out DIR`(既定 `~/Videos/colab-video-gen`)
- 数分から数十分かかるため、Bash はバックグラウンドで実行する(`run_in_background: true`)

### 生成後の確認

Claude は動画を再生できないため、静止画を3枚抜いて Read で確認する。依頼と合わなければ、その旨を伝えて別の `--seed` での再生成を提案する。

```bash
ffmpeg -y -loglevel error -i <video.mp4> -vf "select='eq(n,0)+eq(n,24)+eq(n,48)',scale=416:-1,tile=3x1" -frames:v 1 <out.png>
```

(2秒 = 49フレームの場合。長さを変えたらフレーム番号も合わせる)

## 制約

- 被写体の位置や構図がプロンプトどおりにならないことがある
- 音声なし。長尺・高解像度は時間とメモリが足りなくなる可能性がある
- 無料枠は GPU の割り当てが保証されない。同時に持てるランタイムは少ないので、ブラウザの Colab で接続中だと確保を拒否される
- 無料枠(ユニット残高0)で CLI から操作することが規約上許されるかは明記がない(FAQ は SSH 等の遠隔操作を禁止)。強制終了が続く場合は Pro 契約かブラウザでの手動実行を検討する

## トラブルシュート

- `Allocation refused` → `colab --auth=adc sessions` で残りを確認する。自分が作っていないセッション(ブラウザで使用中など)は、ユーザーの了承を得てから停止する
- 認証エラー → 上の gcloud コマンドをユーザーに再実行してもらう
- 「停止を確認できません」 → 表示された `colab stop` を実行し、`colab --auth=adc sessions` で残っていないことを確認する
- 生成失敗 → 出力末尾の ComfyUI ログを確認する。メモリ不足なら解像度か秒数を下げる

## ファイル構成

```
colab-video-gen/
├── SKILL.md
└── scripts/
    ├── generate.py       # ローカル側: 確保・実行・ダウンロード・停止(stdlib のみ)
    └── remote_wan22.py   # VM 側: ComfyUI 導入と生成
```
