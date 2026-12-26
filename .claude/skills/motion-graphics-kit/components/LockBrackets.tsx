import React from "react";
import { easeOut, isDone, progress, useF } from "./easing";

type Props = {
  /** 囲む領域の左上と大きさ（親要素基準の px） */
  x: number;
  y: number;
  w: number;
  h: number;
  start?: number;
  color?: string;
  /** 括弧の腕の長さ */
  arm?: number;
  lineWidth?: number;
  /** 開始時の拡大率。1.0 に向かって吸着する */
  fromScale?: number;
  /** 吸着にかけるフレーム数 */
  dur?: number;
  /** 吸着後に括弧の上へ出す小さなラベル（任意） */
  label?: string;
  fontFamily?: string;
  frame?: number;
};

/** HUD のロック枠。四隅の括弧が 1.4→1.0 に縮んで対象に吸着し、吸着の瞬間に一瞬光る */
export const LockBrackets: React.FC<Props> = ({
  x,
  y,
  w,
  h,
  start = 0,
  color = "#00E5FF",
  arm = 28,
  lineWidth = 4,
  fromScale = 1.4,
  dur = 8,
  label,
  fontFamily = "'JetBrains Mono', Menlo, Consolas, monospace",
  frame,
}) => {
  const f = useF(frame);
  const t = f - start;
  if (t < 0) return null;

  const p = progress(f, start, dur, easeOut);
  const s = fromScale + (1 - fromScale) * p;
  const alpha = Math.min(1, t / 3);
  const lockF = start + dur;
  const flash = isDone(f) ? 0 : Math.max(0, 1 - (f - lockF) / 6) * (f >= lockF ? 1 : 0);
  const lw = lineWidth + flash * 2;
  const stroke = flash > 0.5 ? "#FFFFFF" : color;

  const cx = x + w / 2;
  const cy = y + h / 2;
  const hw = (w / 2) * s;
  const hh = (h / 2) * s;
  const a = Math.min(arm, hw, hh);
  const L = cx - hw;
  const R = cx + hw;
  const T = cy - hh;
  const B = cy + hh;
  const d = [
    `M${L},${T + a} L${L},${T} L${L + a},${T}`,
    `M${R - a},${T} L${R},${T} L${R},${T + a}`,
    `M${R},${B - a} L${R},${B} L${R - a},${B}`,
    `M${L + a},${B} L${L},${B} L${L},${B - a}`,
  ].join(" ");

  return (
    <div style={{ position: "absolute", left: 0, top: 0, width: "100%", height: "100%", pointerEvents: "none" }}>
      <svg
        style={{
          position: "absolute",
          left: 0,
          top: 0,
          width: "100%",
          height: "100%",
          overflow: "visible",
          opacity: alpha,
          filter: `drop-shadow(0 0 ${6 + flash * 8}px ${color})`,
        }}
      >
        <path d={d} fill="none" stroke={stroke} strokeWidth={lw} strokeLinecap="square" strokeLinejoin="miter" />
      </svg>
      {label && f >= lockF ? (
        <div
          style={{
            position: "absolute",
            left: L,
            top: T - 30,
            fontFamily,
            fontSize: 20,
            letterSpacing: 2,
            color,
            textShadow: `0 0 8px ${color}`,
            whiteSpace: "pre",
          }}
        >
          {label}
        </div>
      ) : null}
    </div>
  );
};
