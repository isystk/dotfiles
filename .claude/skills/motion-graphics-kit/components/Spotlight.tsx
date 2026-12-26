import React, { useId } from "react";
import { useVideoConfig } from "remotion";
import { easeOut, isDone, lerp, progress, useF } from "./easing";

type Props = {
  /** 明るく残す領域の左上と大きさ（親要素基準の px） */
  x: number;
  y: number;
  w: number;
  h: number;
  start?: number;
  /** 指定すると、このフレームから暗幕が消える */
  end?: number;
  dur?: number;
  shape?: "rect" | "circle";
  /** 周囲の暗さ（0..1） */
  dim?: number;
  /** 明るい領域の縁の色。省略時は縁なし */
  ring?: string;
  frame?: number;
};

/** 周囲を暗くして 1 点を強調する。明るい領域が画面全体から対象へ絞り込まれる */
export const Spotlight: React.FC<Props> = ({
  x,
  y,
  w,
  h,
  start = 0,
  end,
  dur = 14,
  shape = "rect",
  dim = 0.72,
  ring,
  frame,
}) => {
  const f = useF(frame);
  const { width, height } = useVideoConfig();
  const id = `spot-${useId().replace(/:/g, "")}`;
  if (f < start) return null;

  const p = progress(f, start, dur, easeOut);
  const out = end === undefined || isDone(f) ? 0 : progress(f, end, dur, easeOut);
  if (out >= 1) return null;

  const rx = lerp(0, x, p);
  const ry = lerp(0, y, p);
  const rw = lerp(width, w, p);
  const rh = lerp(height, h, p);
  const hole = (props: React.SVGProps<SVGElement>) =>
    shape === "circle" ? (
      <ellipse cx={rx + rw / 2} cy={ry + rh / 2} rx={rw / 2} ry={rh / 2} {...(props as React.SVGProps<SVGEllipseElement>)} />
    ) : (
      <rect x={rx} y={ry} width={rw} height={rh} rx={16} {...(props as React.SVGProps<SVGRectElement>)} />
    );

  return (
    <svg
      style={{ position: "absolute", left: 0, top: 0, overflow: "visible", pointerEvents: "none", opacity: 1 - out }}
      width={width}
      height={height}
    >
      <mask id={id} maskUnits="userSpaceOnUse" x={0} y={0} width={width} height={height}>
        <rect width={width} height={height} fill="white" />
        {hole({ fill: "black" })}
      </mask>
      <rect width={width} height={height} fill="black" fillOpacity={dim * p} mask={`url(#${id})`} />
      {ring ? hole({ fill: "none", stroke: ring, strokeWidth: 5, opacity: p }) : null}
    </svg>
  );
};
