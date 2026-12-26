import { useCurrentFrame } from "remotion";

/** frame に渡すと「完成状態」で描く値（静止画・絵コンテ用） */
export const DONE = 9999;

/** 現在フレーム。override を渡すとそれを優先する（静止画・絵コンテ用に DONE を渡す） */
export const useF = (override?: number): number => {
  const f = useCurrentFrame();
  return override ?? f;
};

/** 完成状態（DONE 相当）かどうか。駐留中の揺れ・カーソル点滅を止める判定に使う */
export const isDone = (f: number): boolean => f > 5000;

export const clamp01 = (x: number): number => Math.min(1, Math.max(0, x));
export const lerp = (a: number, b: number, t: number): number => a + (b - a) * t;

/** CSS の cubic-bezier と同じ。x(0..1) → 進行度(0..1) */
export const cubicBezier = (p1x: number, p1y: number, p2x: number, p2y: number) => {
  const bx = (t: number) => 3 * p1x * t * (1 - t) ** 2 + 3 * p2x * t * t * (1 - t) + t ** 3;
  const by = (t: number) => 3 * p1y * t * (1 - t) ** 2 + 3 * p2y * t * t * (1 - t) + t ** 3;
  return (x: number): number => {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    let lo = 0;
    let hi = 1;
    for (let i = 0; i < 28; i++) {
      const m = (lo + hi) / 2;
      if (bx(m) < x) lo = m;
      else hi = m;
    }
    return by((lo + hi) / 2);
  };
};

/** 線画のイージング（Line Art スタイルの基準） */
export const easeIO = cubicBezier(0.65, 0, 0.35, 1);
/** 速く出てゆっくり止まる（入場の基準） */
export const easeOut = cubicBezier(0.16, 1, 0.3, 1);

/** start フレームから dur フレームで 0→1。ease を差し替え可 */
export const progress = (f: number, start: number, dur: number, ease: (x: number) => number = easeOut): number =>
  ease(clamp01((f - start) / dur));

/** 弾んで入る。0 → peak → 1 を dur フレームで通る（花字の pop: 8f, 1.15） */
export const pop = (f: number, start: number, dur = 8, peak = 1.15): number => {
  const t = (f - start) / dur;
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  const k = 0.6;
  if (t < k) return peak * easeOut(t / k);
  return peak + (1 - peak) * easeIO((t - k) / (1 - k));
};

/** 決定論的な擬似乱数（0..1）。Math.random の代わり（レンダリングを再現可能にする） */
export const hash = (a: number, b = 0): number => {
  let h = (Math.imul(a | 0, 0x27d4eb2d) ^ Math.imul(b | 0, 0x165667b1)) >>> 0;
  h = Math.imul(h ^ (h >>> 15), 0x85ebca6b) >>> 0;
  h = Math.imul(h ^ (h >>> 13), 0xc2b2ae35) >>> 0;
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
};
