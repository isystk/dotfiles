// infographic.html を PNG に書き出し、レイアウトを自動検査する（render.sh が呼ぶ。ブラウザ操作は agent-browser CLI）
// 入力: $WORK_DIR/infographic.html（同じフォルダの base.css・fonts.css を読む）、$ICONS_DIR/*.svg
// 出力: $WORK_DIR/$OUT_NAME（PNG・2倍の解像度）、$WORK_DIR/qa.json。エラーがあれば終了コード 1
const { execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const MIN_FONT_PX = 14;
const WORK_DIR = process.env.WORK_DIR;
const ICONS_DIR = process.env.ICONS_DIR;
const OUT_NAME = process.env.OUT_NAME;
const SESSION = `infographic-${process.pid}`;
// 他の agent-browser / Chrome と衝突しないよう、実行ごとに使い捨てのプロファイルを使う
const PROFILE = fs.mkdtempSync(path.join(require('os').tmpdir(), 'infographic-profile-'));

// agent-browser を同じセッションで呼ぶ。eval は stdin でスクリプトを渡し、--json の result を返す
function ab(args, input) {
  const out = execFileSync('agent-browser', ['--session', SESSION, '--profile', PROFILE, ...args], {
    input, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024, stdio: ['pipe', 'pipe', 'inherit'],
  });
  return out;
}
function evalJs(script) {
  const out = ab(['--json', 'eval', '--stdin'], script);
  const j = JSON.parse(out);
  if (j.success === false) throw new Error(`eval 失敗: ${j.error || out}`);
  return j.data ? j.data.result : undefined;
}
// 関数をページ内で実行する（引数は JSON で渡す）
function inPage(fn, arg) {
  return evalJs(`(${fn.toString()})(${JSON.stringify(arg === undefined ? null : arg)})`);
}

// アイコンと星の展開（ページ内で実行）
function expandIcons(icons) {
  const bad = [];
  document.querySelectorAll('i[data-icon]').forEach((el) => {
    const name = el.dataset.icon;
    if (!icons[name]) { bad.push(name); return; }
    el.innerHTML = icons[name];
  });
  document.querySelectorAll('.stars').forEach((el) => {
    const max = parseInt(el.dataset.max || '5', 10);
    const score = parseFloat(el.dataset.score || '0');
    el.innerHTML = '';
    for (let i = 0; i < max; i++) {
      const s = document.createElement('span');
      s.className = 'ico' + (i < Math.round(score) ? '' : ' off');
      s.innerHTML = icons['star'];
      el.appendChild(s);
    }
    el.setAttribute('aria-label', `${score}/${max}`);
  });
  return bad;
}

// キャンバスの大きさ（<body data-width data-height>。data-height 無しは高さ可変）
function readDims() {
  const b = document.body;
  const w = parseInt(b.dataset.width || '1600', 10);
  const h = b.dataset.height ? parseInt(b.dataset.height, 10) : null;
  document.documentElement.style.setProperty('--canvas-w', w + 'px');
  if (h) {
    document.documentElement.style.setProperty('--canvas-h', h + 'px');
    b.setAttribute('data-fixed-height', '');
  } else {
    document.documentElement.style.setProperty('--canvas-h', '0px');
  }
  return { w, h };
}

// レイアウト検査（ページ内で実行）
function inspectLayout({ MIN_FONT_PX }) {
  const errs = [];
  const label = (el) => {
    const t = (el.textContent || '').trim().replace(/\s+/g, ' ').slice(0, 24);
    return `<${el.tagName.toLowerCase()}${el.className && typeof el.className === 'string' ? '.' + el.className.split(' ')[0] : ''}> 「${t}」`;
  };
  const body = document.body;
  const canvasW = parseInt(getComputedStyle(document.documentElement).getPropertyValue('--canvas-w'), 10);
  const fixed = body.hasAttribute('data-fixed-height');
  const canvasH = fixed ? parseInt(getComputedStyle(document.documentElement).getPropertyValue('--canvas-h'), 10) : body.scrollHeight;

  // 日本語フォント
  if (!document.fonts.check('16px NotoJP') || !document.fonts.check('700 16px NotoJP')) {
    errs.push('日本語フォント(NotoJP)が読み込めていない（fonts.css を確認）');
  }
  // 未置換のプレースホルダ
  if (/\{\{[^}]*\}\}/.test(body.innerText)) errs.push('未置換の {{...}} が残っている');
  // 壊れた画像
  document.querySelectorAll('img').forEach((im) => {
    if (!im.complete || im.naturalWidth === 0) errs.push(`画像が読み込めない: ${im.getAttribute('src')}`);
  });

  // 文字を持つノード
  const walker = document.createTreeWalker(body, NodeFilter.SHOW_TEXT);
  const texts = [];
  while (walker.nextNode()) {
    const n = walker.currentNode;
    if (!n.nodeValue.trim()) continue;
    const p = n.parentElement;
    if (!p || ['SCRIPT', 'STYLE', 'TITLE'].includes(p.tagName)) continue;
    const cs = getComputedStyle(p);
    if (cs.display === 'none' || cs.visibility === 'hidden') continue;
    const r = document.createRange();
    r.selectNodeContents(n);
    const rect = r.getBoundingClientRect();
    if (rect.width === 0 || rect.height === 0) continue;
    texts.push({ el: p, rect, size: parseFloat(cs.fontSize) });
  }

  // 最小文字サイズ
  const seenSmall = new Set();
  for (const t of texts) {
    if (t.size < MIN_FONT_PX && !seenSmall.has(t.el)) {
      seenSmall.add(t.el);
      errs.push(`文字が小さい(${t.size}px < ${MIN_FONT_PX}px): ${label(t.el)}`);
    }
  }
  // キャンバス外へのはみ出し
  const seenOut = new Set();
  for (const t of texts) {
    const r = t.rect;
    if ((r.right > canvasW + 1 || r.left < -1 || (fixed && r.bottom > canvasH + 1)) && !seenOut.has(t.el)) {
      seenOut.add(t.el);
      errs.push(`キャンバス外にはみ出し: ${label(t.el)}`);
    }
  }
  // 要素内の文字あふれ（ブロック要素の中身が枠より大きい）
  const seenOv = new Set();
  document.querySelectorAll('body *').forEach((el) => {
    const cs = getComputedStyle(el);
    if (cs.display === 'inline' || cs.display === 'contents' || cs.display === 'none') return;
    if (!(el.textContent || '').trim()) return;
    if (el.clientWidth === 0 || el.clientHeight === 0) return;
    // 行ボックスと字形の差で数 px ずれるため、高さは 4px までは許容する
    if (el.scrollWidth > el.clientWidth + 1 || el.scrollHeight > el.clientHeight + 4) {
      if (!seenOv.has(el) && el !== body) { seenOv.add(el); errs.push(`文字が枠からあふれている: ${label(el)}`); }
    }
  });
  if (fixed && body.scrollHeight > canvasH + 1) errs.push(`中身がキャンバスの高さ(${canvasH}px)を超えている(${body.scrollHeight}px)`);

  // 文字同士の重なり（祖先・子孫の関係にある要素は除く）
  const seenOvl = new Set();
  for (let i = 0; i < texts.length; i++) {
    for (let j = i + 1; j < texts.length; j++) {
      const a = texts[i], b = texts[j];
      if (a.el === b.el || a.el.contains(b.el) || b.el.contains(a.el)) continue;
      const w = Math.min(a.rect.right, b.rect.right) - Math.max(a.rect.left, b.rect.left);
      const h = Math.min(a.rect.bottom, b.rect.bottom) - Math.max(a.rect.top, b.rect.top);
      if (w > 2 && h > 2) {
        const key = label(a.el) + '|' + label(b.el);
        if (!seenOvl.has(key)) { seenOvl.add(key); errs.push(`文字が重なっている: ${label(a.el)} と ${label(b.el)}`); }
      }
    }
  }
  return { errs, height: Math.ceil(fixed ? canvasH : body.scrollHeight) };
}

