---
name: youtube-fetch
description: YouTube の URL または動画IDを渡されたとき、字幕（手動・自動生成）とライブチャット（リプレイ）を取得するスキル。動画内容の要約・文字起こし・チャット分析に使う。「このYouTube動画の字幕を取って」「YouTubeの内容を要約して」「この動画のチャットを取得して」「YouTubeの文字起こし」等の依頼で使用する。
---

# YouTube Fetch Skill

## 概要

YouTube の URL / 動画IDから字幕とチャットを取得する。YouTube の timedtext API を直接叩くと PoToken・署名の要求で不安定なため、内部で同 API を扱う `yt-dlp` を使う。yt-dlp はライブチャットも字幕トラック（`live_chat`）として取得できる。

## 前提（初回のみ）

```bash
uv tool install "yt-dlp[default]"    # yt-dlp-ejs 同梱。~/.local/bin/yt-dlp に入る
```

yt-dlp の JS ランタイムは既定で deno のみ有効。本環境は deno 未導入・node ありのため、スクリプトは常に `--js-runtimes node` を付ける。

## 使い方

```bash
python3 ~/.claude/skills/youtube-fetch/scripts/fetch.py <URL|動画ID> [options]
```

- `--langs ja,en` 字幕言語の優先順（既定 `ja,en`。動画ID・言語コードは完全一致で指定）
- `--no-subs` / `--no-chat` 片方だけ取得
- `--chat-seconds N` 進行中ライブのチャット捕捉秒数（既定 60）
- `--chat-limit N` 表示件数の上限（既定 0=全件）
- `--json` 構造化出力（要約・機械処理用）
- `--out DIR` 作業ディレクトリ（既定 `~/.cache/youtube-fetch/<id>`）
- `--cookies FILE` / `--cookies-from-browser SPEC` bot 判定時のみ

既定の出力はメタ情報 → `[mm:ss]` 付き字幕 → `[時刻] 名前: 本文` のチャット。`--json` は `{meta, subtitle, subtitles:[{t,text}], chat_available, chat:[{t,author,text,kind}]}`。

## 取得の仕様

- 字幕は人手字幕を優先し、無ければ自動字幕。`json3` を要求し、無理なら VTT を解析する
- 自動字幕のローリング重複は差分除去し、3秒以上の間隔・文末で行を区切る
- チャットは `live_chat` がある動画のみ。通常コメント・スーパーチャット・メンバーシップを抽出し、システム通知は除外
- 進行中ライブは `--chat-seconds` 秒で SIGINT を送り、部分取得した `.part` を解析する
- チャットは字幕取得とは別に yt-dlp を1回呼ぶ（リクエスト数削減のため既定の言語は1つのみ）

## 制約

- **チャットはライブ配信（アーカイブ含む）のみ**。通常動画には存在しない
- 進行中ライブの取得は指定秒数分だけ。終了後のアーカイブなら全件取得できる
- 自動字幕は誤変換を含む。要約時は文脈で補正する
- `post_live`（配信終了直後の処理中）は取得できない。処理完了後に再実行する
- 字幕が無い動画は音声からの文字起こし（Whisper 等）には未対応

## トラブルシュート

- `Sign in to confirm you're not a bot` → Cookie を渡す。WSL から Windows Chrome のプロファイルを使う例:
  `--cookies-from-browser "chrome:/mnt/c/Users/<user>/AppData/Local/Google/Chrome/User Data"`
- `HTTP Error 429` → レート制限。時間を置く。言語を増やして連続取得しない
- 抽出失敗・形式変更 → `uv tool upgrade yt-dlp` で更新してから再実行

## ファイル構成

```
youtube-fetch/
├── SKILL.md
└── scripts/
    └── fetch.py    # 取得・整形（stdlib のみ、yt-dlp はサブプロセス）
```
