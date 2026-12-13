import referenceText from "@shared/reference-battle.json?raw";
import type { Host, TextFile } from "../desktop/host.ts";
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
  parsePointer,
  personAlliances,
  playProblems,
  readPack,
  writePack,
  type Problem,
} from "../pack/index.ts";
import { startBattle, type Pack, type Setup } from "../simulation/index.ts";
import { APP_START, AppStore, messageOf, parseSeed, refusal, type AppState } from "./appStore.ts";

export type Tool =
  | { readonly kind: "select" }
  | { readonly kind: "paint"; readonly symbol: string }
  | { readonly kind: "place"; readonly template: string | null }
  | { readonly kind: "objective"; readonly alliance: string; readonly index: number };

export type Tab = "unit" | "objectives" | "rules";

export interface EditorState extends AppState {
  readonly copy: WorkingCopy | null;
  /** Null path until a new pack is first saved. */
  readonly file: { readonly path: string | null; readonly name: string };
  readonly tool: Tool;
  readonly selected: string | null;
  readonly tab: Tab;
  /** The location to scroll to and focus. A new object each time, so repeating works. */
  readonly reveal: { readonly at: string } | null;
  /** The pack a preview started from, or null while editing. */
  readonly playing: {
    readonly pack: Pack;
    readonly seed: number;
    readonly setup?: Setup | undefined;
  } | null;
}

/** All editor state and every command that changes it. React only displays it. */
export class EditorStore extends AppStore<EditorState> {
  declare protected readonly host: Host;

  constructor(host: Host) {
    super(host, {
      ...APP_START,
      copy: null,
      file: { path: null, name: "" },
      tool: { kind: "select" },
      selected: null,
      tab: "unit",
      reveal: null,
      playing: null,
    });
  }

  get changed(): boolean {
    const { copy } = this.get();
    return copy !== null && hasChanges(copy);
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
      if (this.changed && !(await this.host.confirmDiscard())) return;
      const file = await this.host.openPack();
      if (file) this.#load(file);
    });
  }

  /** Starts from the built-in reference battle. The first save asks where to put it. */
  startFromReference(): void {
    this.#load({ path: null, name: "New pack", text: referenceText });
  }

  /** A pack that cannot open leaves the current one alone. */
  #load(file: { readonly path: string | null } & TextFile): void {
    const result = readPack(file.text);
    if (!result.opens) {
      const kept = this.get().copy ? this.get().file.name : null;
      this.set({ notice: refusal(file, result.problems[0], kept) });
      return;
    }
    this.set({
      copy: startEditing(result.pack),
      file: { path: file.path, name: file.name },
      tool: { kind: "select" },
      selected: result.pack.units[0]?.id ?? null,
      tab: "unit",
      reveal: null,
      start: null,
      notice: null,
      playing: null,
    });
    const [first] = result.problems;
    if (first) this.reveal(first);
  }

  async save(asNew = false): Promise<void> {
    const { copy, file } = this.get();
    if (!copy) return;
    await this.attempt("The pack was not saved", async () => {
      const suggested = file.path ?? `${copy.pack.id}.json`;
      const text = writePack(copy.pack);
      const saved = await this.host.savePack(asNew ? null : file.path, suggested, text);
      const current = this.get().copy;
      if (!saved || !current) return;
      this.set({
        copy: markSaved(current, copy.pack),
        file: saved,
        notice: { tone: "good", text: `Saved ${saved.name}.` },
      });
    });
  }

  edit(label: string, change: (pack: Pack) => Pack): void {
    const { copy } = this.get();
    if (!copy) return;
    try {
      this.#setCopy(applyEdit(copy, label, change(copy.pack)));
    } catch (error) {
      this.set({ notice: { tone: "bad", text: messageOf(error) } });
    }
  }

  undo(): void {
    const { copy } = this.get();
    if (copy) this.#setCopy(undo(copy));
  }

  redo(): void {
    const { copy } = this.get();
    if (copy) this.#setCopy(redo(copy));
  }

  #setCopy(copy: WorkingCopy): void {
    if (copy === this.get().copy) return;
    const { selected, tool } = this.get();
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
    const { copy } = this.get();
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
    const { copy } = this.get();
    const alliance = copy && personAlliances(copy.pack)[0];
    if (alliance) this.set({ tool: { kind: "objective", alliance, index: 0 }, tab: "objectives" });
  }

  play(): void {
    const { copy, playing } = this.get();
    const seed = parseSeed(this.get().seed);
    if (!copy || playing || seed === null || playProblems(copy.pack).length > 0) return;
    try {
      // A pack with no person's faction has no listed problem, yet cannot start.
      const setup = this.chosenSetup();
      startBattle(copy.pack, seed, setup);
      this.set({ playing: { pack: copy.pack, seed, setup }, notice: null });
    } catch (error) {
      this.set({ notice: { tone: "bad", text: messageOf(error) } });
    }
  }

  stopPlaying(): void {
    this.set({ playing: null, notice: null });
  }
}
