---
name: video-archive-downloader
description: yt-dlpを使って動画や配信アーカイブをダウンロードする、またはダウンロード用のコマンドを作成する。解像度、フォーマット、並列取得数、保存先パスの指定に対応し、動画のダウンロードやyt-dlpコマンド作成の依頼時に使用する。
---

# video-archive-downloader

解像度、フォーマット、並列取得数、保存先パスを指定し、`yt-dlp` で動画や配信アーカイブを保存する。

## 使う場面

- Web上の動画や配信アーカイブをダウンロードしたいとき
- ダウンロード用の `yt-dlp` コマンドを求められたとき

## 実行するか、コマンドを示すか

- 「ダウンロードして」: コマンドを実行して保存まで行う。
- 「コマンドを作って」「やり方を教えて」: コマンドを示すだけで実行しない。

指定が無い場合の既定値は次のとおり。

- 解像度: 1080p以下
- 形式: MP4（H.264 + AAC を優先）
- 保存先: 作業中のプロジェクトに Git 管理外の `tmp/` があればその配下、無ければ `~/Downloads`

## 手順

1. 再生リストの誤取得を防ぐため、単体動画のURLでは原則として `--no-playlist` を付与する。
2. YouTubeなどJavaScriptランタイムによる解析が必要なサイトでは `--js-runtimes node` を追加する。
3. 画質と形式は `-S "res:1080,vcodec:h264,acodec:aac"` で指定する。`res` は短辺が基準のため、縦動画にもそのまま使える。`-S` は優先順位の指定であり、指定以下の形式が無い場合はそれより大きい解像度が選ばれる。
4. 映像と音声が別々の場合に備えて `--merge-output-format mp4` を指定し、1つのMP4にまとめる。
5. 分割ダウンロードに対応したサイトで高速化したい場合は `-N 4` などを設定する。
6. 出力先は `-o "<output_dir>/%(upload_date,release_date|unknown)s_%(title).80B_%(id)s.%(ext)s"` を基本形とする。
7. シェルによる展開や分割を防ぐため、URLと出力テンプレートはクォーテーションで囲む。

基本形:

```bash
yt-dlp --no-playlist --js-runtimes node \
  -S "res:1080,vcodec:h264,acodec:aac" --merge-output-format mp4 \
  -o "<output_dir>/%(upload_date,release_date|unknown)s_%(title).80B_%(id)s.%(ext)s" \
  "<URL>"
```

## 配信中のライブ

- 配信の最初から取得する場合は `--live-from-start` を追加する。実験的な機能で、対応サイトは YouTube、Twitch など一部のみ。

## 認証が必要な動画

- `--cookies <cookies.txt>` または `--cookies-from-browser <ブラウザ名>` を使う。
- WSL から Windows 側ブラウザの Cookie を読むのは失敗しやすいため、`cookies.txt` を書き出す方法を優先する。
- Cookie ファイルは認証情報にあたる。Git 管理下に置かず、内容を表示しない。
- DRMで保護された動画はダウンロードできない。

## 実行後の確認と失敗時の対処

- 完了後は、ファイルが存在することと解像度（`ffprobe`）を確認して報告する。
- 失敗した場合は、まず `yt-dlp` を最新版に更新する。形式の問題であれば `-F` で利用できる形式を確認する。

## 前提

- 映像と音声の結合には `ffmpeg` がインストールされ `PATH` が通っている必要がある。
