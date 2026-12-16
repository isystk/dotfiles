"use strict";
// outline.json から Google スライドで編集できる pptx を組み立てる。
// 変換で崩れる要素（ネイティブグラフ・画像・文字の透過・Noto Sans JP 以外のフォント）は使わない。
const PptxGenJS = require("pptxgenjs");

const FONT = "Noto Sans JP";
const W = 13.333;
const H = 7.5;
const MX = 0.8; // 左右の余白
const CW = W - MX * 2;
const PAD = 0.2; // テキストボックス内側の余白の見込み
const LINE = 1.35; // 行の高さ（文字サイズ比）

const THEMES = {
  navy: { dark: "0B1F3A", ink: "0B1F3A", accent: "E85A24", accentOnDark: "FF8A5C" },
  mono: { dark: "111111", ink: "111111", accent: "B45309", accentOnDark: "FFC400" },
  blue: { dark: "1D4ED8", ink: "1F2937", accent: "2563EB", accentOnDark: "FDE047" },
};
const COMMON = { paper: "FFFFFF", muted: "6B7280", dim: "E5E7EB", dimText: "9CA3AF", soft: "F3F4F6", onDark: "FFFFFF", mutedOnDark: "CBD5E1" };

// ---- 検証と展開 ----

const isText = (v) => typeof v === "string" && v.trim() !== "";

const REQUIRED = {
  cover: ["title"],
  section: ["title"],
  impact: ["text"],
  reveal: ["question", "answer"],
  mask: ["before", "hidden"],
  bigNumber: ["headline", "value", "source"],
  bars: ["headline", "source"],
  beforeAfter: ["headline"],
  buildUp: ["headline"],
  spotlight: ["headline"],
  checklist: ["headline"],
  zoom: ["text"],
  cards: ["headline"],
  compare: ["headline"],
  quote: ["quote"],
  cta: ["headline", "action"],
};

const LISTS = {
  bars: ["bars", 2, 5],
  buildUp: ["steps", 2, 4],
  spotlight: ["items", 2, 5],
  checklist: ["items", 2, 5],
  cards: ["cards", 2, 4],
  compare: ["options", 2, 3],
};

function validate(s) {
  const errors = [];
  if (s === null || typeof s !== "object") return ["オブジェクトではない"];
  if (!REQUIRED[s.type]) return [`未知の型 "${s.type}"（使える型: ${Object.keys(REQUIRED).join(", ")}）`];
  for (const key of REQUIRED[s.type]) {
    if (isText(s[key])) continue;
    errors.push(typeof s[key] === "number" ? `${key} は文字列で指定（例: "${s[key]}"）` : `${key} が必要`);
  }
  if (LISTS[s.type]) {
    const [key, min, max] = LISTS[s.type];
    const list = s[key];
    if (!Array.isArray(list) || list.length < min || list.length > max) errors.push(`${key} は ${min}〜${max} 件`);
    else {
      const need = { bars: "label", buildUp: "title", cards: "title", compare: "name" }[s.type];
      list.forEach((item, i) => {
        if (!isText(need ? item?.[need] : item)) errors.push(`${key}[${i}]${need ? "." + need : ""} が必要`);
        if (s.type === "bars" && !(Number.isFinite(item?.value) && item.value >= 0)) errors.push(`${key}[${i}].value は 0 以上の数値`);
        if (s.type === "compare" && !Array.isArray(item?.points)) errors.push(`${key}[${i}].points は配列`);
      });
      const pick = { bars: "highlight", compare: "recommend" }[s.type];
      if (pick && s[pick] !== undefined && !(Number.isInteger(s[pick]) && list[s[pick]])) errors.push(`${pick} は ${key} の番号（0 始まり）`);
    }
  }
  if (s.type === "beforeAfter") {
    for (const side of ["before", "after"]) {
      if (!isText(s[side]?.title) || !Array.isArray(s[side]?.points)) errors.push(`${side} には title と points が必要`);
    }
  }
  return errors;
}

const STEPS = {
  reveal: () => 2,
  mask: () => 2,
  zoom: () => 3,
  buildUp: (s) => s.steps.length,
  spotlight: (s) => s.items.length,
  checklist: (s) => s.items.length,
};

function fail(errors) {
  throw new Error("outline に問題があります:\n" + errors.map((e) => "- " + e).join("\n"));
}

