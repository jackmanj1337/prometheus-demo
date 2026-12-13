import { useEffect, useMemo } from "react";
import { wordFor } from "../play/words.ts";
import type { Pack } from "../simulation/index.ts";
import { artWarnings } from "./art.ts";
import { parseSeed, type AppState, type AppStore } from "./appStore.ts";

/** Parts the editor and the player app share. */

interface Props<State extends AppState> {
  readonly store: AppStore<State>;
  readonly state: AppState;
}

export function SkinPicker<State extends AppState>({ store, state }: Props<State>) {
  return (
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
  );
}

/** For testers: the pack's own start, or the starting state of an action script. */
export function StartPicker<State extends AppState>({ store, state }: Props<State>) {
  return (
    <label className="starts">
      Start from{" "}
      <select value={state.start ?? ""} onChange={(e) => store.chooseStart(e.target.value || null)}>
        <option value="">The pack's own start</option>
        {state.starts.map(({ id }) => (
          <option key={id} value={id}>
            {id}
          </option>
        ))}
      </select>
    </label>
  );
}

interface SeedProps {
  readonly value: string;
  readonly onChange: (value: string) => void;
}

/** Keeps what is typed as text, so a bad seed is shown instead of silently changed. */
export function SeedField({ value, onChange }: SeedProps) {
  const bad = parseSeed(value) === null;
  return (
    <label>
      Seed{" "}
      <input
        type="number"
        className="number"
        aria-invalid={bad}
        title={bad ? "The seed must be a whole number" : undefined}
        value={value}
        onChange={(e) => onChange(e.target.value)}
      />
    </label>
  );
}

/** Floats over the app, so nothing moves under the pointer. A timed one leaves by itself. */
export function NoticeBox<State extends AppState>(
  { store, state: { notice }, timed = false }: Props<State> & { readonly timed?: boolean },
) {
  const dismiss = () => store.set({ notice: null } as Partial<State>);
  useEffect(() => {
    if (!notice || !timed) return;
    const timer = setTimeout(dismiss, 8000);
    return () => clearTimeout(timer);
  }, [notice, timed]);
  if (!notice) return null;
  return (
    <p className={`notice floating ${notice.tone}`} role={notice.tone === "bad" ? "alert" : "status"}>
      {notice.text}
      <button onClick={dismiss}>Dismiss</button>
    </p>
  );
}

export function ArtWarning({ state: { art }, pack }: { state: AppState; pack: Pack | null }) {
  const warnings = useMemo(() => (art && pack ? artWarnings(art, pack) : []), [art, pack]);
  if (warnings.length === 0) return null;
  return (
    <p className="notice warn" role="status" data-testid="art-warning">
      {warnings.join(" ")} A magenta placeholder is shown. Play still works.
    </p>
  );
}
