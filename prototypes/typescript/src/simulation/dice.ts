import { sha256 } from "@noble/hashes/sha2.js";
import { bytesToHex, utf8ToBytes } from "@noble/hashes/utils.js";
import type { Tile } from "./types.ts";

const hash = (text: string): string => bytesToHex(sha256(utf8ToBytes(text)));

export const startHistory = (seed: number): string => hash(`prometheus-m0|${seed}`);

export const nextHistory = (history: string, record: string): string =>
  hash(`next|${history}|${record}`);

export const drawAt = (history: string, record: string, n: number): number =>
  Math.floor((parseInt(hash(`draw|${history}|${record}|${n}`).slice(0, 8), 16) * 100) / 2 ** 32);

export type Dice = () => number;

/** The draws for one action, numbered from 0 for as long as the action lasts. */
export function diceFor(history: string, record: string): Dice {
  let n = 0;
  return () => drawAt(history, record, n++);
}

export const unitRecord = (
  unit: string,
  from: Tile,
  to: Tile,
  action: string,
  target: string | null,
): string => `${unit}|${from.join(",")}|${to.join(",")}|${action}|${target ?? "-"}`;

export const endPhaseRecord = (faction: string): string => `end_phase|${faction}`;
