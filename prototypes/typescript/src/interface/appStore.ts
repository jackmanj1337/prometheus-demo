import type { Host, OpenedFile } from "../desktop/host.ts";
import { messageFor, type Problem } from "../pack/index.ts";
import { loadArt, type Art } from "./art.ts";

export interface Notice {
  readonly tone: "good" | "bad";
  readonly text: string;
}

/** What the editor and the player app both keep. */
export interface AppState {
  readonly notice: Notice | null;
  readonly skins: readonly string[];
  readonly skin: string;
  readonly art: Art | null;
  /** As typed, so a half-typed seed is not lost. */
  readonly seed: string;
}

export const APP_START: AppState = {
  notice: null,
  skins: [],
  skin: "skin-default.json",
  art: null,
  seed: "1",
};

export function parseSeed(text: string): number | null {
  const seed = Number(text);
  if (!/^-?\d+$/.test(text.trim()) || !Number.isSafeInteger(seed)) return null;
  return seed === 0 ? 0 : seed; // "-0" is 0.
}

/** Electron wraps errors from the desktop side in its own wording. */
export const messageOf = (error: unknown): string =>
  (error instanceof Error ? error.message : String(error)).replace(
    /^Error invoking remote method '\w+': (\w*Error: )?/,
    "",
  );

/** Why a pack was refused, and what is still open. */
export function refusal(file: Pick<OpenedFile, "name">, problem: Problem, kept: string | null): Notice {
  const where = problem.at && ` at ${problem.at}`;
  const still = kept === null ? "" : ` ${kept} is still open.`;
  const text = `${file.name} cannot open. ${messageFor(problem)} (${problem.code}${where})${still}`;
  return { tone: "bad", text };
}

/** Holds an app's state and tells React when it changes. */
export class AppStore<State extends AppState> {
  protected readonly host: Host;
  readonly #listeners = new Set<() => void>();
  #state: State;
  #wantedSkin = "";

  constructor(host: Host, state: State) {
    this.host = host;
    this.#state = state;
  }

  readonly get = (): State => this.#state;
  readonly subscribe = (listener: () => void): (() => void) => {
    this.#listeners.add(listener);
    return () => this.#listeners.delete(listener);
  };
  readonly set = (change: Partial<State>): void => {
    this.#state = { ...this.#state, ...change };
    for (const listener of this.#listeners) listener();
  };
  /** For fields both apps have. TypeScript cannot tell that they fit every State. */
  protected readonly setApp = (change: Partial<AppState>): void => this.set(change as Partial<State>);

  protected async startArt(): Promise<void> {
    await this.attempt("The skins could not be listed", async () => {
      this.setApp({ skins: await this.host.listSkins() });
    });
    await this.chooseSkin(this.#state.skin);
  }

  async chooseSkin(skin: string): Promise<void> {
    this.#wantedSkin = skin;
    await this.attempt("The skin could not be used, so nothing changed", async () => {
      const art = await loadArt(skin);
      // A slow skin must not replace one chosen after it.
      if (this.#wantedSkin === skin) this.setApp({ art, skin });
    });
  }

  async saveLog(name: string, text: string): Promise<void> {
    await this.attempt("The log was not saved", async () => {
      const saved = await this.host.saveLog(name, text);
      if (saved) this.setApp({ notice: { tone: "good", text: `Saved ${saved.name}.` } });
    });
  }

  protected async attempt(failure: string, work: () => Promise<void>): Promise<void> {
    try {
      await work();
    } catch (error) {
      this.setApp({ notice: { tone: "bad", text: `${failure}. ${messageOf(error)}` } });
    }
  }
}
