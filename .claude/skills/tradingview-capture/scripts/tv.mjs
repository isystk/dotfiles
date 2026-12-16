#!/usr/bin/env node
// TradingView を agent-browser の Chrome（CDP）で操作・撮影する CLI。依存なし（Node 22+ の標準 WebSocket）。
// 使い方: node tv.mjs [--port <CDPポート>] <command> [args]
// --port 省略時は `agent-browser get cdp-url` から起動中ブラウザの CDP ポートを取得する（ポートは起動ごとに変わる）
import fs from 'node:fs';
import { spawnSync } from 'node:child_process';

const argv = process.argv.slice(2);
let port;
const pi = argv.indexOf('--port');
if (pi >= 0) { port = Number(argv[pi + 1]); argv.splice(pi, 2); }
if (!port) {
  const r = spawnSync('agent-browser', ['get', 'cdp-url'], { encoding: 'utf8' });
  const m = (r.stdout || '').match(/:(\d+)\//);
  if (!m) {
    console.error('CDP ポートを取得できません。先に `agent-browser --headed open https://www.tradingview.com/chart/` でブラウザを開くか、--port を指定してください');
    process.exit(1);
  }
  port = Number(m[1]);
}
const [cmd, ...a] = argv;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function pickTarget() {
  const list = await (await fetch(`http://127.0.0.1:${port}/json`)).json();
  const pages = list.filter((t) => t.type === 'page' && /tradingview\.com\/chart/.test(t.url));
  if (!pages.length) throw new Error('TradingView のチャートタブが見つかりません（port=' + port + '）');
  return pages[0];
}

async function connect() {
  const t = await pickTarget();
  const ws = new WebSocket(t.webSocketDebuggerUrl);
  await new Promise((res, rej) => { ws.onopen = res; ws.onerror = () => rej(new Error('CDP 接続失敗')); });
  let n = 0; const pending = new Map(); const listeners = [];
  ws.onmessage = (e) => {
    const m = JSON.parse(e.data);
    if (m.id && pending.has(m.id)) { const { res, rej } = pending.get(m.id); pending.delete(m.id); m.error ? rej(new Error(JSON.stringify(m.error))) : res(m.result); }
    else listeners.forEach((f) => f(m));
  };
  const send = (method, params = {}, timeout = 20000) => new Promise((res, rej) => {
    const id = ++n; pending.set(id, { res, rej });
    ws.send(JSON.stringify({ id, method, params }));
    setTimeout(() => { if (pending.has(id)) { pending.delete(id); rej(new Error('timeout: ' + method)); } }, timeout);
  });
  return { t, ws, send, on: (f) => listeners.push(f) };
}

// 描画停止対策: 前面化・フォーカスエミュレーション・ライフサイクルを active に
async function wake(send) {
  await fetch(`http://127.0.0.1:${port}/json/activate/${(await pickTarget()).id}`).catch(() => {});
  await send('Page.bringToFront').catch(() => {});
  await send('Emulation.setFocusEmulationEnabled', { enabled: true }).catch(() => {});
  await send('Page.setWebLifecycleState', { state: 'active' }).catch(() => {});
}

const evalJs = async (send, expression) => (await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true })).result.value;
const mouse = (send, type, x, y, extra = {}) => send('Input.dispatchMouseEvent', { type, x, y, ...extra });
const KEYS = { Enter: [13, 'Enter', '\r'], Escape: [27, 'Escape'], ArrowLeft: [37, 'ArrowLeft'], ArrowRight: [39, 'ArrowRight'] };
async function key(send, combo) {
  const parts = combo.split('+'); const k = parts.pop();
  const mod = (parts.includes('alt') ? 1 : 0) | (parts.includes('ctrl') ? 2 : 0) | (parts.includes('shift') ? 8 : 0);
  const sp = KEYS[k];
  const code = sp ? sp[1] : 'Key' + k.toUpperCase();
  const vk = sp ? sp[0] : k.toUpperCase().charCodeAt(0);
  await send('Input.dispatchKeyEvent', { type: 'keyDown', modifiers: mod, key: k, code, windowsVirtualKeyCode: vk, ...(sp?.[2] ? { text: sp[2] } : {}) });
  await send('Input.dispatchKeyEvent', { type: 'keyUp', modifiers: mod, key: k, code, windowsVirtualKeyCode: vk });
}
const clickTextJs = (text) => `(()=>{const els=[...document.querySelectorAll('button,[role=button],label,span,div')].filter(e=>e.children.length<=2&&e.textContent.trim()===${JSON.stringify(text)});const e=els[els.length-1];if(!e)return false;e.click();return true})()`;

