"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { execFileSync } = require("node:child_process");
const JSZip = require("jszip");
const { expand, buildDeck, widthEm, THEMES } = require("../lib/deck");

const EMU = 914400;
const deck = (...slides) => ({ title: "テスト", theme: "navy", slides });

async function unzip(outline) {
  const { pptx } = buildDeck(outline);
  const zip = await JSZip.loadAsync(await pptx.write({ outputType: "nodebuffer" }));
  const names = Object.keys(zip.files);
  const read = (n) => zip.files[n].async("string");
  const slides = names
    .filter((n) => /^ppt\/slides\/slide\d+\.xml$/.test(n))
    .sort((a, b) => Number(a.match(/\d+/)[0]) - Number(b.match(/\d+/)[0]));
  return { names, read, slides: await Promise.all(slides.map(read)) };
}

const textsOf = (xml) => [...xml.matchAll(/<a:t>([^<]*)<\/a:t>/g)].map((m) => m[1]);

const sample = {
  cover: { type: "cover", title: "その作業、\nまだ手作業？", subtitle: "副題", presenter: "発表者" },
  section: { type: "section", number: "01", title: "現状の課題" },
  impact: { type: "impact", text: "時間は、戻らない。", sub: "補足" },
  reveal: { type: "reveal", question: "一番の無駄は何か？", answer: "探す時間", detail: "補足" },
  mask: { type: "mask", before: "成果を決めるのは", hidden: "準備", after: "です" },
  bigNumber: { type: "bigNumber", headline: "削減できた時間", value: "87", unit: "%", caption: "1日あたり", source: "架空の例" },
  bars: { type: "bars", headline: "作業時間", unit: "分", bars: [{ label: "導入前", value: 30 }, { label: "導入後", value: 4 }], highlight: 1, source: "架空の例" },
  beforeAfter: { type: "beforeAfter", headline: "変化", before: { title: "導入前", points: ["手作業"] }, after: { title: "導入後", points: ["自動化"] } },
  buildUp: { type: "buildUp", headline: "3つの手順", steps: [{ title: "聞く", desc: "説明" }, { title: "組む" }, { title: "作る" }] },
  spotlight: { type: "spotlight", headline: "論点", items: ["速さ", "正確さ", "費用"] },
  checklist: { type: "checklist", headline: "確認項目", items: ["目的", "対象", "行動"] },
  zoom: { type: "zoom", text: "今すぐ" },
  cards: { type: "cards", headline: "理由", cards: [{ title: "速い", body: "説明" }, { title: "安い", body: "説明" }, { title: "簡単", body: "説明" }] },
  compare: { type: "compare", headline: "選択肢", options: [{ name: "案A", points: ["安い"] }, { name: "案B", points: ["速い"] }], recommend: 1 },
  quote: { type: "quote", quote: "準備が八割", by: "架空の人物" },
  cta: { type: "cta", headline: "今日から始める", action: "まず1つ自動化する", contact: "example.com" },
};
const all = Object.values(sample);

test("段階表示の型は手順の数だけスライドに展開する", () => {
  const out = expand(deck(sample.buildUp));
  assert.deepEqual(out.map((s) => s.step), [1, 2, 3]);
});

test("型ごとの展開枚数", () => {
  const count = (s) => expand(deck(s)).length;
  assert.equal(count(sample.reveal), 2);
  assert.equal(count(sample.mask), 2);
  assert.equal(count(sample.spotlight), 3);
  assert.equal(count(sample.checklist), 3);
  assert.equal(count(sample.zoom), 3);
  assert.equal(count(sample.cover), 1);
});

test("未知の型はスライド番号つきで拒否する", () => {
  assert.throws(() => expand(deck(sample.cover, { type: "nazo" })), /2枚目.*nazo/s);
});

test("必須項目の欠落と数字の出典なしは、まとめて拒否する", () => {
  const bad = deck(
    { type: "impact" },
    { ...sample.bigNumber, source: undefined },
    { ...sample.bars, source: "" }
  );
  assert.throws(() => expand(bad), (e) => /1枚目.*text/.test(e.message) && /2枚目.*source/.test(e.message) && /3枚目.*source/.test(e.message));
});

test("件数が範囲外なら拒否する", () => {
  assert.throws(() => expand(deck({ ...sample.cards, cards: [sample.cards.cards[0]] })), /cards/);
  assert.throws(() => expand(deck({ ...sample.compare, recommend: 5 })), /recommend/);
});

