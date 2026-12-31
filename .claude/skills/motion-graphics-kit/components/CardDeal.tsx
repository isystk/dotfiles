import React from "react";
import { cubicBezier, useF } from "./easing";

type Props = {
  /** 配るカードの中身（画像など）。順番に左上から並ぶ */
  cards: React.ReactNode[];
  /** 並べる格子の左上（親要素基準の px） */
  x: number;
  y: number;
  /** 配る前の束の左上（親要素基準の px） */
  from: { x: number; y: number };
  cols?: number;
  cardW?: number;
  cardH?: number;
  gap?: number;
  start?: number;
  /** 最初の配る間隔（フレーム）。1 枚ごとに少しずつ詰める */
  interval?: number;
  border?: string;
  frame?: number;
};

const land = cubicBezier(0.3, 0, 0.25, 1.15); // 少し行き過ぎてから止まる
const FLY = 8;

/** 束からカードを 1 枚ずつ配って格子に並べる。「たくさん作れる」「一覧がある」を見せる */
export const CardDeal: React.FC<Props> = ({
  cards,
  x,
  y,
  from,
  cols = 3,
  cardW = 300,
  cardH = 340,
  gap = 30,
  start = 0,
  interval = 4,
  border = "#2A2233",
  frame,
}) => {
  const f = useF(frame);
  let cue = start;
  return (
    <div style={{ position: "absolute", left: 0, top: 0, zIndex: 0 }}>
      {cards.map((card, k) => {
        const t = land((f - cue) / FLY);
        const moving = f > cue;
        cue += Math.max(1, interval - 0.3 * k);
        const tx = x + (k % cols) * (cardW + gap);
        const ty = y + Math.floor(k / cols) * (cardH + gap);
        return (
          <div
            key={k}
            style={{
              position: "absolute",
              left: from.x + (tx - from.x) * t,
              top: from.y + (ty - from.y) * t - Math.sin(Math.min(1, t) * Math.PI) * 110,
              width: cardW,
              height: cardH,
              overflow: "hidden",
              boxSizing: "border-box",
              border: `8px solid ${border}`,
              borderRadius: 24,
              boxShadow: "0 14px 0 rgba(0,0,0,.18)",
              transform: `rotate(${(((k * 7) % 9) - 4) * (1 - t)}deg)`,
              zIndex: moving ? cards.length + k : cards.length - k,
            }}
          >
            {card}
          </div>
        );
      })}
    </div>
  );
};
