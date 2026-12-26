import React from "react";
import { easeOut, progress, useF } from "./easing";

export type Bar = { label: string; value: number; color?: string };

type Props = {
  bars: Bar[];
  /** パネルの左上と大きさ（親要素基準の px） */
  x: number;
  y: number;
  width: number;
  height: number;
  /** 縦軸の最大値。省略時は bars の最大値 */
  max?: number;
  start?: number;
  /** 棒ごとの開始の遅れ */
  stagger?: number;
  /** 1 本が伸びるフレーム数 */
  dur?: number;
  decimals?: number;
  color?: string;
  textColor?: string;
  fontSize?: number;
  fontFamily?: string;
  frame?: number;
};

/** 棒グラフの伸長＋値のカウントアップ。伸びた先で数字が実値に追いつく */
export const BarGrow: React.FC<Props> = ({
  bars,
  x,
  y,
  width,
  height,
  max,
  start = 0,
  stagger = 4,
  dur = 18,
  decimals = 0,
  color = "#4FA3FF",
  textColor = "#FFFFFF",
  fontSize = 26,
  fontFamily = "'Zen Maru Gothic', 'Noto Sans JP', sans-serif",
  frame,
}) => {
  const f = useF(frame);
  if (f < start) return null;
  const top =Math.max(...bars.map((b) => b.value));
  const vmax = max ?? top;
  const labelH = fontSize * 1.8;
  const valueH = fontSize * 1.6;
  const plotH = height - labelH - valueH;
  const slot = width / bars.length;
  const barW = slot * 0.55;
  const baseY = valueH + plotH;

  return (
    <svg
      style={{ position: "absolute", left: x, top: y, width, height, overflow: "visible" }}
      width={width}
      height={height}
    >
      <line x1={0} y1={baseY} x2={width} y2={baseY} stroke={textColor} strokeOpacity={0.5} strokeWidth={2} />
      {bars.map((b, i) => {
        const p = progress(f, start + i * stagger, dur, easeOut);
        const cx = slot * i + slot / 2;
        const h = (b.value / vmax) * plotH * p;
        const v = b.value * p;
        return (
          <g key={i}>
            <rect x={cx - barW / 2} y={baseY - h} width={barW} height={h} rx={6} fill={b.color ?? color} />
            {p > 0 ? (
              <text
                x={cx}
                y={baseY - h - 8}
                textAnchor="middle"
                fill={textColor}
                fontFamily={fontFamily}
                fontSize={fontSize}
                fontWeight={800}
              >
                {v.toFixed(decimals)}
              </text>
            ) : null}
            <text
              x={cx}
              y={baseY + fontSize * 1.3}
              textAnchor="middle"
              fill={textColor}
              fillOpacity={0.85}
              fontFamily={fontFamily}
              fontSize={fontSize * 0.85}
            >
              {b.label}
            </text>
          </g>
        );
      })}
    </svg>
  );
};
