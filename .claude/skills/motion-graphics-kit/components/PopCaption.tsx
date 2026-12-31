import React from "react";
import { isDone, pop, useF } from "./easing";

type Props = {
  text: string;
  /** テキスト中心の位置（親要素基準の px） */
  x: number;
  y: number;
  start?: number;
  fontSize?: number;
  /** 文字の塗り色 */
  fill?: string;
  /** 白縁（内側の縁取り）の色と太さ */
  border?: string;
  borderWidth?: number;
  /** 外側の縁取り・影の色と太さ */
  outer?: string;
  outerWidth?: number;
  shadow?: number;
  /** 全体の傾き（度）。歪ませるとツッコミ・強調の雰囲気が出る */
  rotate?: number;
  /** 1 文字ごとの入場の遅れ（フレーム）。0 で一斉に出る */
  stagger?: number;
  /** pop にかけるフレーム数（8 前後が自然） */
  popFrames?: number;
  /** 出た後に微かに揺らして保持する */
  wiggle?: boolean;
  fontFamily?: string;
  frame?: number;
};

/** 花字テロップ。塗り＋白縁＋色縁/影の三層構造、1 文字ずつ 0→1.15→1.0 で弾んで入る */
export const PopCaption: React.FC<Props> = ({
  text,
  x,
  y,
  start = 0,
  fontSize = 96,
  fill = "#FFD84D",
  border = "#FFFFFF",
  borderWidth = 8,
  outer = "#1E2A5A",
  outerWidth = 8,
  shadow = 8,
  rotate = -4,
  stagger = 2,
  popFrames = 8,
  wiggle = true,
  fontFamily = "'Zen Maru Gothic', 'Noto Sans JP', sans-serif",
  frame,
}) => {
  const f = useF(frame);
  const chars = Array.from(text);
  const done = isDone(f);

  // -webkit-text-stroke は輪郭の中心から描くため、見える太さを出すには 2 倍にする
  const back: React.CSSProperties = {
    gridArea: "1 / 1",
    color: outer,
    WebkitTextStroke: `${(borderWidth + outerWidth) * 2}px ${outer}`,
    paintOrder: "stroke fill",
    filter: `drop-shadow(0 ${shadow}px 0 ${outer})`,
  };
  // back の filter は重なり順の層を作り、通常の兄弟より手前に描かれる。front を positioned にして逆転を防ぐ
  const front: React.CSSProperties = {
    gridArea: "1 / 1",
    position: "relative",
    color: fill,
    WebkitTextStroke: `${borderWidth * 2}px ${border}`,
    paintOrder: "stroke fill",
  };

  return (
    <div
      style={{
        position: "absolute",
        left: x,
        top: y,
        transform: `translate(-50%, -50%) rotate(${rotate}deg)`,
        fontFamily,
        fontSize,
        fontWeight: 900,
        lineHeight: 1.1,
        whiteSpace: "pre",
        pointerEvents: "none",
      }}
    >
      {chars.map((ch, i) => {
        const p = pop(f, start + i * stagger, popFrames);
        if (p <= 0) return <span key={i} style={{ display: "inline-grid", opacity: 0 }}>{ch}</span>;
        const wig = wiggle && !done ? Math.sin((f - start) / 5 + i * 0.9) : 0;
        return (
          <span
            key={i}
            style={{
              display: "inline-grid",
              transform: `translateY(${wig * 3}px) rotate(${wig * 1.6}deg) scale(${p})`,
            }}
          >
            <span style={back}>{ch}</span>
            <span style={front}>{ch}</span>
          </span>
        );
      })}
    </div>
  );
};