(async () => {
  const icons = {};
  for (const f of fs.readdirSync(ICONS_DIR)) {
    if (f.endsWith('.svg')) icons[path.basename(f, '.svg')] = fs.readFileSync(path.join(ICONS_DIR, f), 'utf8');
  }

  const errors = [];
  const warns = [];
  try {
    ab(['set', 'viewport', '1600', '940', '2']);
    ab(['open', 'file://' + path.join(WORK_DIR, 'infographic.html')]);

    const dims = inPage(readDims);
    ab(['set', 'viewport', String(dims.w), String(dims.h || 940), '2']);

    const iconErrors = inPage(expandIcons, icons);
    for (const n of iconErrors) errors.push(`存在しないアイコン名: ${n}（assets/icons/INDEX.md を参照）`);

    // 画像・フォントの読み込み完了を待つ
    evalJs('document.fonts.ready.then(() => true)');
    ab(['wait', '--load', 'networkidle']);

    const result = inPage(inspectLayout, { MIN_FONT_PX });
    errors.push(...result.errs);

    // 高さ可変のとき viewport を超えた分が切れるため、内容の高さに合わせてから撮る
    ab(['set', 'viewport', String(dims.w), String(result.height), '2']);
    const out = path.join(WORK_DIR, OUT_NAME);
    ab(['screenshot', out]);
    fs.writeFileSync(path.join(WORK_DIR, 'qa.json'), JSON.stringify({ canvas: { width: dims.w, height: result.height }, errors, warns }, null, 2));

    if (errors.length) {
      console.log(`検査: エラー ${errors.length} 件`);
      errors.forEach((e) => console.log('  - ' + e));
      process.exitCode = 1;
    } else {
      console.log(`検査: エラー 0 件（${dims.w}x${result.height}）`);
    }
  } finally {
    try { ab(['close']); } catch (_) { /* 既に閉じている */ }
    fs.rmSync(PROFILE, { recursive: true, force: true });
  }
})().catch((e) => { console.error(e); process.exit(2); });
