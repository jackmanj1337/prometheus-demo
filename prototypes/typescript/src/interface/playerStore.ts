import sharedStarts from "@shared/action-scripts.json?raw";
import referenceText from "@shared/reference-battle.json?raw";
import type { Host, OpenedFile } from "../desktop/host.ts";
import { playProblems, readPack, type Problem } from "../pack/index.ts";
import { parseScripts } from "../play/scripts.ts";
import { startBattle, type Pack, type Script, type Setup } from "../simulation/index.ts";
import { artWarnings } from "./art.ts";
import {
  APP_START,
  AppStore,
  messageOf,
  parseSeed,
  refusal,
  type AppState,
} from "./appStore.ts";

export interface PlayerState extends AppState {
  readonly pack: Pack;
  readonly packName: string;
  readonly problems: readonly Problem[];
  /** Starting states a tester can choose, read from an action script file. */
  readonly starts: readonly Script[];
  /** A script's ID, or null to start as the pack says. */
  readonly start: string | null;
  readonly playing: {
    readonly pack: Pack;
    readonly seed: number;
    readonly setup?: Setup | undefined;
  } | null;
}

const SHARED_STARTS = parseScripts(JSON.parse(sharedStarts));

/** The built-in reference battle always opens, so there is something to play without a file. */
function reference() {
  const result = readPack(referenceText);
  if (!result.opens) throw new Error("The built-in reference battle cannot open.");
  return {
    pack: result.pack,
    packName: "Reference battle (built in)",
    problems: result.problems,
    starts: SHARED_STARTS,
    start: null,
  };
}

/** The player app's state outside a battle. */
export class PlayerStore extends AppStore<PlayerState> {
  constructor(host: Host) {
    super(host, { ...APP_START, ...reference(), playing: null });
  }

  async start(): Promise<void> {
    await this.startArt();
    await this.attempt("The pack could not be opened", async () => {
      const file = await this.host.startupPack();
      if (file) this.#load(file);
    });
  }

  async open(): Promise<void> {
    await this.attempt("The pack could not be opened", async () => {
      const file = await this.host.openPack();
      if (file) this.#load(file);
    });
  }

  useReference(): void {
    this.set({ ...reference(), notice: null });
  }

  #load(file: OpenedFile): void {
    const result = readPack(file.text);
    if (!result.opens) {
      this.set({ notice: refusal(file, result.problems[0], this.get().packName) });
      return;
    }
    const { pack, problems } = result;
    this.set({ pack, problems, packName: file.name, start: null, notice: null });
  }

  async openStarts(): Promise<void> {
    await this.attempt("The test starts could not be opened", async () => {
      const file = await this.host.openStarts();
      if (!file) return;
      const starts = parseScripts(JSON.parse(file.text));
      this.set({ starts, start: null, notice: { tone: "good", text: `Opened ${file.name}.` } });
    });
  }

  /** Also takes the seed that belongs to the start, which can still be changed. */
  chooseStart(id: string | null): void {
    const script = this.get().starts.find((s) => s.id === id);
    this.set({ start: script?.id ?? null, ...(script && { seed: String(script.seed) }) });
  }

  play(): void {
    const { pack, starts, start, art } = this.get();
    const seed = parseSeed(this.get().seed);
    if (!art || seed === null || playProblems(pack).length > 0) return;
    const setup = starts.find((s) => s.id === start)?.setup;
    try {
      startBattle(pack, seed, setup);
      const [warning] = artWarnings(art, pack);
      const text = `${warning} A magenta placeholder is shown.`;
      this.set({ playing: { pack, seed, setup }, notice: warning ? { tone: "bad", text } : null });
    } catch (error) {
      this.set({ notice: { tone: "bad", text: `The battle cannot start. ${messageOf(error)}` } });
    }
  }

  leaveBattle(): void {
    this.set({ playing: null, notice: null });
  }
}
