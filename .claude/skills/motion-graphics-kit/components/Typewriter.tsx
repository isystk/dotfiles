import React from "react";
import { isDone, useF } from "./easing";

type Props = {
  text: string;
  x?: number;
  y?: number;
  start?: number;
  /** 1 フレームあたりの表示文字数 */
  charsPerFrame?: number;
  fontSize?: number;
  color?: string;
  fontFamily?: string;
  /** カーソルを出す（タイプ中は常時、完了後は点滅） */
  cursor?: boolean;
  frame?: number;
};

/** HUD のタイプライター。文字を順に出し、カーソルを点滅させる */
export const Typewriter: React.FC<Props> = ({
  text,
  x,
  y,
  start = 0,
  charsPerFrame = 0.7,
  fontSize = 32,
  color = "#00E5FF",
  fontFamily = "'JetBrains Mono', Menlo, Consolas, monospace",
  cursor = true,
  frame,
}) => {
  const f = useF(frame);
  if (f < start) return null;

  const chars = Array.from(text);
  const n = Math.min(chars.length, Math.floor((f - start) * charsPerFrame) + 1);
  const typing = n < chars.length;
  const blinkOn = Math.floor((f - start) / 8) % 2 === 0;
  const showCursor = cursor && !isDone(f) && (typing || blinkOn);

  const positioned = x !== undefined && y !== undefined;
  return (
    <div
      style={{
        position: positioned ? "absolute" : "relative",
        left: positioned ? x : undefined,
        top: positioned ? y : undefined,
        fontFamily,
        fontSize,
        color,
        textShadow: `0 0 8px ${color}`,
        whiteSpace: "pre",
        lineHeight: 1.3,
      }}
    >
      {chars.slice(0, n).join("")}
      <span style={{ opacity: showCursor ? 1 : 0 }}>▌</span>
    </div>
  );
};