async function main() {
  if (cmd === 'targets') {
    const list = await (await fetch(`http://127.0.0.1:${port}/json`)).json();
    list.filter((t) => t.type === 'page').forEach((t) => console.log(t.id, t.title.slice(0, 40), t.url.slice(0, 80)));
    return;
  }
  const { ws, send, on } = await connect();
  try {
    await wake(send);
    if (cmd === 'wake') console.log('ok');
    else if (cmd === 'shot') { // shot <out.png> [--scale N] [--pane] [--clip x,y,w,h]
      const out = a[0]; const scale = Number(a[a.indexOf('--scale') + 1]) || 1;
      let clip;
      if (a.includes('--clip')) { const [x, y, width, height] = a[a.indexOf('--clip') + 1].split(',').map(Number); clip = { x, y, width, height, scale }; }
      else if (a.includes('--pane')) { const r = await evalJs(send, `(()=>{const e=document.querySelector('.layout__area--center')||document.body;const b=e.getBoundingClientRect();return [b.x,b.y,b.width,b.height]})()`); clip = { x: r[0], y: r[1], width: r[2], height: r[3], scale }; }
      const r = await send('Page.captureScreenshot', { format: 'png', ...(clip ? { clip } : {}) });
      fs.writeFileSync(out, Buffer.from(r.data, 'base64')); console.log('saved', out);
    } else if (cmd === 'nav') { await send('Page.navigate', { url: a[0] }); await sleep(8000); console.log('ok'); }
    else if (cmd === 'click') { const [x, y, c = 1] = a.map(Number); await mouse(send, 'mouseMoved', x, y); for (let i = 1; i <= c; i++) { await mouse(send, 'mousePressed', x, y, { button: 'left', clickCount: i }); await mouse(send, 'mouseReleased', x, y, { button: 'left', clickCount: i }); await sleep(60); } }
    else if (cmd === 'move') { await mouse(send, 'mouseMoved', Number(a[0]), Number(a[1])); await sleep(300); }
    else if (cmd === 'click-text') { console.log(await evalJs(send, clickTextJs(a[0]))); }
    else if (cmd === 'drag') { const [x0, y0, x1, y1] = a.map(Number); await mouse(send, 'mouseMoved', x0, y0); await mouse(send, 'mousePressed', x0, y0, { button: 'left', clickCount: 1 }); for (let i = 1; i <= 12; i++) { await mouse(send, 'mouseMoved', x0 + (x1 - x0) * i / 12, y0 + (y1 - y0) * i / 12, { buttons: 1 }); await sleep(30); } await mouse(send, 'mouseReleased', x1, y1, { button: 'left', clickCount: 1 }); }
    else if (cmd === 'wheel') { const [x, y, dx, dy] = a.map(Number); for (let i = 0; i < 10; i++) { await mouse(send, 'mouseWheel', x, y, { deltaX: dx / 10, deltaY: dy / 10 }); await sleep(40); } }
    else if (cmd === 'key') { for (const k of a) { await key(send, k); await sleep(200); } }
    else if (cmd === 'text') { await send('Input.insertText', { text: a[0] }); }
    else if (cmd === 'goto-date') { // goto-date YYYY-MM-DD [HH:MM]
      await mouse(send, 'mouseMoved', 700, 300); await mouse(send, 'mousePressed', 700, 300, { button: 'left', clickCount: 1 }); await mouse(send, 'mouseReleased', 700, 300, { button: 'left', clickCount: 1 });
      await key(send, 'alt+g'); await sleep(800); await key(send, 'ctrl+a'); await send('Input.insertText', { text: a[0] }); await sleep(400);
      console.log('移動ボタン:', await evalJs(send, clickTextJs('移動'))); await sleep(2500);
    }
    else if (cmd === 'eval') { console.log(JSON.stringify(await evalJs(send, a[0]))); }
    else if (cmd === 'record') { // record <out.mp4> <seconds> [fps]
      const out = a[0]; const secs = Number(a[1] || 5); const fps = Number(a[2] || 15);
      const dir = fs.mkdtempSync('/tmp/tvrec-'); let i = 0;
      on((m) => { if (m.method === 'Page.screencastFrame') { fs.writeFileSync(`${dir}/${String(i++).padStart(5, '0')}.jpg`, Buffer.from(m.params.data, 'base64')); send('Page.screencastFrameAck', { sessionId: m.params.sessionId }).catch(() => {}); } });
      await send('Page.startScreencast', { format: 'jpeg', quality: 90, everyNthFrame: 1 });
      await sleep(secs * 1000); await send('Page.stopScreencast');
      const r = spawnSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(fps), '-i', `${dir}/%05d.jpg`, '-vf', 'pad=ceil(iw/2)*2:ceil(ih/2)*2', '-pix_fmt', 'yuv420p', out]);
      console.log(r.status === 0 ? `saved ${out} (${i} frames)` : 'ffmpeg 失敗: ' + r.stderr);
    }
    else console.log('commands: targets wake shot nav click move click-text drag wheel key text goto-date eval record');
  } finally { ws.close(); }
}
main().catch((e) => { console.error('ERROR', e.message); process.exit(1); });
