import React from "react";
import { useVideoConfig } from "remotion";
import { easeIO, lerp, clamp01, useF } from "./easing";

export type CameraKey = {
  /** この時刻（フレーム） */
  f: number;
  /** 画面中央に来るコンテンツ上の座標 */
  x: number;
  y: number;
  scale: number;
};

type Props = {
  keys: CameraKey[];
  /** コンテンツ全体の大きさ（既定は動画サイズ） */
  contentWidth?: number;
  contentHeight?: number;
  /** キー間のイージング（長いカーブが基本） */
  ease?: (x: number) => number;
  frame?: number;
  children: React.ReactNode;
};

const pick = (keys: CameraKey[], f: number, ease: (x: number) => number) => {
  if (keys.length === 0) return { x: 0, y: 0, scale: 1 };
  if (f <= keys[0].f) return keys[0];
  const last = keys[keys.length - 1];
  if (f >= last.f) return last;
  let i = 0;
  while (f > keys[i + 1].f) i++;
  const a = keys[i];
  const b = keys[i + 1];
  const t = ease(clamp01((f - a.f) / (b.f - a.f)));
  return { x: lerp(a.x, b.x, t), y: lerp(a.y, b.y, t), scale: lerp(a.scale, b.scale, t) };
};

/** 大きなコンテンツ（チャートのキャプチャ等）の上をパン・ズームするカメラ。子要素はコンテンツ座標で配置する */
export const CameraRig: React.FC<Props> = ({
  keys,
  contentWidth,
  contentHeight,
  ease = easeIO,
  frame,
  children,
}) => {
  const f = useF(frame);
  const { width, height } = useVideoConfig();
  const cw = contentWidth ?? width;
  const ch = contentHeight ?? height;
  const c = pick(keys, f, ease);

  return (
    <div style={{ position: "absolute", left: 0, top: 0, width, height, overflow: "hidden" }}>
      <div
        style={{
          position: "absolute",
          left: 0,
          top: 0,
          width: cw,
          height: ch,
          transformOrigin: "0 0",
          transform: `translate(${width / 2}px, ${height / 2}px) scale(${c.scale}) translate(${-c.x}px, ${-c.y}px)`,
        }}
      >
        {children}
      </div>
    </div>
  );
};