// outline の 1 要素を、実際のスライド（段階表示は複数枚）に展開する。
function expand(outline) {
  if (!Array.isArray(outline?.slides) || outline.slides.length === 0) fail(["slides が空"]);
  if (outline.theme !== undefined && !THEMES[outline.theme]) fail([`theme は ${Object.keys(THEMES).join(" / ")}`]);
  const errors = outline.slides.flatMap((s, i) => validate(s).map((e) => `${i + 1}枚目${s?.type ? `（${s.type}）` : ""}: ${e}`));
  if (errors.length) fail(errors);
  return outline.slides.flatMap((s, i) => {
    const total = STEPS[s.type] ? STEPS[s.type](s) : 1;
    return Array.from({ length: total }, (_, n) => ({
      ...s,
      index: i + 1,
      step: n + 1,
      notes: Array.isArray(s.notes) ? s.notes[n] ?? "" : s.notes ?? "",
    }));
  });
}

// ---- 描画の部品 ----

// 全角を 1 とした文字列の幅
function widthEm(str) {
  let em = 0;
  for (const ch of str) {
    const c = ch.codePointAt(0);
    em += c <= 0x7f || (c >= 0xff61 && c <= 0xff9f) ? 0.6 : 1;
  }
  return em;
}

function fitProblem(value, box, pt, noWrap) {
  const usable = box.w - PAD;
  const lines = String(value).split("\n");
  const perLine = Math.floor((usable * 72) / pt);
  const rows = lines.reduce((sum, l) => sum + Math.max(1, Math.ceil((widthEm(l) * pt) / 72 / usable)), 0);
  if (noWrap && rows > lines.length) return `1行は全角${perLine}字まで。意味の切れ目で \\n を入れるか短くする`;
  const widow = lines.some((l) => {
    const rest = widthEm(l) % perLine;
    return widthEm(l) > perLine && rest > 0 && rest <= 2;
  });
  if (widow) return `最後の行が1〜2字になる。\\n で区切るか短くする（1行は全角${perLine}字まで）`;
  if ((rows * pt * LINE) / 72 > box.h + 0.01) {
    const max = Math.floor((box.h * 72) / (pt * LINE));
    return `入りきらない（全角${perLine}字×${max}行まで）`;
  }
  return null;
}

function canvas(pptx, slide, ctx) {
  const text = (field, value, box, style = {}) => {
    const { pt = 24, noWrap = false, ...rest } = style;
    const problem = fitProblem(value, box, pt, noWrap);
    if (problem) ctx.errors.push(`${ctx.spec.index}枚目（${ctx.spec.type}）の ${field}: ${problem}: "${value}"`);
    slide.addText(String(value), { ...box, fontFace: FONT, fontSize: pt, color: ctx.theme.ink, margin: 0, align: "left", valign: "middle", ...rest });
  };
  const rect = (box, color, extra = {}) => slide.addShape(pptx.ShapeType.rect, { ...box, fill: { color }, line: { color, width: 0 }, ...extra });
  const card = (box, color, extra = {}) =>
    slide.addShape(pptx.ShapeType.roundRect, { ...box, fill: { color }, line: { color, width: 0 }, rectRadius: 0.12, ...extra });
  const dark = () => (slide.background = { color: ctx.theme.dark });
  const headline = (value) => {
    rect({ x: MX, y: 0.55, w: 0.12, h: 0.8 }, ctx.theme.accent);
    text("headline", value, { x: MX + 0.3, y: 0.45, w: CW - 0.3, h: 1.0 }, { pt: 34, bold: true, noWrap: true });
  };
  const source = (value) => text("source", "出典: " + value, { x: MX, y: 6.75, w: CW - 1.2, h: 0.35 }, { pt: 12, color: COMMON.muted, noWrap: true });
  return { slide, text, rect, card, dark, headline, source };
}

const CENTER = { align: "center" };
const block = (y, h) => ({ x: MX, y, w: CW, h });

// n 個の列の位置
const columns = (n, gap, y, h) => {
  const w = (CW - gap * (n - 1)) / n;
  return Array.from({ length: n }, (_, i) => ({ x: MX + i * (w + gap), y, w, h }));
};

const inset = (b, d = 0.2) => ({ x: b.x + d, y: b.y, w: b.w - d * 2, h: b.h });