test("半角は全角より狭く数える", () => {
  assert.ok(widthEm("abcd") < widthEm("あいうえ"));
  assert.equal(widthEm("あい"), 2);
});

test("はみ出す見出しは項目名つきで拒否する", () => {
  const long = { ...sample.cards, headline: "とても長い見出し".repeat(5) };
  assert.throws(() => buildDeck(deck(long)), /1枚目.*headline/s);
});

test("折り返しで最後の行が1〜2字になる本文は拒否する", () => {
  const widow = { ...sample.cards, cards: [{ title: "短い", body: "あいうえおかきくけこさ" }, sample.cards.cards[1], sample.cards.cards[2]] };
  assert.throws(() => buildDeck(deck(widow)), /cards\[0\]\.body.*最後の行/s);
  widow.cards[0] = { title: "短い", body: "あいうえお\nかきくけこさ" };
  assert.doesNotThrow(() => buildDeck(deck(widow)));
});

test("表紙の長い題名は改行を入れれば通る", () => {
  const one = "一行では入りきらないほど長い題名の場合です";
  assert.throws(() => buildDeck(deck({ type: "cover", title: one })), /title/);
  assert.doesNotThrow(() => buildDeck(deck({ type: "cover", title: "一行では入りきらない\nほど長い題名の場合" })));
});

test("全ての型を全テーマで生成でき、要素はスライド内に収まる", async () => {
  for (const theme of Object.keys(THEMES)) {
    const { slides } = await unzip({ theme, title: "t", slides: all });
    assert.equal(slides.length, expand({ theme, slides: all }).length);
    for (const [i, xml] of slides.entries()) {
      for (const m of xml.matchAll(/<a:off x="(-?\d+)" y="(-?\d+)"\/><a:ext cx="(\d+)" cy="(\d+)"\/>/g)) {
        const [x, y, w, h] = m.slice(1).map((v) => Number(v) / EMU);
        assert.ok(x >= 0 && y >= 0 && x + w <= 13.34 && y + h <= 7.51, `${theme} ${i + 1}枚目が枠外: ${x},${y},${w},${h}`);
      }
    }
  }
});

test("変換で崩れる要素（グラフ・画像・他フォント）を使わない", async () => {
  const { names, slides } = await unzip(deck(...all));
  assert.ok(!names.some((n) => /ppt\/(charts\/chart|media\/.)/.test(n)));
  const fonts = new Set(slides.flatMap((x) => [...x.matchAll(/typeface="([^"]*)"/g)].map((m) => m[1])));
  assert.deepEqual([...fonts], ["Noto Sans JP"]);
});

test("ビルドアップは未表示の手順も同じ位置に薄く置き、表示分だけ説明を出す", async () => {
  const { slides } = await unzip(deck(sample.buildUp));
  const offsets = slides.map((x) => [...x.matchAll(/<a:off [^>]*\/>/g)].map((m) => m[0]));
  assert.ok(textsOf(slides[0]).includes("作る"));
  assert.ok(textsOf(slides[0]).includes("説明"));
  assert.ok(offsets[0].every((o) => offsets[2].includes(o)));
});

test("伏字は1枚目に答えを含めない", async () => {
  const { slides } = await unzip(deck(sample.mask));
  assert.ok(!textsOf(slides[0]).includes("準備"));
  assert.ok(textsOf(slides[1]).includes("準備"));
});

test("スピーカーノートは配列なら展開先ごとに、文字列なら全てに入る", () => {
  const perStep = expand(deck({ ...sample.reveal, notes: ["問う", "答える"] }));
  assert.deepEqual(perStep.map((s) => s.notes), ["問う", "答える"]);
  const same = expand(deck({ ...sample.reveal, notes: "共通" }));
  assert.deepEqual(same.map((s) => s.notes), ["共通", "共通"]);
});

test("ノートが pptx に書き出される", async () => {
  const { names, read } = await unzip(deck({ ...sample.impact, notes: "ここで間を置く" }));
  const notes = await Promise.all(names.filter((n) => /notesSlides\/notesSlide\d+\.xml$/.test(n)).map(read));
  assert.ok(notes.join("").includes("ここで間を置く"));
});

test("CLI は pptx を作り Drive アップロード用の参照を出力する", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "deck-"));
  const input = path.join(dir, "outline.json");
  const output = path.join(dir, "deck.pptx");
  fs.writeFileSync(input, JSON.stringify(deck(sample.cover)));
  const out = execFileSync("node", [path.join(__dirname, "..", "build.js"), input, output], { encoding: "utf8" });
  assert.match(out, new RegExp(`sha256:[0-9a-f]{64}:${output}`));
  assert.ok(fs.statSync(output).size > 0);
  fs.rmSync(dir, { recursive: true });
});

