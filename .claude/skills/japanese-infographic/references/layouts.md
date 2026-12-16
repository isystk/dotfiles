# レイアウト集

内容の形から選ぶ。1枚に複数を組み合わせてよい（例: 機能紹介グリッド ＋ 数値ハイライト）。部品は `style.md`、アイコンは `assets/icons/INDEX.md`。
以下の骨格は `<body>` の中に入れる。タイトル（`.title`）と末尾の `.footer` は共通。

## キャンバスの選び方

| 用途 | `data-width` × `data-height` | 備考 |
|---|---|---|
| 既定・ブログ・資料に貼る | 1600 × 940 | 参考の見本と同じ。迷ったらこれ |
| スライド・動画の素材 | 1920 × 1080 | 文字の大きさの下限は同じ |
| X・Instagram の正方形 | 1080 × 1080 | 列は2つまで。`.g3` 以上は避ける |
| SNS の縦長 | 1080 × 1350 | 1列に積む |
| 縦に長い解説（ブログ） | 1080（高さ指定なし） | 内容の高さに合わせて伸びる |

高さ固定（`data-height` あり）で収まらないと検査がエラーを出す。収まらないときは、文章を削るか、高さ指定を外す。

## 選び方

| 内容 | レイアウト |
|---|---|
| 並列の特徴・機能・メリット（3〜5個） | 1. 機能紹介グリッド |
| 順番のある手順・流れ | 2. ステップ |
| 2〜3つの案・製品の比較 | 3. 比較 |
| 課題とその対応、仕様の検討結果 | 4. 課題と対応案 |
| 経過・予定・沿革 | 5. タイムライン |
| 数字を見せたい（実績・調査結果） | 6. 数値ハイライト |
| 2軸で分類したい | 7. 4象限 |
| 結論と根拠3つ | 8. まとめカード |

## 1. 機能紹介グリッド（`assets/examples/feature-grid.html` が完成例）

```html
<div class="section">
  <div class="band">主な機能</div>
  <div class="grid g4">
    <div class="card"><div class="ico-big"><i data-icon="wand-sparkles"></i></div><h3>見出し</h3><p>説明を2〜3行で。</p></div>
    <!-- 3〜5枚。枚数に合わせて .g3 / .g4 / .g5 -->
  </div>
</div>
```
左に主役（大きな図・要約）を置くときは `.row` の左に固定幅の `div`、右に `.col.grow`。最後に `.outline.verdict` で結論を置くと締まる。

## 2. ステップ

```html
<div class="steps">
  <div class="step"><div class="num">1</div><div class="box"><h3>見出し</h3><p>説明</p></div></div>
  <div class="arrow"><i data-icon="arrow-right"></i></div>
  <div class="step"><div class="num">2</div><div class="box"><h3>見出し</h3><p>説明</p></div></div>
  <!-- 3〜5段。縦長キャンバスでは .steps を flex-direction:column にして .arrow を arrow-down に -->
</div>
```

## 3. 比較

表（項目が多いとき）:
```html
<table class="cmp">
  <thead><tr><th></th><th>案A</th><th>案B</th></tr></thead>
  <tbody>
    <tr><th>費用</th><td><span class="good">安い</span></td><td><span class="bad">高い</span></td></tr>
  </tbody>
</table>
```
カード（特徴を見せたいとき）: `.grid.g2` か `.g3` に `.card.box`（`.ico-big` ＋ `h3` ＋ `ul.dots`）を並べる。良い・悪いの色は意味があるときだけ。

## 4. 課題と対応案（`assets/examples/issue-fix.html` が完成例）

左に課題（`.need`）、右に対応案（`.fix`）を1行ずつ `.pair` で対にする。続けて `.grid.g2.stretch` に「確認できたこと」と「対象外・残課題」の `.panel`。
- 修正前後のキャプチャがあるときは、`.pair` の後に `.shots`（`<figure><figcaption>修正前</figcaption><img src="…"></figure>` を並べる）を足す。画像は作業フォルダに置く。
- 行数は課題の数と同じにする。数合わせで増やさない（目安は3〜6行）。

## 5. タイムライン

```html
<div class="timeline">
  <div class="tl"><time>2026年4月</time><p>出来事の説明</p></div>
  <!-- 3〜6個。1080幅なら4個まで -->
</div>
```

## 6. 数値ハイライト

```html
<div class="grid g3">
  <div class="kpi"><div class="val">42<small>%</small></div><div class="lbl">削減できた時間</div><p>根拠・条件を1行で</p></div>
</div>
```
数値は出典か根拠があるものだけ。無ければ載せない（推測は「約」「推定」と明記）。

## 7. 4象限

```html
<div class="col">
  <div class="axis">▲ 効果が大きい</div>
  <div class="quad">
    <div><h3>すぐやる</h3><p>説明</p></div><div><h3>計画して進める</h3><p>説明</p></div>
    <div><h3>余裕があれば</h3><p>説明</p></div><div><h3>やらない</h3><p>説明</p></div>
  </div>
  <div class="axis">手間が小さい ◀ ▶ 手間が大きい</div>
</div>
```
左上が最優先の枠（濃い青）。軸の名前は必ず書く。

## 8. まとめカード

結論を `.outline.verdict` で1つ、根拠を `.grid.g3` の `.card.box` で3つ。結論は1〜2文。
