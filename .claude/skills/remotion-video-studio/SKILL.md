---
name: remotion-video-studio
description: JSON の設定ファイルと Docker だけで縦型・横型・正方形の動画（Remotion + VOICEVOX）を作るパイプラインのスキル。テンプレートの取得、台本からの素材作り（台本そのものは script-writer で作る）、ナレーション音声の生成、video.config.json の作成、プレビューと書き出し、WSL でのトラブル対応に使う。動画の企画から公開までを指揮するスキル（video-production-flow など）がある環境では、そちらを先に使い、本スキルはその中から呼ぶ。「ショート動画を作りたい」「Remotion で動画を作って」「video.config.json を書いて」「VOICEVOX でナレーションを作って」「縦型動画をレンダリングして」「横型の動画を JSON で作って」等の依頼で使用する。
---

# remotion-video-studio

JSON の設定ファイルと Docker だけで動画（縦型・横型・正方形、30fps が標準）を作る動画制作パイプラインのスキルです。映像の合成に Remotion、ナレーションの生成に VOICEVOX を使います。`video.config.json` を書くだけで動画になります。用意されていない見た目は独自シーン（`scenes/`）で足し、`remotion/src/` は変更しません。

## テンプレートの取得

テンプレートは npm の `@isystk/remotion-video-studio`（開発元は https://github.com/isystk/remotion-video-studio ）です。このスキルはコードの写しを持たないので、作業するプロジェクトで次を実行して展開します（Node.js 22 以上が必要）。版は固定し、`@latest` は使いません。

```bash
npx -y @isystk/remotion-video-studio@2.0.1 init remotion-video-studio
```

展開先は空か未作成のフォルダにします。すでに展開や clone をしたフォルダがあれば、それをそのまま使います。展開先は git リポジトリではありません。コードを修正するときは展開先で行い、配布物に反映する修正は開発元のリポジトリで行います（このスキルの文書は手順とノウハウ、パッケージは実装）。

## Remotion 公式スキル

Remotion 公式の Agent Skills（`remotion-best-practices` ほか）はリポジトリに同梱していません（上流にライセンスの明示が無く、公開リポジトリでの再配布を避けるため）。展開したフォルダで次を 1 回実行して入れます。

```bash
npx skills add remotion-dev/skills
```

Remotion がインストール済みのプロジェクトなら `npx remotion skills add` でも入ります。

## 必要な環境

- Docker（Docker Compose v2）
- make
- ディスクの空き容量（目安 10GB 以上。VOICEVOX のイメージが約 4.7GB、Remotion 用のイメージが約 2.5GB）

## クイックスタート

```bash
cd remotion-video-studio
make up                                         # コンテナのビルドと起動（初回は数分）
make render-work WORK=examples/sample           # 同梱サンプルを書き出す → output/sample.mp4
```

プレビュー（Remotion Studio）で確認するときは次を実行し、<http://localhost:3000> を開きます。

```bash
make copy-assets WORK=examples/sample
make studio
```

使い終わったら `make down` でコンテナを停止します。

サンプルは `examples/` に `sample`（縦型）・`landscape`・`square`・`narration`・`custom-scene`・`finance` があります。

1.x で展開したフォルダから移るときは、**古いフォルダで `make down` してから**、`works/`・`output/`・`assets/`・`docker/.env` を新しいフォルダへ移します。変更点は展開先の `CHANGELOG.md` を参照してください（`Infographic` の `priceBoard` / `newsCard` は `examples/finance` の独自シーンに移りました）。

## ディレクトリ構成

```
.
├── assets/                  # 複数の動画で共有する素材（各自で用意。中身は Git 管理外）
│   ├── bgm/                 #   BGM（mp3）
│   ├── clips/               #   映像クリップ（mp4）
│   └── images/              #   ロゴなどの画像
├── scenes/                  # 複数の動画で共有する独自シーン
├── works/                   # 動画ごとの作業フォルダ（Git 管理外）
│   └── YYYY-MM-DD_タイトル/
│       ├── video.config.json  # 動画の設定
│       ├── audio/             # ナレーション音声
│       ├── assets/            # この動画だけで使う素材（画面録画など）
│       └── scenes/            # この動画だけで使う独自シーン
├── output/                  # 書き出した動画（Git 管理外）
├── examples/                # 素材なしで動くサンプル
├── remotion/                # Remotion プロジェクト（DynamicVideo・Infographic など）
├── docker/                  # docker-compose.yml・Dockerfile・補助スクリプト
├── docs/                    # 手順書・設定リファレンス
└── Makefile                 # 操作コマンド
```

`works/` と `output/` は `docker/.env`（`docker/.env.example` をコピーして作成）で別の場所（外付けドライブなど）に置くこともできます。未設定ならリポジトリ直下を使います。

## 制作フロー（9段階）