test("同梱の例はそのまま生成できる", () => {
  const dir = path.join(__dirname, "..", "examples");
  const files = fs.readdirSync(dir).filter((f) => f.endsWith(".json"));
  assert.ok(files.length >= 2);
  for (const f of files) assert.doesNotThrow(() => buildDeck(JSON.parse(fs.readFileSync(path.join(dir, f), "utf8"))), f);
});

const SCRIPTS = path.join(__dirname, "..");
const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), "deck-"));

test("空文字の theme は使える値を示して拒否する", () => {
  assert.throws(() => expand({ theme: "", slides: [sample.cover] }), /theme は navy/);
});

test("オブジェクトでないスライドは枚数つきで拒否する", () => {
  assert.throws(() => expand(deck(sample.cover, null, 3)), (e) => /2枚目: オブジェクト/.test(e.message) && /3枚目: オブジェクト/.test(e.message));
});

test("数値で書いた文字列項目は文字列にするよう案内する", () => {
  assert.throws(() => expand(deck({ ...sample.bigNumber, value: 120 })), /value は文字列で指定（例: "120"）/);
});

test("範囲外や数値でない highlight と recommend は拒否する", () => {
  assert.throws(() => expand(deck({ ...sample.bars, highlight: 9 })), /highlight/);
  assert.throws(() => expand(deck({ ...sample.bars, highlight: "1" })), /highlight/);
  assert.throws(() => expand(deck({ ...sample.compare, recommend: "1" })), /recommend/);
  assert.doesNotThrow(() => expand(deck({ ...sample.bars, highlight: undefined })));
});

test("CLI は notes の無いスライドを知らせる", () => {
  const dir = tmp();
  const input = path.join(dir, "outline.json");
  fs.writeFileSync(input, JSON.stringify(deck({ ...sample.cover, notes: "話す" }, sample.impact, { ...sample.reveal, notes: ["問う"] })));
  const out = execFileSync("node", [path.join(SCRIPTS, "build.js"), input, path.join(dir, "deck.pptx")], { encoding: "utf8" });
  assert.match(out, /notes が空のスライド: 2, 4/);
  fs.rmSync(dir, { recursive: true });
});

test("テストが使う依存は package.json に宣言する", () => {
  const pkg = require("../package.json");
  assert.ok(pkg.devDependencies?.jszip);
});

test("build.sh は依存の導入が途中で止まった状態なら入れ直す", () => {
  const dir = tmp();
  const bin = path.join(dir, "bin");
  fs.mkdirSync(bin);
  fs.mkdirSync(path.join(dir, "node_modules", "pptxgenjs"), { recursive: true });
  fs.copyFileSync(path.join(SCRIPTS, "build.sh"), path.join(dir, "build.sh"));
  fs.writeFileSync(path.join(bin, "npm"), `#!/bin/sh\necho "$1" >> "${dir}/npm.log"\n`, { mode: 0o755 });
  fs.writeFileSync(path.join(bin, "node"), "#!/bin/sh\n", { mode: 0o755 });
  const run = () => execFileSync("bash", [path.join(dir, "build.sh")], { env: { ...process.env, PATH: `${bin}:${process.env.PATH}` } });
  run();
  run();
  assert.equal(fs.readFileSync(path.join(dir, "npm.log"), "utf8"), "ci\n");
  fs.rmSync(dir, { recursive: true });
});

test("preview.sh は実行フォルダの Python ファイルを読み込まない", () => {
  const dir = tmp();
  fs.writeFileSync(path.join(dir, "PIL.py"), `open(${JSON.stringify(path.join(dir, "loaded"))}, "w")\n`);
  fs.writeFileSync(
    path.join(dir, "a.pdf"),
    "%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 160 90]>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n"
  );
  execFileSync("bash", [path.join(SCRIPTS, "preview.sh"), "a.pdf", "out"], { cwd: dir, stdio: "pipe" });
  assert.ok(!fs.existsSync(path.join(dir, "loaded")));
  assert.ok(fs.existsSync(path.join(dir, "out", "sheet-01.png")), "一覧画像が作られる");
  fs.rmSync(dir, { recursive: true });
});
