#!/usr/bin/env node
"use strict";
// 使い方: node build.js outline.json deck.pptx
const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");

async function main() {
  const [input, output] = process.argv.slice(2);
  if (!input || !output) throw new Error("使い方: node build.js <outline.json> <deck.pptx>");
  const { buildDeck } = require("./lib/deck");
  const { pptx, specs } = buildDeck(JSON.parse(fs.readFileSync(input, "utf8")));
  const out = path.resolve(output);
  fs.mkdirSync(path.dirname(out), { recursive: true });
  await pptx.writeFile({ fileName: out });
  const hash = crypto.createHash("sha256").update(fs.readFileSync(out)).digest("hex");
  console.log(`スライド: ${specs.length}枚`);
  console.log(specs.map((s, i) => `  ${i + 1}: ${s.type}（outline ${s.index}番 / 段階${s.step}）`).join("\n"));
  const silent = specs.flatMap((s, i) => (s.notes ? [] : [i + 1]));
  if (silent.length) console.log(`注意: notes が空のスライド: ${silent.join(", ")}`);
  console.log(`出力: ${out}`);
  console.log(`アップロード用参照: sha256:${hash}:${out}`);
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
