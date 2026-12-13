import { useEffect, useMemo, useSyncExternalStore } from "react";
import { messageFor, playProblems, type Problem } from "../pack/index.ts";
import type { Pack } from "../simulation/index.ts";
import { artWarnings } from "./art.ts";
import { EditorBoard } from "./EditorBoard.tsx";
import { Inspector } from "./Inspector.tsx";
import { Preview } from "./Preview.tsx";
import { parseSeed, type EditorState, type EditorStore } from "./store.ts";
import { wordFor } from "../play/words.ts";

/** Uses whatever is half typed, as clicking elsewhere would. */
const finishTyping = () => (document.activeElement as HTMLElement | null)?.blur();

function useShortcuts(store: EditorStore): void {
  useEffect(() => {
    const press = (event: KeyboardEvent) => {
      if (!(event.ctrlKey || event.metaKey) || event.altKey) return;
      const key = event.shiftKey ? `shift+${event.key.toLowerCase()}` : event.key.toLowerCase();
      const commands: Record<string, () => void> = {
        s: () => void store.save(),
        "shift+s": () => void store.save(true),
        o: () => void store.open(),
        z: () => store.undo(),
        y: () => store.redo(),
        "shift+z": () => store.redo(),
      };
      const command = commands[key];
      // The preview has no undo, and opening a pack from it would be a surprise.
      if (!command || store.get().playing) return;
      const isUndoOrRedo = key.endsWith("z") || key === "y";
      // Half-typed text keeps the browser's own undo.
      if (isUndoOrRedo && (event.target as HTMLElement).dataset["draft"] === "true") return;
      event.preventDefault();
      finishTyping();
      command();
    };
    const leave = (event: BeforeUnloadEvent) => {
      finishTyping();
      if (store.changed) event.preventDefault();
    };
    window.addEventListener("keydown", press);
    window.addEventListener("beforeunload", leave);
    return () => {
      window.removeEventListener("keydown", press);
      window.removeEventListener("beforeunload", leave);
    };
  }, [store]);
}

export function App({ store }: { readonly store: EditorStore }) {
  const state = useSyncExternalStore(store.subscribe, store.get);
  const { art, playing } = state;
  const pack = state.copy?.pack ?? null;
  const problems = useMemo(() => (pack ? playProblems(pack) : []), [pack]);
  useShortcuts(store);
  const title = pack ? `${store.changed ? "• " : ""}${state.file.name}` : "No pack open";
  useEffect(() => {
    document.title = `${title} - Prometheus editor`;
  }, [title]);

  return (
    <main>
      <Toolbar store={store} state={state} title={title} blocked={problems.length > 0} />
      <Messages store={store} state={state} pack={pack} />
      {!pack && (
        <section className="welcome">
          <h1>Prometheus editor</h1>
          <p>Open a pack file, or start from a copy of the reference battle.</p>
          <div className="row">
            <button className="primary" onClick={() => void store.open()}>
              Open a pack
            </button>
            <button onClick={() => store.startFromReference()}>
              Start from the reference battle
            </button>
          </div>
        </section>
      )}
      {art && playing && <Preview store={store} art={art} pack={playing.pack} seed={playing.seed} />}
      {pack && art && !playing && (
        <div className="workspace">
          <Tools store={store} state={state} pack={pack} problems={problems} />
          <EditorBoard store={store} state={state} pack={pack} art={art} problems={problems} />
          <Inspector
            store={store}
            pack={pack}
            problems={problems}
            reveal={state.reveal}
            tab={state.tab}
            tool={state.tool}
            selected={state.selected}
          />
        </div>
      )}
    </main>
  );
}

interface ToolbarProps {
  readonly store: EditorStore;
  readonly state: EditorState;
  readonly title: string;
  readonly blocked: boolean;
}

