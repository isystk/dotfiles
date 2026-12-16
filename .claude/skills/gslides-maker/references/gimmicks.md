# 演出の型

字数は全角の目安。超えると build.sh が項目名と上限を表示して止まる。`\n` は意味の切れ目に入れる。全型共通で `notes` を指定できる。

## 引きつける

| type | 使いどころ | 枚数 | 項目（* は必須） |
|---|---|---|---|
| `cover` | 表紙 | 1 | `title`*（15字×3行）, `subtitle`, `presenter` |
| `impact` | 暗い背景に一言。空気を変える | 1 | `text`*（13字×2行）, `sub` |
| `zoom` | 同じ言葉が段々大きくなる | 3 | `text`*（7字×1行） |
| `section` | 章の区切り | 1 | `title`*（18字×2行）, `number` |

## 予想させる

| type | 使いどころ | 枚数 | 項目 |
|---|---|---|---|
| `reveal` | 問い→答え | 2 | `question`*（20字×2行）, `answer`*（11字×2行）, `detail` |
| `mask` | 文の肝を伏字にしてから開く | 2 | `before`*（23字）, `hidden`*（8字）, `after`（23字） |

## 数字で納得させる（`source` は必須）

| type | 使いどころ | 枚数 | 項目 |
|---|---|---|---|
| `bigNumber` | 1つの数字を画面いっぱいに | 1 | `headline`*, `value`*（4字程度）, `unit`, `caption`, `source`* |
| `bars` | 2〜5本の棒で比べる | 1 | `headline`*, `bars`*: `[{label, value, display}]`, `unit`, `highlight`（番号・0始まり）, `source`* |

## 理解させる

`headline` はすべて必須で 23字×1行。

| type | 使いどころ | 枚数 | 項目 |
|---|---|---|---|
| `cards` | 理由や要素を並べる | 1 | `cards`: 2〜4件 `[{title, body}]`。3件なら本文10字×4行、4件なら8字×5行 |
| `buildUp` | 手順が1つずつ現れる | 手順の数 | `steps`: 2〜4件 `[{title, desc}]`。3件なら題8字・説明12字×4行 |
| `spotlight` | 今話している項目だけ濃く | 項目の数 | `items`: 2〜5件（25字） |
| `checklist` | チェックが増えていく | 項目の数 | `items`: 2〜5件（25字） |
| `beforeAfter` | 前後の対比 | 1 | `before`, `after`: `{title, points: []}`（11字×4行） |
| `compare` | 選択肢を比べ、推奨を示す | 1 | `options`: 2〜3件 `[{name, points: []}]`（3件なら9字×4行）, `recommend`（番号・0始まり） |

## 締める

| type | 使いどころ | 枚数 | 項目 |
|---|---|---|---|
| `quote` | 声・言葉を大きく | 1 | `quote`*（18字×3行）, `by` |
| `cta` | 次の行動 | 1 | `headline`*（17字×2行）, `action`*（19字）, `contact` |

`quote` は実在する発言だけを使う。作り話の利用者の声は作らない。
