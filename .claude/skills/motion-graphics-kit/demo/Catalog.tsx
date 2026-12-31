import React from "react";
import { AbsoluteFill, Sequence, useVideoConfig } from "remotion";
import { hash } from "./motion/easing";
import { LockBrackets } from "./motion/LockBrackets";
import { RollingNumber } from "./motion/RollingNumber";
import { Typewriter } from "./motion/Typewriter";
import { LineDraw } from "./motion/LineDraw";
import { Callout } from "./motion/Callout";
import { PopCaption } from "./motion/PopCaption";
import { CameraRig } from "./motion/CameraRig";
import { BarGrow } from "./motion/BarGrow";
import { CandleForm, Ohlc } from "./motion/CandleForm";
import { SplitCompare } from "./motion/SplitCompare";
import { Spotlight } from "./motion/Spotlight";
import { CardDeal } from "./motion/CardDeal";
import { MarkerUnderline } from "./motion/MarkerUnderline";
import { FlashZoom } from "./motion/FlashZoom";

const SCENE = 90;

const candles = (n: number, seed: number, drift: number): Ohlc[] => {
  let price = 100;
  return Array.from({ length: n }, (_, i) => {
    const o = price;
    const c = o + (hash(i, seed) - 0.5) * 14 + drift;
    price = c;
    return { o, c, h: Math.max(o, c) + hash(i, seed + 1) * 6, l: Math.min(o, c) - hash(i, seed + 2) * 6 };
  });
};

/** 番号順がそのまま絵コンテで指定する番号。追加は末尾へ（番号を変えない） */
const useItems = (): { name: string; node: React.ReactNode }[] => {
  const { width: W, height: H } = useVideoConfig();
  const cx = W / 2;
  const cy = H / 2;
  const chartW = Math.min(1400, W - 120);
  const chart = { x: cx - chartW / 2, y: cy - 300, width: chartW, height: 600 };
  const tall = H > W;
  return [
    { name: "LockBrackets", node: <LockBrackets x={cx - 180} y={cy - 130} w={360} h={260} start={6} label="TARGET" /> },
    { name: "RollingNumber", node: <RollingNumber x={cx - 180} y={cy - 80} value={72.4} decimals={1} fontSize={160} start={6} /> },
    { name: "Typewriter", node: <Typewriter x={cx - 340} y={cy - 30} text="RSI(14) が 70 を超えた" fontSize={56} start={6} /> },
    { name: "LineDraw", node: <LineDraw d={`M${cx - 400},${cy + 200} L${cx + 400},${cy - 200}`} start={6} dur={40} color="#FFFFFF" width={6} glow /> },
    { name: "Callout", node: <Callout from={{ x: cx - 300, y: cy + 180 }} to={{ x: cx + 100, y: cy - 80 }} label="高値を更新" start={6} /> },
    { name: "PopCaption", node: <PopCaption x={cx} y={cy} text="買われすぎ？" fontSize={110} start={6} /> },
    {
      name: "CameraRig",
      node: (
        <CameraRig keys={[{ f: 20, x: cx, y: cy, scale: 1 }, { f: 60, x: cx + 200, y: cy - 100, scale: 2 }]}>
          <CandleForm candles={candles(20, 3, 1)} {...chart} dur={0.01} />
        </CameraRig>
      ),
    },
    {
      name: "BarGrow",
      node: <BarGrow x={cx - 300} y={cy - 200} width={600} height={400} start={6} bars={[{ label: "先週", value: 48 }, { label: "今週", value: 61 }, { label: "いま", value: 72, color: "#FFD84D" }]} />,
    },
    { name: "CandleForm", node: <CandleForm candles={candles(10, 7, 1.5)} {...chart} start={4} dur={8} /> },
    {
      name: "SplitCompare",
      node: (
        <SplitCompare
          x={60}
          y={tall ? cy - 500 : cy - 300}
          width={W - 120}
          height={tall ? 1000 : 600}
          direction={tall ? "column" : "row"}
          start={4}
          left={{ title: "ダマシ", mark: "×", children: <CandleForm candles={candles(8, 11, -0.5)} x={40} y={40} width={(tall ? W : W / 2) - 320} height={320} start={20} dur={5} /> }}
          right={{ title: "本物の上抜け", mark: "○", children: <CandleForm candles={candles(8, 5, 3)} x={40} y={40} width={(tall ? W : W / 2) - 320} height={320} start={28} dur={5} /> }}
        />
      ),
    },
    {
      name: "Spotlight",
      node: (
        <>
          <CandleForm candles={candles(20, 9, 1)} {...chart} dur={0.01} />
          <Spotlight x={cx - 40} y={cy - 160} w={320} h={320} shape="circle" ring="#FFD84D" start={14} end={70} />
        </>
      ),
    },
    {
      name: "CardDeal",
      node: (
        <CardDeal
          x={cx - 450}
          y={cy - 300}
          from={{ x: cx - 140, y: H - 260 }}
          cardW={280}
          cardH={200}
          start={6}
          cards={Array.from({ length: 9 }, (_, k) => (
            <div key={k} style={{ width: "100%", height: "100%", background: "#FFF8EA", color: "#2A2233", fontSize: 80, fontWeight: 800, display: "flex", alignItems: "center", justifyContent: "center" }}>{k + 1}</div>
          ))}
        />
      ),
    },
    { name: "MarkerUnderline", node: <MarkerUnderline x={cx} y={cy} text="送るだけ" color="#FFFFFF" marker="#D08A00" start={6} /> },
    {
      name: "FlashZoom",
      node: (
        <FlashZoom x={chart.x} y={chart.y} w={chart.width} h={chart.height} focus={{ x: chart.width * 0.75, y: chart.height * 0.4 }} at={[20, 40, 60]}>
          <CandleForm candles={candles(20, 9, 1)} x={0} y={0} width={chart.width} height={chart.height} dur={0.01} />
        </FlashZoom>
      ),
    },
  ];
};

export const CATALOG_FRAMES = 14 * SCENE;

/** 全部品を番号つきで 1 つずつ見せる一覧。絵コンテで「9番を使う」のように指定する */
export const Catalog: React.FC = () => (
  <AbsoluteFill style={{ background: "#0E1218" }}>
    {useItems().map((item, i) => (
      <Sequence key={item.name} from={i * SCENE} durationInFrames={SCENE}>
        {item.node}
        <div style={{ position: "absolute", left: 48, top: 40, color: "#FFFFFF", fontSize: 44, fontWeight: 800, fontFamily: "sans-serif" }}>
          {i + 1}. {item.name}
        </div>
      </Sequence>
    ))}
  </AbsoluteFill>
);