// 縦に並ぶ項目（spotlight / checklist）
function rows(c, ctx, items, isOn, mark) {
  const h = 0.85;
  const gap = 0.18;
  const top = 1.8 + (4.9 - (items.length * (h + gap) - gap)) / 2;
  items.forEach((item, i) => {
    const on = isOn(i);
    const y = top + i * (h + gap);
    c.card({ x: MX, y, w: CW, h }, on ? COMMON.soft : COMMON.paper);
    c.rect({ x: MX, y, w: 0.12, h }, on ? ctx.theme.accent : COMMON.dim);
    c.text(`items[${i}] の番号`, mark(i, on), { x: MX + 0.3, y, w: 0.8, h }, { pt: 24, bold: true, color: on ? ctx.theme.accent : COMMON.dimText, ...CENTER });
    c.text(`items[${i}]`, item, { x: MX + 1.3, y, w: CW - 1.5, h }, { pt: 28, bold: on, color: on ? ctx.theme.ink : COMMON.dimText, noWrap: true });
  });
}

// ---- 型ごとの描画 ----

const DRAW = {
  cover(c, s, ctx) {
    c.dark();
    c.rect({ x: MX, y: 1.0, w: 1.4, h: 0.1 }, ctx.theme.accentOnDark);
    c.text("title", s.title, block(1.4, 3.2), { pt: 54, bold: true, color: COMMON.onDark, noWrap: true });
    if (s.subtitle) c.text("subtitle", s.subtitle, block(4.8, 0.7), { pt: 24, color: COMMON.mutedOnDark });
    if (s.presenter) c.text("presenter", s.presenter, block(6.2, 0.5), { pt: 16, color: COMMON.mutedOnDark });
  },
  section(c, s, ctx) {
    c.dark();
    if (s.number) c.text("number", s.number, block(1.3, 2.3), { pt: 120, bold: true, color: ctx.theme.accentOnDark, noWrap: true });
    c.text("title", s.title, block(3.9, 1.7), { pt: 44, bold: true, color: COMMON.onDark, noWrap: true });
  },
  impact(c, s) {
    c.dark();
    c.text("text", s.text, block(1.6, 3.2), { pt: 60, bold: true, color: COMMON.onDark, noWrap: true, ...CENTER });
    if (s.sub) c.text("sub", s.sub, block(5.2, 0.8), { pt: 22, color: COMMON.mutedOnDark, ...CENTER });
  },
  reveal(c, s, ctx) {
    const open = s.step === 2;
    c.text("question", s.question, block(0.9, 2.1), { pt: 40, bold: true, noWrap: true, ...CENTER });
    c.card({ x: 2.0, y: 3.3, w: W - 4, h: 2.4 }, open ? ctx.theme.dark : COMMON.soft);
    c.text("answer", open ? s.answer : "？", { x: 2.2, y: 3.4, w: W - 4.4, h: 2.2 }, {
      pt: 54, bold: true, noWrap: true, color: open ? ctx.theme.accentOnDark : COMMON.dimText, ...CENTER,
    });
    if (s.detail && open) c.text("detail", s.detail, block(6.0, 0.7), { pt: 20, color: COMMON.muted, ...CENTER });
  },
  mask(c, s, ctx) {
    const open = s.step === 2;
    c.text("before", s.before, block(1.0, 1.2), { pt: 36, bold: true, noWrap: true, ...CENTER });
    c.card({ x: 2.6, y: 2.6, w: W - 5.2, h: 2.2 }, open ? ctx.theme.accent : ctx.theme.dark);
    c.text("hidden", open ? s.hidden : "？？？", { x: 2.8, y: 2.7, w: W - 5.6, h: 2.0 }, { pt: 66, bold: true, color: COMMON.onDark, noWrap: true, ...CENTER });
    if (s.after) c.text("after", s.after, block(5.2, 1.0), { pt: 36, bold: true, noWrap: true, ...CENTER });
  },
  bigNumber(c, s, ctx) {
    c.headline(s.headline);
    const unit = s.unit ?? "";
    const runs = s.value + unit;
    if ((widthEm(s.value) * 170 + widthEm(unit) * 64) / 72 > CW - PAD) ctx.errors.push(`${s.index}枚目（bigNumber）の value: 大きすぎる: "${runs}"`);
    c.slide.addText(
      [{ text: s.value, options: { fontSize: 170 } }, { text: unit, options: { fontSize: 64 } }],
      { ...block(1.7, 3.6), fontFace: FONT, bold: true, color: ctx.theme.accent, align: "center", valign: "middle", margin: 0 }
    );
    if (s.caption) c.text("caption", s.caption, block(5.5, 0.9), { pt: 28, ...CENTER });
    c.source(s.source);
  },
  // ネイティブグラフは変換で画像化し項目名が消えるため、図形で描く
  bars(c, s, ctx) {
    c.headline(s.headline);
    const max = Math.max(...s.bars.map((b) => b.value)) || 1;
    const base = 5.8;
    columns(s.bars.length, 0.6, 0, 0).forEach((col, i) => {
      const bar = s.bars[i];
      const hi = i === s.highlight;
      const h = Math.max(0.06, (bar.value / max) * 3.3);
      const w = Math.min(col.w, 2.6);
      const x = col.x + (col.w - w) / 2;
      c.rect({ x, y: base - h, w, h }, hi ? ctx.theme.accent : COMMON.dim);
      c.text(`bars[${i}].display`, bar.display ?? `${bar.value}${s.unit ?? ""}`, { x: col.x, y: base - h - 0.75, w: col.w, h: 0.7 }, {
        pt: 30, bold: true, color: hi ? ctx.theme.accent : ctx.theme.ink, noWrap: true, ...CENTER,
      });
      c.text(`bars[${i}].label`, bar.label, { x: col.x, y: base + 0.1, w: col.w, h: 0.6 }, { pt: 20, noWrap: true, ...CENTER });
    });
    c.rect({ x: MX, y: base, w: CW, h: 0.03 }, COMMON.muted);
    c.source(s.source);
  },
  beforeAfter(c, s, ctx) {
    c.headline(s.headline);
    const boxes = [{ x: MX, y: 2.1, w: 5.2, h: 4.1 }, { x: W - MX - 5.2, y: 2.1, w: 5.2, h: 4.1 }];
    [s.before, s.after].forEach((side, i) => {
      const after = i === 1;
      const b = boxes[i];
      c.card(b, after ? ctx.theme.dark : COMMON.soft);
      c.text("title", side.title, { ...inset(b, 0.35), y: b.y + 0.3, h: 0.8 }, { pt: 28, bold: true, color: after ? ctx.theme.accentOnDark : COMMON.muted, noWrap: true });
      c.text("points", side.points.join("\n"), { ...inset(b, 0.35), y: b.y + 1.3, h: b.h - 1.6 }, {
        pt: 28, color: after ? COMMON.onDark : ctx.theme.ink, valign: "top", paraSpaceAfter: 12,
      });
    });
    c.slide.addShape("rightArrow", { x: W / 2 - 0.4, y: 3.8, w: 0.8, h: 0.8, fill: { color: ctx.theme.accent }, line: { color: ctx.theme.accent, width: 0 } });
  },
  buildUp(c, s, ctx) {
    c.headline(s.headline);
    columns(s.steps.length, 0.35, 2.1, 4.2).forEach((b, i) => {
      const on = i < s.step;
      const step = s.steps[i];
      c.card(b, on ? ctx.theme.dark : COMMON.soft);
      c.text("番号", String(i + 1), { ...inset(b), y: b.y + 0.3, h: 1.1 }, { pt: 54, bold: true, color: on ? ctx.theme.accentOnDark : COMMON.dimText, ...CENTER });
      c.text(`steps[${i}].title`, step.title, { ...inset(b), y: b.y + 1.6, h: 0.9 }, { pt: 26, bold: true, color: on ? COMMON.onDark : COMMON.dimText, ...CENTER });
      if (on && step.desc) c.text(`steps[${i}].desc`, step.desc, { ...inset(b), y: b.y + 2.6, h: 1.4 }, { pt: 18, color: COMMON.mutedOnDark, valign: "top", ...CENTER });
    });
  },
  spotlight(c, s, ctx) {
    c.headline(s.headline);
    rows(c, ctx, s.items, (i) => i === s.step - 1, (i) => String(i + 1));
  },
  checklist(c, s, ctx) {
    c.headline(s.headline);
    rows(c, ctx, s.items, (i) => i < s.step, (i, on) => (on ? "✓" : "□"));
  },
  zoom(c, s, ctx) {
    c.dark();
    const pt = [44, 72, 110][s.step - 1];
    c.text("text", s.text, block(1.5, 4.5), { pt, bold: true, noWrap: true, color: s.step === 3 ? ctx.theme.accentOnDark : COMMON.onDark, ...CENTER });
  },
  cards(c, s, ctx) {
    c.headline(s.headline);
    columns(s.cards.length, 0.35, 2.3, 3.7).forEach((b, i) => {
      c.card(b, COMMON.soft);
      c.rect({ x: b.x + 0.25, y: b.y + 0.35, w: 0.7, h: 0.09 }, ctx.theme.accent);
      c.text(`cards[${i}].title`, s.cards[i].title, { ...inset(b), y: b.y + 0.65, h: 1.0 }, { pt: 24, bold: true });
      if (s.cards[i].body) c.text(`cards[${i}].body`, s.cards[i].body, { ...inset(b), y: b.y + 1.8, h: 1.7 }, { pt: s.cards.length > 3 ? 18 : 22, valign: "top" });
    });
  },
  compare(c, s, ctx) {
    c.headline(s.headline);
    columns(s.options.length, 0.35, 2.2, 3.9).forEach((b, i) => {
      const pick = i === s.recommend;
      const option = s.options[i];
      c.card(b, pick ? ctx.theme.dark : COMMON.soft);
      if (pick) c.text("推奨", "おすすめ", { ...inset(b), y: b.y + 0.15, h: 0.45 }, { pt: 16, bold: true, color: ctx.theme.accentOnDark, ...CENTER });
      c.text(`options[${i}].name`, option.name, { ...inset(b), y: b.y + 0.65, h: 0.8 }, { pt: 26, bold: true, color: pick ? COMMON.onDark : ctx.theme.ink, noWrap: true, ...CENTER });
      c.text(`options[${i}].points`, option.points.join("\n"), { ...inset(b, 0.3), y: b.y + 1.7, h: 2.0 }, {
        pt: 22, color: pick ? COMMON.onDark : ctx.theme.ink, valign: "top", paraSpaceAfter: 6,
      });
    });
  },
  quote(c, s, ctx) {
    c.text("引用符", "“", { x: MX, y: 0.5, w: 2, h: 1.9 }, { pt: 100, bold: true, color: ctx.theme.accent });
    c.text("quote", s.quote, block(2.3, 2.9), { pt: 44, bold: true, noWrap: true, ...CENTER });
    if (s.by) c.text("by", "— " + s.by, block(5.5, 0.6), { pt: 20, color: COMMON.muted, align: "right" });
  },
  cta(c, s, ctx) {
    c.dark();
    c.text("headline", s.headline, block(0.9, 2.3), { pt: 48, bold: true, color: COMMON.onDark, noWrap: true, ...CENTER });
    c.card({ x: 2.0, y: 3.6, w: W - 4, h: 1.5 }, ctx.theme.accent);
    c.text("action", s.action, { x: 2.2, y: 3.7, w: W - 4.4, h: 1.3 }, { pt: 32, bold: true, color: COMMON.onDark, noWrap: true, ...CENTER });
    if (s.contact) c.text("contact", s.contact, block(5.6, 0.6), { pt: 20, color: COMMON.mutedOnDark, ...CENTER });
  },
};

const DARK_TYPES = new Set(["cover", "section", "impact", "zoom", "cta"]);

function buildDeck(outline) {
  const specs = expand(outline);
  const theme = THEMES[outline.theme ?? "navy"];
  const pptx = new PptxGenJS();
  pptx.layout = "LAYOUT_WIDE";
  pptx.title = outline.title ?? "";
  pptx.theme = { headFontFace: FONT, bodyFontFace: FONT };
  const errors = [];
  specs.forEach((spec, i) => {
    const slide = pptx.addSlide();
    slide.background = { color: COMMON.paper };
    const ctx = { spec, theme, errors };
    const c = canvas(pptx, slide, ctx);
    DRAW[spec.type](c, spec, ctx);
    if (!DARK_TYPES.has(spec.type)) {
      c.text("ページ番号", String(i + 1), { x: W - MX - 0.8, y: 6.75, w: 0.8, h: 0.35 }, { pt: 12, color: COMMON.muted, align: "right" });
    }
    if (spec.notes) slide.addNotes(spec.notes);
  });
  if (errors.length) fail([...new Set(errors)]);
  return { pptx, specs };
}

module.exports = { expand, buildDeck, widthEm, THEMES };