1. **作業フォルダを作る**: `mkdir -p works/$(date +%Y-%m-%d)_タイトル/{audio,assets}`
2. **台本を書く**: `script-writer` スキルで作る。渡す指定と、台本から音声生成コマンドなどを作る手順は `references/short-video-assets.md`
3. **映像生成用のプロンプトを書く**: Flow などの生成サービス向け（各クリップ最大 8 秒。Remotion の `loop` で延長する）
4. **ナレーション音声を作る（VOICEVOX）**: `examples/narration/video.config.json` を作業フォルダにコピーし、`narration` に台詞を書いて `make narrate WORK=works/...` を実行する。音声・字幕・`durationSec`・`endcard.startSec` が書き込まれる（話者は `make voicevox-speakers` で確認）。`layers` の秒数は変わらないので手で合わせる
5. **映像クリップを作る**: 生成したクリップを `assets/clips/` に置く
6. **画面録画をする**: 録画は `works/.../assets/` に `screen_` を付けて置く
7. **`video.config.json` を仕上げる**: 手順 4 の設定に、映像・画像のレイヤーやエンドカードを書き足す。全項目は `references/video-config.md`
8. **プレビューで確認・調整する**: `make copy-assets WORK=works/...` → `make studio`（1 場面だけなら `make still WORK=works/... SEC=1`）
9. **書き出す**: `make render-work WORK=works/...`（→ `output/YYYY-MM-DD_タイトル.mp4`）

映像クリップ（5）や画面録画（6）が不要な動画は飛ばして構いません。

## 主なコマンド

| コマンド | 内容 |
|---|---|
| `make up` / `make down` | コンテナの起動 / 停止 |
| `make init` | コンテナ・ローカルイメージ・ボリュームを削除して初期化 |
| `make narrate WORK=...` | `narration` から音声・字幕・表示秒数を作る |
| `make still WORK=... SEC=...` | 1 場面を PNG にする |
| `make infographic PROPS=... OUT=...` | 図解の PNG を作る |
| `make voicevox-speakers` | 利用可能な話者一覧 |
| `make voicevox-gen TEXT=... OUT=... SPEAKER=...` | ナレーション音声（WAV）を生成 |
| `make copy-assets WORK=...` | 設定を検査し、素材と独自シーンを取り込んでレジストリを生成 |
| `make studio` | Remotion Studio でプレビュー |
| `make render-work WORK=...` | 作業フォルダの動画を書き出す |
| `make render COMP=... OUT=...` | Composition を指定して書き出す |

詳細とトラブル対応は `references/動画制作手順書.md` を参照してください。

## `video.config.json` の要点

1 本の動画の内容はすべて `video.config.json` に書きます。主な項目は次のとおりです。

- 基本: `id`・`fps`（30 が標準）・`width`・`height`（縦型は 1080×1920）・`durationSec`（必須はこの 5 項目）
- `bgm`: BGM のパスと音量
- `narration`: 台詞（`make narrate` が使う）
- `layers`: 動画・静止画・独自シーン（`type: "scene"`）のレイヤー（`startSec` / `endSec`、`loop`、静止画のズーム）
- `audioTracks`: ナレーションなどの音声トラック
- `subtitles`: 字幕（`startSec` / `endSec` / `text`）
- `endcard`: エンドカード（`mainText`・`ctaText`・`disclaimerText`・`logoPath`）
- `logoMini`: ロゴの表示区間
- `persistentDisclaimer`: 常時表示する免責テロップ

素材のパスは `current/` からの相対パス（例: `current/audio/01_hook.wav`）で書きます。全項目と型は `references/video-config.md` を参照してください。図解の静止画は `Infographic` コンポジションで PNG として書き出せます。

## 台本を作るとき

台本は `script-writer` スキルで作ります。このテンプレート向けの指定（6区分の構成、尺の上限、テロップの文字数、保存先）を `references/short-video-assets.md` から渡し、台本が確定したら、作業フォルダ作成コマンド・`02_flow-prompts.md`・VOICEVOX コマンド一式を同じ文書に従って出力します。

## 動きの部品を足す（コードの変更が必要）

注釈の矢印、強調の枠、数値のアニメーションなど、`video.config.json` で表せない動きを足したいときは、独自シーンを作ります。`motion-graphics-kit` スキルの部品は `works/〇〇/scenes/` か `scenes/` に置いて使います（大文字で始まる `.tsx` がシーン、補助ファイルは小文字かサブフォルダ）。コードを書くので、「JSON を書くだけ」の標準の流れからは外れます。使う前に、コードを変更してよいか依頼者に確認してください。

## WSL で直接 Remotion を動かす場合の注意

Docker 経由（`make up`）ではなく、ホスト直で `npx remotion` を使うときの注意です。

- `remotion still` / `remotion render` が WSL で「No available ports found」になるときは、`node_modules/@remotion/renderer/dist/get-port.js` の connect タイムアウトを空きポートとみなす修正が要ります（`npm install` で消えるので再適用する）。レンダリングは Claude Code のサンドボックスを外さないと Chrome 側で止まります。
- ホストに Noto CJK が無い場合は `~/.fonts` に Noto Sans JP を置き、fontconfig で `Noto Sans CJK JP` を Noto Sans JP への alias にすると、コンポーネントのフォント指定がそのまま効きます。
- 縦型の字幕は 80px・左右 40px で 1 行約 11 文字です。超えると折り返して崩れます。
- `remotion/src/scenes/` は生成物で、無いと読み込みに失敗します。`make copy-assets` はコンテナ内でしか動かないので、ホスト直では先に `node docker/scripts/generate-scenes.mjs . works/...` で作ります。2.x のホスト直の動作は、通しで確認していません。
- Docker の `make up` が `apt-get`（exit 100）で失敗するときは、`docker/remotion/Dockerfile` の `FROM` がサポート中の Debian かを確認します。