function Toolbar({ store, state, title, blocked }: ToolbarProps) {
  const { copy, playing } = state;
  const toUndo = copy?.undo.at(-1);
  const toRedo = copy?.redo.at(-1);
  const badSeed = parseSeed(state.seed) === null;
  return (
    <header className="toolbar">
      {!playing && (
        <>
          <button onClick={() => void store.open()} title="Ctrl+O">
            Open
          </button>
          <button disabled={!copy} onClick={() => void store.save()} title="Ctrl+S">
            Save
          </button>
          <button disabled={!copy} onClick={() => void store.save(true)} title="Ctrl+Shift+S">
            Save as
          </button>
          <button
            disabled={!toUndo}
            onClick={() => store.undo()}
            title={toUndo ? `Undo ${toUndo.label} (Ctrl+Z)` : "Nothing to undo"}
          >
            Undo
          </button>
          <button
            disabled={!toRedo}
            onClick={() => store.redo()}
            title={toRedo ? `Redo ${toRedo.label} (Ctrl+Y)` : "Nothing to redo"}
          >
            Redo
          </button>
        </>
      )}
      <span className="title" data-testid="title">
        {playing ? `Previewing ${title}` : title}
      </span>
      <label>
        Skin{" "}
        <select value={state.skin} onChange={(e) => void store.chooseSkin(e.target.value)}>
          {state.skins.map((file) => (
            <option key={file} value={file}>
              {wordFor(file.replace(/^skin-|\.json$/g, "").replaceAll("-", " "))}
            </option>
          ))}
        </select>
      </label>
      {copy && !playing && (
        <>
          <label>
            Seed{" "}
            <input
              className="number"
              aria-invalid={badSeed}
              value={state.seed}
              onChange={(e) => store.set({ seed: e.target.value })}
            />
          </label>
          <button
            className="primary"
            disabled={blocked || badSeed}
            title={
              blocked
                ? "Fix the listed problems first"
                : badSeed
                  ? "The seed must be a whole number"
                  : "Try this battle"
            }
            onClick={() => store.play()}
          >
            Play
          </button>
        </>
      )}
    </header>
  );
}

interface MessagesProps {
  readonly store: EditorStore;
  readonly state: EditorState;
  readonly pack: Pack | null;
}

function Messages({ store, state, pack }: MessagesProps) {
  const { art, notice } = state;
  const warnings = useMemo(() => (art && pack ? artWarnings(art, pack) : []), [art, pack]);
  return (
    <div className="messages">
      {notice && (
        <p className={`notice ${notice.tone}`} role={notice.tone === "bad" ? "alert" : "status"}>
          {notice.text}
          <button onClick={() => store.set({ notice: null })}>Dismiss</button>
        </p>
      )}
      {warnings.length > 0 && (
        <p className="notice warn" role="status" data-testid="art-warning">
          {warnings.join(" ")} A magenta placeholder is shown. Play still works.
        </p>
      )}
    </div>
  );
}

interface ToolsProps {
  readonly store: EditorStore;
  readonly state: EditorState;
  readonly pack: Pack;
  readonly problems: readonly Problem[];
}

function Tools({ store, state, pack, problems }: ToolsProps) {
  const { tool, selected } = state;
  const isFaulty = (index: number) => problems.some((p) => p.at.startsWith(`/units/${index}/`));
  return (
    <nav className="tools" aria-label="Tools and units">
      <h3>Tools</h3>
      <button
        aria-pressed={tool.kind === "select"}
        onClick={() => store.set({ tool: { kind: "select" } })}
      >
        Select and move
      </button>
      {Object.entries(pack.terrain).map(([symbol, { id }]) => (
        <button
          key={symbol}
          aria-pressed={tool.kind === "paint" && tool.symbol === symbol}
          onClick={() => store.set({ tool: { kind: "paint", symbol } })}
        >
          Paint {id}
        </button>
      ))}
      <button aria-pressed={tool.kind === "objective"} onClick={() => store.useObjectiveTool()}>
        Move objective
      </button>
      <button
        aria-pressed={tool.kind === "place"}
        onClick={() => store.set({ tool: { kind: "place", template: selected } })}
      >
        Place unit
      </button>
      {tool.kind === "place" && (
        <label className="template">
          Copy of{" "}
          <select
            value={tool.template ?? ""}
            onChange={(e) =>
              store.set({ tool: { kind: "place", template: e.target.value || null } })
            }
          >
            <option value="">A plain unit</option>
            {pack.units.map((u) => (
              <option key={u.id} value={u.id}>
                {u.name}
              </option>
            ))}
          </select>
        </label>
      )}

      <h3>Units</h3>
      {pack.units.map((unit, i) => (
        <button
          key={unit.id}
          aria-pressed={unit.id === selected}
          onClick={() => store.selectUnit(unit.id)}
        >
          {unit.name} <small>{wordFor(unit.faction)}</small>
          {isFaulty(i) && (
            <span className="badge" role="img" aria-label="has a problem">
              !
            </span>
          )}
        </button>
      ))}

      <h3 data-testid="problem-count">
        {problems.length === 0 ? "Ready to play" : `${problems.length} to fix before play`}
      </h3>
      {problems.map((problem) => (
        <button
          key={problem.code + problem.at}
          className="problem"
          onClick={() => store.reveal(problem)}
        >
          {messageFor(problem)} <small>{problem.at}</small>
        </button>
      ))}
    </nav>
  );
}
