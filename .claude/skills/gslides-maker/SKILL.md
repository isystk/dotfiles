---
name: gslides-maker
description: Google スライドで編集できる、演出（段階表示・大きな数字・伏字・ビフォー/アフターなど）を使ったプレゼン資料を、キャッチフレーズの検討と構成づくりから作るスキル。「プレゼン資料を作って」「Googleスライドで」「スライドを作って」「登壇資料」「営業資料」「提案資料」「サービス紹介資料」「刺さるキャッチフレーズと構成を考えて」等の依頼で使用する。PowerPoint（.pptx）ファイル自体が欲しい依頼や既存 pptx の編集は anthropic-skills:pptx、1枚の図解画像は japanese-infographic を使う。
---

# Google スライドのプレゼン資料作成

`outline.json` → `scripts/build.sh` で pptx を生成 → Google Drive にアップロード（自動で Google スライドに変換）→ PDF に書き出して目で確認する。

文字と図形はすべて Google スライド上で編集できる。アニメーションは使わず、**スライドを分けて見せる演出**にする。

## 手順

### 1. ヒアリング（質問は1回に1つ）

依頼文や手元の資料で分かることは聞かない。

1. 用途: セミナー登壇／営業・サービス紹介／社内・提案／動画・配信の画面
2. 聴衆と、その人が困っていること
3. 持ち時間か枚数
4. 見終わった後にしてほしい行動
5. 使える事実・数字・事例と、その出典

数字が足りないときは作らず、聞くか、数字を使わない型にする。

### 2. 核メッセージを1文で決める

「聴衆が帰り道に覚えている1文」。以降のすべてのスライドは、この1文を支えるものだけにする。

### 3. キャッチフレーズ案【承認ゲート1】

`references/catchcopy.md` を読み、`copywriting` と `marketing-psychology` のスキルも使って 3〜5案を出す。各案に切り口と狙いを1行で添え、おすすめを1つ示す。**選ばれるまで先へ進まない**。

### 4. 構成案【承認ゲート2】

`references/storylines.md`（用途別の型）と `references/gimmicks.md`（演出の型）を読み、番号・型・伝える1メッセージ・目安時間の一覧を出す。**承認されるまで生成しない**。

- 1枚1メッセージ
- 演出の型は山場に使う。同じ型を続けず、10枚前後なら 5種類以上を目安にする
- 段階表示の型は枚数が増えるので、増えた後の総枚数を伝える

### 5. outline.json を書く

作業フォルダは、実行中のプロジェクトに Git 管理外の `tmp/` があれば `tmp/slides/{題名}/`。無ければ置き場所を聞く。

```json
{
  "title": "資料名",
  "theme": "navy",
  "slides": [
    { "type": "cover", "title": "1行目\n2行目", "subtitle": "副題", "notes": "話す内容" },
    { "type": "reveal", "question": "問い", "answer": "答え", "notes": ["問いかける", "答えを言う"] }
  ]
}
```

- 型ごとの項目と字数は `references/gimmicks.md`、テーマと見た目のルールは `references/design.md`
- `notes`（話す内容）は全スライドに書く。段階表示の型は配列で段階ごとに分ける
- 実例は `scripts/examples/`

### 6. 生成 → アップロード → 目視確認

```bash
~/.claude/skills/gslides-maker/scripts/build.sh outline.json deck.pptx
```

字数超過・出典なしなどはここで止まる。メッセージに従って**文を直す**（型や寸法を変えて押し込まない）。

1. Drive の保存先フォルダ「プレゼン資料」を `search_files` で探す。無ければ作成してよいか確認して作る
2. `create_file` で変換アップロードする
   - `title`: 資料名
   - `contentMimeType`: `application/vnd.openxmlformats-officedocument.presentationml.presentation`
   - `base64Content`: build.sh が出力した `sha256:…:/絶対パス` をそのまま渡す（base64 を手で作らない）
   - `parentId`: 保存先フォルダの ID
3. `download_file_content` に `exportMimeType: application/pdf` を指定して書き出す。結果に表示される保存先パスを次に渡す

   ```bash
   ~/.claude/skills/gslides-maker/scripts/preview.sh <保存されたPDF> preview/
   ```

4. `preview/sheet-*.png` を**全部** Read で開き、はみ出し・重なり・不自然な改行・1〜2字だけの行・余白の偏りを確認する
5. 問題があれば outline.json を直して作り直す（最大3回）。Drive の接続は中身を上書きできないので、再アップロードは新しいファイルになる。古い方は、削除してよいか確認してから `trash_file` で消す

### 7. 納品

- Google スライドの URL、総枚数、outline.json と pptx の絶対パス（WSL と Windows の両方）
- 未確認の数字や仮置きが残っていれば明記する
- isystk-biz-ops で使う場合は、構成と URL を書いた .md を対象役職の `成果物/` に置き、`INDEX.md` を更新する

## 納品後の修正

社長や利用者が **Google スライド上で手直しした後に作り直すと、その手直しは引き継がれない**。修正依頼を受けたら、手で編集したかを先に確認する。編集済みなら、直す箇所と文言を伝えて手で直してもらうか、手直し分を outline.json に写してから作り直す。

## 使わないもの（変換で崩れることを実機で確認済み）

| 使わない | 起きること | 代わり |
|---|---|---|
| ネイティブグラフ | 画像になり、項目名が消える | `bars` 型（図形の棒グラフ） |
| 文字の透過 | 無視され、濃いまま表示される | 薄い色を指定する |
| Noto Sans JP の Black・Medium 指定 | 太さの指定が残らない | 通常と `bold` の2段階 |

自分で型を足すときは `scripts/lib/deck.js` に描画を書き、`npm test` を通してから、手順6で実際に変換して確認する。
