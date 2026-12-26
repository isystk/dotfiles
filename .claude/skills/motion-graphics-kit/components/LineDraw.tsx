import React from "react";
import { easeIO, progress, useF } from "./easing";

type Props = {
  /** SVG パス（親要素基準の px 座標） */
  d: string;
  start?: number;
  dur?: number;
  color?: string;
  /** 線幅。Line Art では全編一定（2〜4px）が基本 */
  width?: number;
  ease?: (x: number) => number;
  glow?: boolean;
  frame?: number;
};

/** SVG パスの描画アニメ（Trim Paths 0→100% 相当）。トレンドライン・矢印の芯・枠線に使う */
export const LineDraw: React.FC<Props> = ({
  d,
  start = 0,
  dur = 20,
  color = "#FFFFFF",
  width = 3,
  ease = easeIO,
  glow = false,
  frame,
}) => {
  const f = useF(frame);
  const p = progress(f, start, dur, ease);
  if (p <= 0) return null;

  return (
    <svg
      style={{
        position: "absolute",
        left: 0,
        top: 0,
        width: "100%",
        height: "100%",
        overflow: "visible",
        pointerEvents: "none",
        filter: glow ? `drop-shadow(0 0 6px ${color})` : undefined,
      }}
    >
      <path
        d={d}
        fill="none"
        stroke={color}
        strokeWidth={width}
        strokeLinecap="round"
        strokeLinejoin="round"
        pathLength={1}
        strokeDasharray="1 2"
        strokeDashoffset={1 - p}
      />
    </svg>
  );
};
