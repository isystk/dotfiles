import React from "react";
import { clamp01, useF } from "./easing";

type Props = {
  /** 寄る対象（画像など）。w × h の領域いっぱいに置く */
  children: React.ReactNode;
  /** 表示領域の左上と大きさ（親要素基準の px） */
  x: number;
  y: number;
  w: number;
  h: number;
  /** 注目させる点（表示領域の左上からの px） */
  focus: { x: number; y: number };
  /** 白フラッシュで切り替えるフレーム。BGM の拍に合わせる */
  at: number[];
  /** 各フラッシュ後の拡大率（at と同じ数） */
  zooms?: number[];
  frame?: number;
};

/** 白フラッシュのたびに段階的に寄り、最後は注目点が中央に来る。決めの場面に使う */
export const FlashZoom: React.FC<Props> = ({ children, x, y, w, h, focus, at, zooms = [1.35, 1.9, 2.7], frame }) => {
  const f = useF(frame);
  const step = at.filter((a) => f >= a).length;
  const since = step ? f - at[step - 1] : Infinity;
  const zoom = step ? zooms[Math.min(step, zooms.length) - 1] : 1;
  const settle = 1 + 0.03 * (1 - clamp01(since / 6));
  const white = 0.95 * (1 - clamp01(since / 4));
  const toCenter = at.length ? step / at.length : 0;

  return (
    <div style={{ position: "absolute", left: x, top: y, width: w, height: h, overflow: "hidden" }}>
      <div
        style={{
          position: "absolute",
          inset: 0,
          transformOrigin: `${focus.x}px ${focus.y}px`,
          transform: `translate(${(w / 2 - focus.x) * toCenter}px, ${(h / 2 - focus.y) * toCenter}px) scale(${zoom * settle})`,
        }}
      >
        {children}
      </div>
      <div style={{ position: "absolute", inset: 0, background: "#FFFFFF", opacity: white }} />
    </div>
  );
};
