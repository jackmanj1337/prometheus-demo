import referenceText from "@shared/reference-battle.json?raw";
import type { Host, OpenedFile } from "../desktop/host.ts";
import {
  applyEdit,
  hasChanges,
  markSaved,
  redo,
  startEditing,
  undo,
  type WorkingCopy,
} from "../editing/index.ts";
import {
  getAt,
  messageFor,
  parsePointer,
  personAlliances,
  playProblems,
  readPack,
  writePack,
  type Problem,
} from "../pack/index.ts";
import { startBattle, type Pack } from "../simulation/index.ts";
import { loadArt, type Art } from "./art.ts";

export type Tool =
  | { readonly kind: "select" }
  | { readonly kind: "paint"; readonly symbol: string }
  | { readonly kind: "place"; readonly template: string | null }
  | { readonly kind: "objective"; readonly alliance: string; readonly index: number };

export type Tab = "unit" | "objectives" | "rules";

export interface EditorState {
  readonly copy: WorkingCopy | null;
  /** Null path until a new pack is first saved. */
  readonly file: { readonly path: string | null; readonly name: string };
  readonly tool: Tool;
  readonly selected: string | null;
  readonly tab: Tab;
  /** The location to scroll to and focus. A new object each time, so repeating works. */
  readonly reveal: { readonly at: string } | null;
  readonly notice: { readonly tone: "good" | "bad"; readonly text: string } | null;
  readonly skins: readonly string[];
  readonly skin: string;
  readonly art: Art | null;
  readonly seed: string;
  /** The pack a preview started from, or null while editing. */
  readonly playing: { readonly pack: Pack; readonly seed: number } | null;
}

export function parseSeed(text: string): number | null {
  const seed = Number(text);
  if (!/^-?\d+$/.test(text.trim()) || !Number.isSafeInteger(seed)) return null;
  return seed === 0 ? 0 : seed; // "-0" is 0.
}

/** Electron wraps errors from the desktop side in its own wording. */
const messageOf = (error: unknown): string =>
  (error instanceof Error ? error.message : String(error)).replace(
    /^Error invoking remote method '\w+': (\w*Error: )?/,
    "",
  );

