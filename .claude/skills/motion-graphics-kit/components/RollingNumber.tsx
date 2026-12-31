import React from "react";
import { hash, useF } from "./easing";

type Props = {
  value: number;
  /** 左上位置（親要素基準の px）。省略時は通常フローに配置 */
  x?: number;
  y?: number;
  start?: number;
  decimals?: number;
  prefix?: string;
  suffix?: string;
  /** 最初の桁が確定するまでランダムに跳ねるフレーム数（3〜5 が自然） */
  rollFrames?: number;
  /** 桁ごとの確定の遅れ（左から順に確定） */
  stagger?: number;
  fontSize?: number;
  color?: string;
  fontFamily?: string;
  glow?: boolean;
  frame?: number;
};

/** HUD の数字スクランブル。各桁が数フレームだけランダムに跳ね、左から順に実値で確定する */
export const RollingNumber: React.FC<Props> = ({
  value,
  x,
  y,
  start = 0,
  decimals = 0,
  prefix = "",
  suffix = "",
  rollFrames = 5,
  stagger = 2,
  fontSize = 72,
  color = "#00E5FF",
  fontFamily = "'JetBrains Mono', Menlo, Consolas, monospace",
  glow = true,
  frame,
}) => {
  const f = useF(frame);
  if (f < start) return null;

  const chars = Array.from(value.toFixed(decimals));
  let digitIdx = 0;
  const nodes = chars.map((ch, i) => {
    const isDigit = /[0-9]/.test(ch);
    let shown = ch;
    if (isDigit) {
      const settle = start + rollFrames + digitIdx * stagger;
      if (f < settle) shown = String(Math.floor(hash(f, i + 1) * 10));
      digitIdx++;
    }
    return (
      <span
        key={i}
        style={{
          display: "inline-block",
          width: isDigit ? "0.62em" : undefined,
          textAlign: "center",
        }}
      >
        {shown}
      </span>
    );
  });

  const positioned = x !== undefined && y !== undefined;
  return (
    <div
      style={{
        position: positioned ? "absolute" : "relative",
        left: positioned ? x : undefined,
        top: positioned ? y : undefined,
        fontFamily,
        fontSize,
        fontWeight: 600,
        color,
        textShadow: glow ? `0 0 14px ${color}` : undefined,
        whiteSpace: "pre",
        lineHeight: 1.1,
      }}
    >
      {prefix}
      {nodes}
      {suffix}
    </div>
  );
};
