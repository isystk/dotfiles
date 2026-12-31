/**
 * キャラ画像（背景が透明の PNG）を書き出す。
 * character-maker の dist/ に写して bundle するので、import はリポジトリからの相対で書く。
 */
import { readFileSync, mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import React from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { Resvg } from "@resvg/resvg-js";
import { DEFAULT_STATE, effective, FACINGS, isAnimal, ITEM_CHOICES, MARK_CHOICES, pickPerson, POSE_CHOICES, State, support, VIEWS } from "../src/editor/state";
import { OPTIONS, Recipe } from "../src/recipe";
import { Animal } from "../src/v2/Animal";
import { Character, faceView, FULL_VIEW } from "../src/v2/Character";
import { ANIMALS, DrawnPerson, MOODS, PERSONS } from "../src/v2/persons";

const USAGE = "使い方: render.sh <設定.json> <出力フォルダ> [--height 2048] ／ render.sh --list";
const SHAPES = ["hair", "build", "top", "bottom"] as const;
const HUMAN_KEYS = ["skin", "hair", "hairColor", "glasses", "build", "top", "topColor", "bottom", "bottomColor"];
const keysFor = (person: State["person"]) => (isAnimal(person) ? ["fur"] : HUMAN_KEYS);
const has = (o: object, k: unknown): boolean => typeof k === "string" && Object.prototype.hasOwnProperty.call(o, k);

/** その人物で選べる recipe の値 */
const choices = (person: State["person"], key: string): string[] => {
  const shapes = support({ ...DEFAULT_STATE, person });
  return (SHAPES as readonly string[]).includes(key) ? shapes[key as (typeof SHAPES)[number]] : Object.keys(OPTIONS[key as keyof Recipe].values);
};

const named = (values: Record<string, unknown>, keys = Object.keys(values)) =>
  keys.map((k) => {
    const v = values[k];
    return `${k}（${typeof v === "string" ? v : (v as { label: string }).label}）`;
  }).join(", ");

const list = () => {
  console.log(`person: ${named(PERSONS)}`);
  console.log(`facing: ${named(FACINGS)}`);
  console.log(`pose: ${named(POSE_CHOICES)}`);
  console.log(`expression: ${named(MOODS)}`);
  console.log(`view: ${named(VIEWS)}`);
  console.log("flip: true, false");
  console.log(`item: ${named(ITEM_CHOICES)}`);
  console.log(`mark: ${named(MARK_CHOICES)}`);
  console.log("text: フリップの文字（改行は \\n）");
  for (const person of Object.keys(PERSONS) as State["person"][]) {
    const { recipe } = pickPerson(DEFAULT_STATE, person);
    console.log(`\n[${person}] の recipe（指定しないとき: ${keysFor(person).map((key) => `${key}=${recipe[key as keyof Recipe]}`).join(", ")}）`);
    for (const key of keysFor(person)) console.log(`  ${key}: ${named(OPTIONS[key as keyof Recipe].values, choices(person, key))}`);
  }
};

type Job = { name: string; state: State };

/** 1件の指定を検査して、描く状態にする。黙って別の値にしない */
const toJob = (spec: Record<string, unknown>, at: string): Job => {
  const fail = (message: string): never => {
    throw new Error(`${at}: ${message}`);
  };
  const oneOf = <T,>(label: string, values: Record<string, unknown>, value: unknown, fallback: T): T => {
    if (value === undefined) return fallback;
    if (!has(values, value)) fail(`${label} の値 ${JSON.stringify(value)} は使えません。使える値: ${Object.keys(values).join(", ")}`);
    return value as T;
  };
  const known = ["name", "person", "facing", "pose", "expression", "view", "flip", "item", "mark", "text", "recipe"];
  const unknown = Object.keys(spec).filter((k) => !known.includes(k));
  if (unknown.length) fail(`知らない項目 ${unknown.join(", ")} があります。使える項目: ${known.join(", ")}`);

  const person = oneOf("person", PERSONS, spec.person, undefined) ?? fail(`person がありません。使える値: ${Object.keys(PERSONS).join(", ")}`);
  const base = pickPerson(DEFAULT_STATE, person as State["person"]);
  const given = (spec.recipe ?? {}) as Record<string, unknown>;
  const badKeys = Object.keys(given).filter((k) => !has(OPTIONS, k));
  if (badKeys.length) fail(`recipe に知らない項目 ${badKeys.join(", ")} があります。使える項目: ${keysFor(base.person).join(", ")}`);
  // 画面の「設定を保存」は全項目を書くので、そのときは使わない項目を画面と同じように扱う
  const saved = Object.keys(OPTIONS).every((k) => has(given, k));
  for (const [key, value] of Object.entries(given)) {
    const values = OPTIONS[key as keyof Recipe].values;
    if (!has(values, value)) fail(`${key} の値 ${JSON.stringify(value)} は使えません。使える値: ${Object.keys(values).join(", ")}`);
    if (saved) continue;
    if (!keysFor(base.person).includes(key)) fail(`${base.person} に ${key} はありません。使える項目: ${keysFor(base.person).join(", ")}`);
    const allowed = choices(base.person, key);
    if (!allowed.includes(value as string)) fail(`${base.person} の ${key} に ${value} はありません。使える値: ${allowed.join(", ")}`);
  }

  const state: State = {
    ...base,
    recipe: { ...base.recipe, ...given } as Recipe,
    facing: oneOf("facing", FACINGS, spec.facing, base.facing),
    pose: oneOf("pose", POSE_CHOICES, spec.pose, base.pose),
    expression: oneOf("expression", MOODS, spec.expression, base.expression),
    view: oneOf("view", VIEWS, spec.view, base.view),
    flip: spec.flip === undefined ? base.flip : spec.flip === true,
    item: oneOf("item", ITEM_CHOICES, spec.item, base.item),
    mark: oneOf("mark", MARK_CHOICES, spec.mark, base.mark),
    text: spec.text === undefined ? base.text : typeof spec.text === "string" ? spec.text : fail("text は文字列で指定します"),
  };
  // 画面で保存した JSON は item に関係なく text を持つので、空でないときだけ調べる
  if (state.text && state.item !== "flip" && !saved) fail("text は item が flip のときだけ使えます");
  const name = spec.name === undefined ? `character-${state.person}-${state.facing}-${state.pose}-${state.expression}` : String(spec.name);
  if (!name || name.startsWith(".") || /[/\\]/.test(name)) fail(`name ${JSON.stringify(name)} はファイル名に使えません`);
  return { name, state };
};

const toSvg = (state: State): string => {
  const now = effective(state);
  const common = { facing: now.facing, pose: now.pose, mood: now.expression, flip: state.flip, item: state.item, mark: state.mark, text: state.text };
  if (isAnimal(state.person)) {
    return renderToStaticMarkup(<Animal kind={state.person} fur={now.fur} view={now.view === "face" ? ANIMALS[state.person].face : FULL_VIEW} {...common} />);
  }
  const person = state.person as DrawnPerson;
  return renderToStaticMarkup(
    <Character person={person} hair={now.hair} top={now.top} build={now.build} bottom={now.bottom} glasses={now.glasses} colors={now}
      view={now.view === "face" ? faceView(person) : FULL_VIEW} id="c" {...common} />,
  );
};

const toPng = (svg: string, height: number): Buffer => {
  // ルートの svg は width と height が 100% なので、viewBox の大きさに置き換える
  const [, , w, h] = svg.match(/viewBox="([^"]+)"/)![1].split(" ").map(Number);
  const sized = svg.replace('width="100%" height="100%"', `width="${w}" height="${h}"`);
  return new Resvg(sized, { fitTo: { mode: "height", value: height } }).render().asPng();
};

const main = () => {
  const args = process.argv.slice(2);
  if (args[0] === "--list") return list();
  let height = 2048;
  const at = args.indexOf("--height");
  if (at >= 0) height = Number(args.splice(at, 2)[1]);
  const [file, out] = args;
  if (!file || !out || args.length !== 2 || !Number.isInteger(height) || height < 1) throw new Error(USAGE);

  const data = JSON.parse(readFileSync(file, "utf8"));
  const specs: Record<string, unknown>[] = Array.isArray(data) ? data : [data];
  // 全件を検査してから書き出す
  const jobs = specs.map((spec, i) => toJob(spec, `${i + 1}件目`));
  const twice = jobs.find((job, i) => jobs.findIndex((other) => other.name === job.name) !== i);
  if (twice) throw new Error(`name ${twice.name} が重複しています（上書きになります）`);

  mkdirSync(out, { recursive: true });
  for (const { name, state } of jobs) {
    const path = join(out, `${name}.png`);
    writeFileSync(path, toPng(toSvg(state), height));
    console.log(path);
  }
};

try {
  main();
} catch (e) {
  console.error(e instanceof Error ? e.message : e);
  process.exit(1);
}
