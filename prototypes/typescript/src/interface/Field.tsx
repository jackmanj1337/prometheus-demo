import { useEffect, useRef, useState, type ReactNode } from "react";
import { setValue } from "../editing/index.ts";
import {
  getAt,
  messageFor,
  pointer,
  type Path,
  type Problem,
  type ValueSpec,
} from "../pack/index.ts";
import type { Pack } from "../simulation/index.ts";
import type { EditorStore } from "./store.ts";
import { wordFor } from "../play/words.ts";

/** What every editing panel needs. */
export interface Editing {
  readonly store: EditorStore;
  readonly pack: Pack;
  readonly problems: readonly Problem[];
  readonly reveal: { readonly at: string } | null;
}

interface SpotProps extends Pick<Editing, "problems" | "reveal"> {
  readonly path: Path;
  readonly children: ReactNode;
}

/** A place a problem can point to. It shows the message and takes focus when revealed. */
export function ProblemSpot({ path, problems, reveal, children }: SpotProps) {
  const at = pointer(path);
  const spot = useRef<HTMLDivElement>(null);
  const here = problems.filter((p) => p.at === at);
  useEffect(() => {
    if (reveal?.at !== at) return;
    spot.current?.scrollIntoView({ block: "nearest" });
    spot.current?.querySelector<HTMLElement>("input, select, button")?.focus();
  }, [reveal, at]);
  return (
    <div ref={spot} className={here.length > 0 ? "spot faulty" : "spot"} data-at={at}>
      {children}
      {here.map((problem) => (
        <p key={problem.code} className="fault" role="alert">
          {messageFor(problem)} <code>{problem.code}</code>
        </p>
      ))}
    </div>
  );
}

interface FieldProps extends Editing {
  readonly path: Path;
  readonly spec: ValueSpec;
  readonly label?: string;
}

/** An editor for one value, chosen from the pack format's own description of it. */
export function Field({ path, spec, label, store, pack, problems, reveal }: FieldProps) {
  const name = label ?? wordFor(String(path.at(-1)));
  const save = (next: unknown) =>
    store.edit(`edit ${name.toLowerCase()}`, (p) => setValue(p, path, next));
  return (
    <ProblemSpot path={path} problems={problems} reveal={reveal}>
      <div className="field">
        <span className="name">{name}</span>
        <Control spec={spec} value={getAt(pack, path)} name={name} pack={pack} save={save} />
      </div>
    </ProblemSpot>
  );
}

interface ControlProps {
  readonly spec: ValueSpec;
  readonly value: unknown;
  readonly name: string;
  readonly pack: Pack;
  readonly save: (value: unknown) => void;
}

function Control({ spec, value, name, pack, save }: ControlProps) {
  switch (spec.kind) {
    case "text":
      return <Entry label={name} value={value as string} parse={(text) => text} save={save} />;
    case "whole":
      return <Whole label={name} value={value as number} min={spec.min} save={save} />;
    case "whole_or_null":
      return (
        <span className="pair">
          {value !== null && (
            <Whole label={name} value={value as number} min={spec.min} save={save} />
          )}
          <label>
            <input
              type="checkbox"
              checked={value === null}
              onChange={(e) => save(e.target.checked ? null : 1)}
            />{" "}
            Nobody can enter
          </label>
        </span>
      );
    case "flag":
      return (
        <input
          type="checkbox"
          aria-label={name}
          checked={value as boolean}
          onChange={(e) => save(e.target.checked)}
        />
      );
    case "pair": {
      const pair = value as readonly [number, number];
      return (
        <span className="pair">
          {spec.names.map((part, i) => (
            <label key={part}>
              {part}
              <Whole
                label={`${name}: ${part}`}
                value={pair[i]!}
                min={spec.min}
                save={(next) => save(pair.map((old, j) => (i === j ? next : old)))}
              />
            </label>
          ))}
        </span>
      );
    }
    case "choice": {
      const options = spec.options.map((o) => [o, wordFor(o)] as const);
      return <Choice label={name} value={value as string} options={options} save={save} />;
    }
    case "reference": {
      const options =
        spec.to === "weapons"
          ? Object.entries(pack.weapons).map(([id, weapon]) => [id, weapon.name] as const)
          : pack.factions.map((f) => [f.id, wordFor(f.id)] as const);
      return <Choice label={name} value={value as string} options={options} save={save} />;
    }
  }
}

interface ChoiceProps {
  readonly label: string;
  readonly value: string;
  readonly options: readonly (readonly [value: string, text: string])[];
  readonly save: (value: string) => void;
}

export function Choice({ label, value, options, save }: ChoiceProps) {
  return (
    <select aria-label={label} value={value} onChange={(e) => save(e.target.value)}>
      {options.map(([id, text]) => (
        <option key={id} value={id}>
          {text}
        </option>
      ))}
    </select>
  );
}

interface WholeProps {
  readonly label: string;
  readonly value: number;
  readonly min: number | undefined;
  readonly save: (value: number) => void;
}

function Whole({ min = -Infinity, ...props }: WholeProps) {
  const parse = (text: string): number => {
    const number = Number(text);
    if (!/^-?\d+$/.test(text.trim()) || !Number.isSafeInteger(number) || number < min)
      throw new Error(`Enter a whole number${min > -Infinity ? ` of at least ${min}` : ""}.`);
    return number === 0 ? 0 : number; // "-0" is 0.
  };
  return <Entry {...props} parse={parse} numeric />;
}

interface EntryProps<T> {
  readonly label: string;
  readonly value: T;
  readonly parse: (text: string) => T;
  readonly save: (value: T) => void;
  readonly numeric?: boolean;
}

/** A text box that saves on Enter or when left, so one change is one undo step. */
function Entry<T extends string | number>(props: EntryProps<T>) {
  const { label, value, parse, save, numeric = false } = props;
  const [draft, setDraft] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  function finish(): void {
    if (draft === null) return;
    setDraft(null);
    try {
      save(parse(draft));
    } catch (problem) {
      setError(`${(problem as Error).message} “${draft}” was not used.`);
    }
  }
  return (
    <span className="entry">
      <input
        type="text"
        inputMode={numeric ? "numeric" : "text"}
        className={numeric ? "number" : ""}
        aria-label={label}
        data-draft={draft !== null}
        value={draft ?? String(value)}
        onChange={(e) => {
          setDraft(e.target.value);
          setError(null);
        }}
        onBlur={finish}
        onKeyDown={(e) => {
          if (e.key === "Enter") finish();
          if (e.key === "Escape") setDraft(null);
        }}
      />
      {error && (
        <span className="fault" role="alert">
          {error}
        </span>
      )}
    </span>
  );
}
