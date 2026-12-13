import referenceText from "@shared/reference-battle.json?raw";
import type { PlayerHost, TextFile } from "../desktop/host.ts";
import { playProblems, readPack, type Problem } from "../pack/index.ts";
import { parseScripts } from "../play/scripts.ts";
import type { Play } from "../play/play.ts";
import { resume, suspend, type Suspended } from "../play/suspend.ts";
import { startBattle, type Battle, type Pack, type Setup } from "../simulation/index.ts";
import { artWarnings } from "./art.ts";
import {
  APP_START,
  AppStore,
  SHARED_STARTS,
  messageOf,
  parseSeed,
  refusal,
  type AppState,
} from "./appStore.ts";

export interface PlayerState extends AppState {
  readonly pack: Pack;
  readonly packName: string;
  readonly problems: readonly Problem[];
  /** The battle kept from last time, if any. */
  readonly kept: Suspended | null;
  /** Something the app wants to say on the start screen. */
  readonly note: string | null;
  readonly playing: {
    readonly pack: Pack;
    readonly seed: number;
    readonly setup?: Setup | undefined;
    /** Where to continue from, instead of the start. */
    readonly from?: Play | undefined;
  } | null;
}

const KEPT = "prometheus.battle";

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
  declare protected readonly host: PlayerHost;

  constructor(host: PlayerHost) {
    super(host, { ...APP_START, ...reference(), playing: null, kept: null, note: null });
  }

  async start(): Promise<void> {
    await this.startArt();
    this.set({ kept: this.#readKept() });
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

  #load(file: TextFile): void {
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

  play(): void {
    const { pack, art } = this.get();
    const seed = parseSeed(this.get().seed);
    if (!art || seed === null || playProblems(pack).length > 0) return;
    const setup = this.chosenSetup();
    try {
      startBattle(pack, seed, setup);
      const [warning] = artWarnings(art, pack);
      const text = `${warning} A magenta placeholder is shown.`;
      this.set({ playing: { pack, seed, setup }, notice: warning ? { tone: "bad", text } : null });
    } catch (error) {
      this.set({ notice: { tone: "bad", text: `The battle cannot start. ${messageOf(error)}` } });
    }
  }

  continueBattle(): void {
    const { kept, art } = this.get();
    if (!kept || !art) return;
    const { pack, seed, setup, play } = kept;
    this.set({ playing: { pack, seed, setup, from: play }, notice: null });
  }

  /** Called after every change, so closing the app at any moment loses nothing committed. */
  keepBattle(battle: Battle, setup: Setup | undefined): void {
    // Until something happens there is nothing to lose, and an older battle may still be wanted.
    if (!battle.log.some((e) => e.event === "action" || e.event === "phase_end")) return;
    try {
      localStorage.setItem(KEPT, suspend(battle, setup));
    } catch {
      const text = "There is no room to keep this battle. Do not close the app before you finish.";
      if (this.get().notice?.text !== text) this.set({ notice: { tone: "bad", text } });
    }
  }

  #readKept(): Suspended | null {
    try {
      return resume(localStorage.getItem(KEPT) ?? "");
    } catch {
      return null; // Storage is switched off.
    }
  }

  /** A finished battle is let go. An unfinished one can be continued. */
  leaveBattle(finished: boolean): void {
    if (finished) localStorage.removeItem(KEPT);
    this.set({ playing: null, notice: null, kept: this.#readKept() });
  }
}
