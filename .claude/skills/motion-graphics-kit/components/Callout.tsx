import React from "react";
import { LineDraw } from "./LineDraw";
import { pop, useF } from "./easing";

type Props = {
  /** 矢印の根元（ラベルがつく側） */
  from: { x: number; y: number };
  /** 矢印の先端（指し示す対象） */
  to: { x: number; y: number };
  label: string;
  start?: number;
  /** 線を引くフレーム数 */
  lineDur?: number;
  color?: string;
  lineWidth?: number;
  headSize?: number;
  fontSize?: number;
  labelColor?: string;
  labelBg?: string;
  fontFamily?: string;
  frame?: number;
};

/** チャート上の注釈。ラベルが弾んで出て、矢印が対象に向かって伸びる */
export const Callout: React.FC<Props> = ({
  from,
  to,
  label,
  start = 0,
  lineDur = 14,
  color = "#FFD84D",
  lineWidth = 4,
  headSize = 22,
  fontSize = 34,
  labelColor = "#101418",
  labelBg,
  fontFamily = "'Zen Maru Gothic', 'Noto Sans JP', sans-serif",
  frame,
}) => {
  const f = useF(frame);
  const dx = to.x - from.x;
  const dy = to.y - from.y;
  const len = Math.hypot(dx, dy) || 1;
  const ux = dx / len;
  const uy = dy / len;
  const px = -uy;
  const py = ux;

  const lineStart = start + 4;
  const wing1 = { x: to.x - ux * headSize + px * headSize * 0.5, y: to.y - uy * headSize + py * headSize * 0.5 };
  const wing2 = { x: to.x - ux * headSize - px * headSize * 0.5, y: to.y - uy * headSize - py * headSize * 0.5 };
  const shaft = `M${from.x},${from.y} L${to.x},${to.y}`;
  const head = `M${wing1.x},${wing1.y} L${to.x},${to.y} L${wing2.x},${wing2.y}`;

  // ラベルは根元から見て矢印と反対側へ置く（根元がラベルの縁に接する）
  const horizontal = Math.abs(dx) >= Math.abs(dy);
  const tx = horizontal ? (dx > 0 ? "-100%" : "0%") : "-50%";
  const ty = horizontal ? "-50%" : dy > 0 ? "-100%" : "0%";
  const p = pop(f, start, 8);

  return (
    <div style={{ position: "absolute", left: 0, top: 0, width: "100%", height: "100%", pointerEvents: "none" }}>
      <LineDraw d={shaft} start={lineStart} dur={lineDur} color={color} width={lineWidth} frame={frame} />
      <LineDraw d={head} start={lineStart + lineDur - 2} dur={4} color={color} width={lineWidth} frame={frame} />
      {p > 0 ? (
        <div
          style={{
            position: "absolute",
            left: from.x,
            top: from.y,
            transform: `translate(${tx}, ${ty}) scale(${p})`,
            transformOrigin: horizontal ? (dx > 0 ? "100% 50%" : "0% 50%") : "50% 50%",
            padding: "6px 16px",
            borderRadius: 10,
            background: labelBg ?? color,
            color: labelColor,
            fontFamily,
            fontSize,
            fontWeight: 800,
            whiteSpace: "pre",
          }}
        >
          {label}
        </div>
      ) : null}
    </div>
  );
};
