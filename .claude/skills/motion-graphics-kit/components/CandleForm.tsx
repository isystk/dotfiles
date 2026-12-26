import React from "react";
import { clamp01, useF } from "./easing";

export type Ohlc = { o: number; h: number; l: number; c: number };

type Props = {
  candles: Ohlc[];
  /** 描画領域の左上と大きさ（親要素基準の px） */
  x: number;
  y: number;
  width: number;
  height: number;
  start?: number;
  /** 1 本を作るフレーム数 */
  dur?: number;
  upColor?: string;
  downColor?: string;
  frame?: number;
};

/** 始値から終値までの現在値。陽線は 始→安→高→終、陰線は 始→高→安→終 の順に動く */
const trace = (k: Ohlc, p: number) => {
  const path = k.c >= k.o ? [k.o, k.l, k.h, k.c] : [k.o, k.h, k.l, k.c];
  const s = clamp01(p) * 3;
  const i = Math.min(2, Math.floor(s));
  const now = path[i] + (path[i + 1] - path[i]) * (s - i);
  const seen = [...path.slice(0, i + 1), now];
  return { now, hi: Math.max(...seen), lo: Math.min(...seen) };
};

/** ローソク足が 1 本ずつ、値が動きながら形成される。縦軸は全データで固定する */
export const CandleForm: React.FC<Props> = ({
  candles,
  x,
  y,
  width,
  height,
  start = 0,
  dur = 12,
  upColor = "#26A69A",
  downColor = "#EF5350",
  frame,
}) => {
  const f = useF(frame);
  if (f < start || candles.length === 0) return null;
  const max = Math.max(...candles.map((k) => k.h));
  const min = Math.min(...candles.map((k) => k.l));
  const py = (v: number) => ((max - v) / (max - min || 1)) * height;
  const slot = width / candles.length;
  const bodyW = slot * 0.65;

  return (
    <svg style={{ position: "absolute", left: x, top: y, overflow: "visible" }} width={width} height={height}>
      {candles.map((k, i) => {
        const p = (f - start - i * dur) / dur;
        if (p < 0) return null;
        const { now, hi, lo } = trace(k, p);
        const cx = slot * i + slot / 2;
        const color = now >= k.o ? upColor : downColor;
        return (
          <g key={i}>
            <line x1={cx} x2={cx} y1={py(hi)} y2={py(lo)} stroke={color} strokeWidth={3} />
            <rect
              x={cx - bodyW / 2}
              y={py(Math.max(k.o, now))}
              width={bodyW}
              height={Math.max(3, Math.abs(py(k.o) - py(now)))}
              fill={color}
            />
          </g>
        );
      })}
    </svg>
  );
};
