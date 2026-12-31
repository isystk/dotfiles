import React, { useId } from "react";
import { easeOut, progress, useF } from "./easing";

type Props = {
  text: string;
  /** テキスト中心の位置（親要素基準の px） */
  x: number;
  y: number;
  start?: number;
  fontSize?: number;
  color?: string;
  /** マーカーの色 */
  marker?: string;
  /** 文字が出てから線を引き始めるまでのフレーム数 */
  delay?: number;
  /** 線を引くフレーム数（14 を超えると遅く見える） */
  dur?: number;
  fontFamily?: string;
  frame?: number;
};

/** 文字が下から出て、そのあと蛍光マーカーの下線が左から引かれる。要点の一言を強調する */
export const MarkerUnderline: React.FC<Props> = ({
  text,
  x,
  y,
  start = 0,
  fontSize = 150,
  color = "#2A2233",
  marker = "#FFD23C",
  delay = 12,
  dur = 10,
  fontFamily = "'Zen Maru Gothic', 'Noto Sans JP', sans-serif",
  frame,
}) => {
  const f = useF(frame);
  const id = `marker-${useId().replace(/:/g, "")}`;
  if (f < start) return null;

  const rise = progress(f, start, 8, easeOut);
  const draw = progress(f, start + delay, dur, easeOut);
  return (
    <div
      style={{
        position: "absolute",
        left: x,
        top: y,
        transform: `translate(-50%, -50%) translateY(${(1 - rise) * 50}px)`,
        opacity: rise,
        fontFamily,
        fontSize,
        fontWeight: 900,
        color,
        whiteSpace: "nowrap",
      }}
    >
      {/* zIndex: 0 で重なりの基準を作る。無いと線が背景の裏に隠れる */}
      <span style={{ position: "relative", display: "inline-block", zIndex: 0 }}>
        <svg
          viewBox="0 0 700 70"
          preserveAspectRatio="none"
          style={{ position: "absolute", left: "-3%", width: "106%", bottom: "0.05em", height: "0.45em", zIndex: -1 }}
        >
          <clipPath id={id}>
            <rect width={700 * draw} height={70} />
          </clipPath>
          <path clipPath={`url(#${id})`} d="M4 52 C180 30 420 30 694 8 L690 40 C470 52 220 54 10 68 Z" fill={marker} />
        </svg>
        {text}
      </span>
    </div>
  );
};
