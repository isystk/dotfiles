---
name: motion-graphics-kit
description: Remotion で作る解説動画・ショート動画に、注釈の矢印、ロック枠、数値のスクランブル、タイプライター、花字テロップ、線の描画、パン・ズーム、棒グラフの伸長、ローソク足の形成、左右比較、スポットライト、カードを配る、マーカー下線、白フラッシュで寄るといった「モーション部品」を足すスキル。mg-styles-15（MIT）と video-shotcraft（Apache-2.0）の技法を、依存の少ない Remotion コンポーネントに再実装して同梱している。題材は問わない（チャートの注釈、指標の強調、図解など）。「注釈の矢印を動かしたい」「ここを囲って強調したい」「テロップを弾ませたい」「比較して見せたい」「周りを暗くして強調したい」「ローソク足ができる様子を見せたい」「カードを並べて見せたい」「下線を引いて強調したい」「フラッシュで寄りたい」「Remotion に動きの部品を足したい」等の依頼で使用する。動画の企画・台本・画面の撮影は対象外。
---

# モーション部品スキル（motion-graphics-kit）

## Goal

Remotion の動画プロジェクトへ、解説でよく使う動きの部品を、コピーして使える形で追加する。部品は `remotion` と `react` だけに依存し、題材には依存しない。

## 部品一覧

すべて `components/` にある。位置は親要素基準の px で渡す。

| 部品 | 用途 | 由来スタイル |
|---|---|---|
| `LockBrackets` | 四隅の括弧が 1.4→1.0 に縮んで対象に吸着。注目箇所を囲む | Cyberpunk HUD |
| `RollingNumber` | 数字が数フレーム跳ねてから、左の桁から順に実値で確定。指標値・価格の提示 | Cyberpunk HUD |
| `Typewriter` | 等幅文字の逐次表示とカーソル点滅 | Cyberpunk HUD |
| `LineDraw` | SVG パスの描画アニメ。トレンドライン、枠線、矢印の芯 | Line Art |
| `Callout` | ラベルが弾んで出て、矢印が対象へ伸びる。チャート上の注釈 | Line Art ＋ 花字 |
| `PopCaption` | 塗り＋白縁＋色縁と影の三層テロップ。1 文字ずつ 0→1.15→1.0 で弾んで入る | Variety Captions（花字） |
| `CameraRig` | 大きなコンテンツ（チャートのキャプチャ等）上のパン・ズーム。子はコンテンツ座標で置く | PaperClip |
| `BarGrow` | 棒の伸長と値のカウントアップ | PaperClip |
| `CandleForm` | ローソク足が値を動かしながら 1 本ずつ形成。値動きの再現 | 自作 |
| `SplitCompare` | 2 パネルが滑り込み、判定マークが出る。左右（縦型は上下）比較 | 自作 |
| `Spotlight` | 周囲を暗くして 1 点を強調。矩形・円、途中で解除可 | 自作 |
| `CardDeal` | 束からカードを 1 枚ずつ配って格子に並べる。「たくさん作れる」「一覧がある」 | video-shotcraft `deck-deal-flyin` |
| `MarkerUnderline` | 文字が出たあと、蛍光マーカーの下線が引かれる。要点の一言 | video-shotcraft `marker-underline-title` |
| `FlashZoom` | 白フラッシュのたびに段階的に寄る。決めの場面。拡大するので大きい画像を使う。`at` は BGM の拍（`run beats`）に合わせる | video-shotcraft `beat-cut-moves` |
| `easing.ts` | イージング、`pop`、決定論的な乱数 `hash`、`useF`、`DONE` | 共通 |

スタイルごとの特徴と技法の要約は `references/styles.md`。

## 演出を追加で取り込むとき

