import React from "react";
import { AbsoluteFill, Img } from "remotion";
import { hash } from "./motion/easing";
import { LockBrackets } from "./motion/LockBrackets";
import { RollingNumber } from "./motion/RollingNumber";
import { Typewriter } from "./motion/Typewriter";
import { LineDraw } from "./motion/LineDraw";
import { Callout } from "./motion/Callout";
import { PopCaption } from "./motion/PopCaption";
import { CameraRig } from "./motion/CameraRig";
import { BarGrow } from "./motion/BarGrow";

export const SHOWCASE_FRAMES = 300;

type Candle = { x: number; o: number; c: number; h: number; l: number };

/** 背景画像が無いときの仮チャート（決定論的に生成。レンダリングは毎回同じ） */
const buildCandles = (): Candle[] => {
  const out: Candle[] = [];
  let price = 700;
  for (let i = 0; i < 60; i++) {
    const o = price;
    const c = o + (hash(i, 1) - 0.42) * 46 - 3 + (i > 40 ? 10 : 0);
    const h = Math.max(o, c) + hash(i, 2) * 22;
    const l = Math.min(o, c) - hash(i, 3) * 22;
    out.push({ x: 140 + i * 28, o: 1080 - o, c: 1080 - c, h: 1080 - h, l: 1080 - l });
    price = c;
  }
  return out;
};
const CANDLES = buildCandles();
const PEAK = CANDLES.reduce((a, b) => (b.h < a.h ? b : a)); // 画面上いちばん上の高値

const FakeChart: React.FC<{ bg?: string }> = ({ bg }) => (
  <AbsoluteFill style={{ background: "#0E1218" }}>
    {bg ? (
      <Img src={bg} style={{ width: "100%", height: "100%", objectFit: "cover" }} />
    ) : (
      <svg width={1920} height={1080}>
        {Array.from({ length: 9 }, (_, i) => (
          <line key={i} x1={0} x2={1920} y1={120 + i * 110} y2={120 + i * 110} stroke="#1E2631" strokeWidth={2} />
        ))}
        {CANDLES.map((k, i) => {
          const up = k.c < k.o;
          const col = up ? "#26A69A" : "#EF5350";
          return (
            <g key={i}>
              <line x1={k.x} x2={k.x} y1={k.h} y2={k.l} stroke={col} strokeWidth={3} />
              <rect x={k.x - 9} y={Math.min(k.o, k.c)} width={18} height={Math.max(4, Math.abs(k.c - k.o))} fill={col} />
            </g>
          );
        })}
      </svg>
    )}
  </AbsoluteFill>
);

type Props = { bg?: string; frameOverride?: number };

/** 全部品を並べた検証用コンポジション。frameOverride に DONE を渡すと完成状態の静止画になる */
export const Showcase: React.FC<Props> = ({ bg, frameOverride }) => {
  const fr = frameOverride;
  const first = CANDLES[2];
  const trend = `M${first.x},${first.c} L${PEAK.x},${PEAK.h + 40}`;

  return (
    <AbsoluteFill style={{ background: "#0E1218" }}>
      {/* コンテンツ座標（チャートと、チャートに貼り付く注釈）。カメラが動くとまとめて動く */}
      <CameraRig
        frame={fr}
        keys={[
          { f: 0, x: 960, y: 540, scale: 1 },
          { f: 200, x: 960, y: 540, scale: 1 },
          { f: 250, x: PEAK.x, y: PEAK.h + 60, scale: 1.7 },
        ]}
      >
        <FakeChart bg={bg} />
        <LineDraw frame={fr} d={trend} start={10} dur={30} color="#FFFFFF" width={3} glow />
        <Callout
          frame={fr}
          from={{ x: PEAK.x - 330, y: PEAK.h + 190 }}
          to={{ x: PEAK.x - 16, y: PEAK.h + 14 }}
          label="高値を更新"
          start={50}
        />
        <LockBrackets
          frame={fr}
          x={PEAK.x - 90}
          y={PEAK.h - 15}
          w={180}
          h={170}
          start={90}
          label="TARGET ACQUIRED"
        />
      </CameraRig>

      {/* 画面固定の要素 */}
      <Typewriter frame={fr} x={70} y={50} start={4} text="RSI(14) が 70 を超えた" fontSize={40} />
      <div style={{ position: "absolute", left: 70, top: 120, color: "#00E5FF", fontSize: 24, fontFamily: "monospace" }}>
        RSI
      </div>
      <RollingNumber frame={fr} x={70} y={150} start={110} value={72.4} decimals={1} fontSize={96} />
      <PopCaption frame={fr} x={1450} y={170} start={140} text="買われすぎ？" fontSize={110} />
      <BarGrow
        frame={fr}
        x={1380}
        y={640}
        width={440}
        height={300}
        start={170}
        bars={[
          { label: "先週", value: 48 },
          { label: "今週", value: 61 },
          { label: "いま", value: 72, color: "#FFD84D" },
        ]}
        max={80}
      />
    </AbsoluteFill>
  );
};