/** All editor state and every command that changes it. React only displays it. */
export class EditorStore {
  readonly #host: Host;
  readonly #listeners = new Set<() => void>();
  #state: EditorState = {
    copy: null,
    file: { path: null, name: "" },
    tool: { kind: "select" },
    selected: null,
    tab: "unit",
    reveal: null,
    notice: null,
    skins: [],
    skin: "skin-default.json",
    art: null,
    seed: "1",
    playing: null,
  };

  constructor(host: Host) {
    this.#host = host;
  }

  readonly get = (): EditorState => this.#state;
  readonly subscribe = (listener: () => void): (() => void) => {
    this.#listeners.add(listener);
    return () => this.#listeners.delete(listener);
  };
  readonly set = (change: Partial<EditorState>): void => {
    this.#state = { ...this.#state, ...change };
    for (const listener of this.#listeners) listener();
  };

  get changed(): boolean {
    return this.#state.copy !== null && hasChanges(this.#state.copy);
  }

  async start(): Promise<void> {
    await this.#attempt("The skins could not be listed", async () => {
      this.set({ skins: await this.#host.listSkins() });
    });
    await this.chooseSkin(this.#state.skin);
    await this.#attempt("The pack could not be opened", async () => {
      const file = await this.#host.startupPack();
      if (file) this.#load(file);
    });
  }

  async chooseSkin(skin: string): Promise<void> {
    await this.#attempt("The skin could not be used, so nothing changed", async () => {
      const art = await loadArt(skin);
      this.set({ art, skin });
    });
  }

  async open(): Promise<void> {
    await this.#attempt("The pack could not be opened", async () => {
      if (this.changed && !(await this.#host.confirmDiscard())) return;
      const file = await this.#host.openPack();
      if (file) this.#load(file);
    });
  }

  /** Starts from the built-in reference battle. The first save asks where to put it. */
  startFromReference(): void {
    this.#load({ path: null, name: "New pack", text: referenceText });
  }

  /** A pack that cannot open leaves the current one alone. */
  #load(file: { readonly path: string | null } & Omit<OpenedFile, "path">): void {
    const result = readPack(file.text);
    if (!result.opens) {
      const [problem] = result.problems;
      const where = problem.at && ` at ${problem.at}`;
      const kept = this.#state.copy ? ` ${this.#state.file.name} is still open.` : "";
      const text = `${file.name} cannot open. ${messageFor(problem)} (${problem.code}${where})${kept}`;
      this.set({ notice: { tone: "bad", text } });
      return;
    }
    this.set({
      copy: startEditing(result.pack),
      file: { path: file.path, name: file.name },
      tool: { kind: "select" },
      selected: result.pack.units[0]?.id ?? null,
      tab: "unit",
      reveal: null,
      notice: null,
      playing: null,
    });
    const [first] = result.problems;
    if (first) this.reveal(first);
  }

  async save(asNew = false): Promise<void> {
    const { copy, file } = this.#state;
    if (!copy) return;
    await this.#attempt("The pack was not saved", async () => {
      const suggested = file.path ?? `${copy.pack.id}.json`;
      const text = writePack(copy.pack);
      const saved = await this.#host.savePack(asNew ? null : file.path, suggested, text);
      const current = this.#state.copy;
      if (!saved || !current) return;
      this.set({
        copy: markSaved(current, copy.pack),
        file: saved,
        notice: { tone: "good", text: `Saved ${saved.name}.` },
      });
    });
  }

  async saveLog(name: string, text: string): Promise<void> {
    await this.#attempt("The log was not saved", async () => {
      const saved = await this.#host.saveLog(name, text);
      if (saved) this.set({ notice: { tone: "good", text: `Saved ${saved.name}.` } });
    });
  }

  edit(label: string, change: (pack: Pack) => Pack): void {
    const { copy } = this.#state;
    if (!copy) return;
    try {
      this.#setCopy(applyEdit(copy, label, change(copy.pack)));
    } catch (error) {
      this.set({ notice: { tone: "bad", text: messageOf(error) } });
    }
  }

  undo(): void {
    if (this.#state.copy) this.#setCopy(undo(this.#state.copy));
  }

  redo(): void {
    if (this.#state.copy) this.#setCopy(redo(this.#state.copy));
  }

  #setCopy(copy: WorkingCopy): void {
    if (copy === this.#state.copy) return;
    const { selected, tool } = this.#state;
    const exists = (id: string | null) => copy.pack.units.some((u) => u.id === id);
    this.set({
      copy,
      notice: null,
      selected: exists(selected) ? selected : null,
      ...(tool.kind === "place" && !exists(tool.template) && { tool: { ...tool, template: null } }),
    });
  }

  selectUnit(id: string | null): void {
    this.set({ selected: id, ...(id !== null && { tab: "unit" }) });
  }

  /** Opens the panel that holds a problem's field, then focuses it. */
  reveal({ at }: Problem): void {
    const { copy } = this.#state;
    if (!copy) return;
    const path = parsePointer(at);
    if (path[0] === "units") {
      const { id } = getAt(copy.pack, path.slice(0, 2)) as { id: string };
      this.set({ tab: "unit", selected: id, reveal: { at } });
    } else {
      this.set({ tab: "objectives", reveal: { at } });
    }
  }

  useObjectiveTool(): void {
    const { copy } = this.#state;
    const alliance = copy && personAlliances(copy.pack)[0];
    if (alliance) this.set({ tool: { kind: "objective", alliance, index: 0 }, tab: "objectives" });
  }

  play(): void {
    const { copy, playing } = this.#state;
    const seed = parseSeed(this.#state.seed);
    if (!copy || playing || seed === null || playProblems(copy.pack).length > 0) return;
    try {
      // A pack with no person's faction has no listed problem, yet cannot start.
      startBattle(copy.pack, seed);
      this.set({ playing: { pack: copy.pack, seed }, notice: null });
    } catch (error) {
      this.set({ notice: { tone: "bad", text: messageOf(error) } });
    }
  }

  stopPlaying(): void {
    this.set({ playing: null, notice: null });
  }

  async #attempt(failure: string, work: () => Promise<void>): Promise<void> {
    try {
      await work();
    } catch (error) {
      this.set({ notice: { tone: "bad", text: `${failure}. ${messageOf(error)}` } });
    }
  }
}
