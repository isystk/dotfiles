import React from "react";
import { easeOut, pop, progress, useF } from "./easing";

export type Side = {
  title: string;
  color?: string;
  /** 判定マーク（"○" "×" など）。両側の入場後に弾んで出る */
  mark?: string;
  /** パネル内の内容。座標はパネル本体（タイトルの下）基準 */
  children?: React.ReactNode;
};

type Props = {
  left: Side;
  right: Side;
  /** 全体の左上と大きさ（親要素基準の px） */
  x: number;
  y: number;
  width: number;
  height: number;
  start?: number;
  /** 右側の開始の遅れ */
  stagger?: number;
  gap?: number;
  /** "row" は左右、"column" は上下（縦型動画向け） */
  direction?: "row" | "column";
  fontSize?: number;
  fontFamily?: string;
  frame?: number;
};

/** 2 つのパネルを外側から滑り込ませて比較する。ダマシと本物、良い例と悪い例など */
export const SplitCompare: React.FC<Props> = ({
  left,
  right,
  x,
  y,
  width,
  height,
  start = 0,
  stagger = 8,
  gap = 32,
  direction = "row",
  fontSize = 44,
  fontFamily = "'Zen Maru Gothic', 'Noto Sans JP', sans-serif",
  frame,
}) => {
  const f = useF(frame);
  if (f < start) return null;
  const row = direction === "row";
  const w = row ? (width - gap) / 2 : width;
  const h = row ? height : (height - gap) / 2;
  const markStart = start + stagger + 18;

  const panel = (side: Side, i: number) => {
    const s = start + i * stagger;
    if (f < s) return null;
    const p = progress(f, s, 14, easeOut);
    const color = side.color ?? (i === 0 ? "#EF5350" : "#26A69A");
    const shift = (1 - p) * 120 * (i === 0 ? -1 : 1);
    const m = pop(f, markStart + i * 4);
    return (
      <div
        style={{
          position: "absolute",
          left: row ? i * (w + gap) : 0,
          top: row ? 0 : i * (h + gap),
          width: w,
          height: h,
          boxSizing: "border-box",
          display: "flex",
          flexDirection: "column",
          border: `4px solid ${color}`,
          borderRadius: 16,
          background: "rgba(20,26,36,0.92)",
          overflow: "hidden",
          opacity: p,
          transform: row ? `translateX(${shift}px)` : `translateY(${shift}px)`,
        }}
      >
        <div
          style={{ background: color, color: "#FFFFFF", fontFamily, fontSize, fontWeight: 800, textAlign: "center", padding: 8 }}
        >
          {side.title}
        </div>
        <div style={{ position: "relative", flex: 1 }}>
          {side.children}
          {side.mark && m > 0 ? (
            <div
              style={{
                position: "absolute",
                right: 24,
                bottom: 12,
                color,
                fontFamily,
                fontSize: fontSize * 2.6,
                fontWeight: 900,
                transform: `scale(${m})`,
              }}
            >
              {side.mark}
            </div>
          ) : null}
        </div>
      </div>
    );
  };

  return (
    <div style={{ position: "absolute", left: x, top: y, width, height }}>
      {panel(left, 0)}
      {panel(right, 1)}
    </div>
  );
};
