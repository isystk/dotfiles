---
name: mindmap-maker
description: 指定したテーマの説明をマインドマップ（ロジック図）にして、プレゼン用の台本も作るスキル。ローカル専用ツール mindmap-studio に図を書き出し、枝を順に開きながら話せる状態にする。未導入なら導入から行う。「〜を説明するマインドマップを作って」「テーマを図にしてプレゼンしたい」「マインドマップと台本を作って」「mindmap-studio を入れて」等の依頼で使用する。スライド資料は gslides-maker、ドラマや番組の台本は script-writer の対象。
---

# mindmap-maker

テーマを、順に開いて話せるロジック図と台本にします。ツールは npm パッケージ [@isystk/mindmap-studio](https://www.npmjs.com/package/@isystk/mindmap-studio) で、図と台本は `~/.mindmap-studio/` に保存されます。このスキルはコードと書式の写しを持ちません。

版は `0.1.0` に固定します。`@latest` や版の省略はしません。版を上げるのは、ユーザーに頼まれたときだけです（このファイルの番号を直します）。

## 1. 導入と起動

1. `node --version` が 22 以上であることを確認します。
2. `curl -s http://127.0.0.1:4600/` の応答に `Mindmap Studio` があれば起動済みです。無ければ次をバックグラウンドで起動します。導入は `npx` が行います。

   ```bash
   npx -y @isystk/mindmap-studio@0.1.0
   ```

   4600番を別のアプリが使っているときは `PORT=4700` を付け、以降の URL も読み替えます。
3. 次のコマンドで `map.json` の書式を読みます。書式はここが正です。

   ```bash
   npx -y @isystk/mindmap-studio@0.1.0 format
   ```

導入だけを頼まれた場合は、ここで URL を伝えて終わります。

## 2. 聞き取り

テーマ、聞き手、発表時間のうち、依頼に無いものを1つずつ聞きます。「任せる」と言われたら、一般向け・5分にします。

## 3. 調査

事実、数値、固有名詞を含むテーマは、一次資料で確認して URL を控えます。確認できなかった内容は図にも台本にも入れず、最後に報告します。

## 4. 図の構成

- 根はテーマです。大枝は3〜5個で、話す順に並べます。
- 項目の文字は20字程度までの語句にします。文章は `note` に書きます。
- **すべての項目に `note` を入れます。** その場でそのまま読み上げる「です・ます」調の文章です。
- 発表順は深さ優先（親、その子、次の兄弟）です。この順に読んで話がつながるように書きます。
- `note` の合計は、1分あたり約300字を目安にします（5分なら約1,500字）。
- 出典のある項目には `hyperlink` を付けます。

## 5. 書き出し

作業ファイルは `~/.mindmap-studio/map.json` の1つだけなので、書き換える前に必ず退避します。`date +%Y%m%d-%H%M%S` で日時を調べ、ファイル名へ直接書きます。

```bash
mkdir -p ~/.mindmap-studio/backup
cp ~/.mindmap-studio/map.json ~/.mindmap-studio/backup/20260101-120000.json
```

そのあと `map.json` を Read して、`theme` と `layout` は残し、`root` を新しい図に置き換えます。

## 6. 台本

```bash
npx -y @isystk/mindmap-studio@0.1.0 export ~/.mindmap-studio/map.json ~/.mindmap-studio/scripts/テーマ名.md
```

- 「メモが無い項目」が表示されたら、`map.json` に足して書き出し直します。
- 字数が目安から2割以上ずれたら調整します。
- 書き出した台本の末尾に、`## 出典` として URL を足します。
- 台本を直すときは `map.json` の `note` を直して書き出し直します。

## 7. 確認と引き渡し

1. `curl -s http://127.0.0.1:4600/api/map | jq '{error, warnings}'` で、`error` が `null`、`warnings` が空であることを確認します。
2. ブラウザを開きます。Mac は `open http://127.0.0.1:4600/`、この dotfiles を入れた WSL は `zsh -ic 'open http://127.0.0.1:4600/'` です。開けなければ URL を伝えます。
3. 次を報告します。
   - URL と台本のパス
   - 退避した図のパス（戻すときは `map.json` へコピーします）
   - 確認できずに外した内容
   - 発表のしかた: 「Presenter view」を開いてから「Present」を押し、→ / ← で進みます