欲しい演出が無いときは、[video-shotcraft のギャラリー](https://vincentwei1021.github.io/video-shotcraft/)でカードを選ぶ。リポジトリ（https://github.com/Vincentwei1021/video-shotcraft ）は一時フォルダに取得し、`references/shots/` のカードと `demos/` の見本を読んで、この kit の部品の書き方で書き直して末尾に追加する（見本は 16:9 の架空素材向け）。取得したものはスキルとして導入せず、同梱スクリプトも実行しない。

## 一覧デモ（カタログ）

`demo/Catalog.tsx` は、全部品を番号と名前つきで 1 つ 3 秒ずつ見せる。絵コンテでは番号で指定できる。部品を追加したら末尾に足し（既存の番号は変えない）、`CATALOG_FRAMES` を更新する。`Showcase.tsx` と同じく `src/` にコピーし、`Root.tsx` に登録する。

```tsx
<Composition id="Catalog" component={Catalog} durationInFrames={CATALOG_FRAMES} fps={30} width={1920} height={1080} />
```

動画は、作業中プロジェクトの Git 管理外の場所に出力する。再生成は、`components/` を `src/motion/`、`demo/*.tsx` を `src/` にコピーし、`Catalog` を登録した Remotion プロジェクトで実行する（Remotion のプロジェクトが無ければ、`npx create-video@latest` で作る）。縦型の確認は、同じ `Catalog` を 1080×1920 で別の id として登録する。WSL の Claude Code では、サンドボックスを外さないと描画が止まる。

```bash
npx remotion render src/index.tsx Catalog <出力先>/catalog.mp4
```

## 導入手順

1. 対象の Remotion プロジェクトで `src/motion/` を作り、`components/` の中身をすべてコピーする。
2. `demo/Showcase.tsx` を `src/` にコピーし、`Root.tsx` に登録して動作を確認する（任意）。
   ```tsx
   <Composition id="Showcase" component={Showcase} durationInFrames={300} fps={30} width={1920} height={1080} />
   ```
3. 動画側から `import { Callout } from "./motion/Callout"` のように使う。

前提は Remotion 4.x と React 18。検証は Remotion 4.0.290 で行った。

## 使い方の約束

- すべての部品は `start`（開始フレーム）を受け取り、`useCurrentFrame()` から描く。同じフレームは必ず同じ絵になる（乱数は `hash` で決定論的）。
- `frame` に `DONE`（9999）を渡すと、完成状態で描く。絵コンテや静止画の確認に使う。完成状態では揺れとカーソル点滅が止まる。
- 色・フォント・サイズは props で渡す。フォントは同梱しない。日本語は既定で `'Zen Maru Gothic', 'Noto Sans JP'` を指定しているので、使うフォントを `@remotion/google-fonts` などで読み込むか、`fontFamily` を渡す。
- カメラで動かしたい要素（チャートと、チャートに貼り付く注釈）は `CameraRig` の子にし、画面に固定したい要素（タイトル、数値、テロップ）は外に置く。

## 使用例

```tsx
<CameraRig keys={[
  { f: 0, x: 960, y: 540, scale: 1 },
  { f: 200, x: 960, y: 540, scale: 1 },
  { f: 250, x: 1700, y: 160, scale: 1.7 },
]}>
  <Img src={staticFile("chart.png")} />
  <LineDraw d="M200,400 L1800,130" start={10} dur={30} />
  <Callout from={{ x: 1460, y: 290 }} to={{ x: 1780, y: 110 }} label="高値を更新" start={50} />
  <LockBrackets x={1700} y={80} w={180} h={170} start={90} label="TARGET ACQUIRED" />
</CameraRig>
<RollingNumber x={70} y={150} start={110} value={72.4} decimals={1} />
<PopCaption x={1450} y={170} start={140} text="買われすぎ？" />
```

`Spotlight` は親要素の (0,0) から動画サイズの範囲を暗くする。画面座標で使うため、`CameraRig` の外に置く。

## タイミングの目安

- 弾んで入る（pop）は約 8 フレーム。花字は 1 文字ごとに 2 フレームずらす。
- 数字のスクランブルは 3〜5 フレーム。
- ロック枠の吸着は約 8 フレーム。吸着の瞬間に一瞬光る。
- 注釈は、ナレーションで言及する語の少し後（2〜3 フレーム）に出すと自然。

## 検証

1. `npx tsc --noEmit` で型エラーがないこと。
2. `npx remotion still src/index.ts Showcase out/s100.png --frame=100` などで、入場中・確定直後・駐留中の静止画を出して目視する。完成状態は `frameOverride={DONE}` を渡した Composition で確認する。
3. 動画として確認するときは `npx remotion render`。

## トラブルシュート

- **`No available ports found` で静止画・動画が出せない（WSL2 で確認）**: Remotion は起動時に `127.0.0.1` の各ポートへ接続して空きを調べる。この接続が応答せずタイムアウトする環境では、全ポートが「使用中」と判定される。通常の使用では発生しないが、再現した場合は検証用の作業コピーに限り、`node_modules/@remotion/renderer/dist/get-port.js` の `testPortAvailableOnMultipleHosts` の先頭で `return 'available';` を返すと回避できる。本番のプロジェクトには適用しない。
- **テロップの文字が濃い塊になる**: 三層構造の背面に `filter`（影）があると、前面より手前に描かれることがある。前面に `position: relative` を付ける（本部品は対応済み）。
- **日本語が豆腐になる**: 実行環境に日本語フォントが無い。Noto Sans JP などを導入するか、Web フォントを読み込む。

## ライセンス

技法は `mg-styles-15`（https://github.com/Vincentwei1021/mg-styles-15 ）の Cyberpunk HUD、Line Art、Variety Captions、Sticker Explainer のスタイルから、色・フレーム数・イージングなどの考え方を参考にした再実装。コードそのものは流用していない。

参考元は MIT License（Copyright (c) 2026 Vincentwei1021）。

`CardDeal`、`MarkerUnderline`、`FlashZoom` は `video-shotcraft`（https://github.com/Vincentwei1021/video-shotcraft 、Apache License 2.0）の演出レシピの考え方とパラメータをもとに書き直した。

Remotion 自体のライセンスは、会社の規模や用途によって有償になる場合がある。商用で使う前に https://www.remotion.dev/docs/license で確認する。
