import { openingProblem } from "../pack/index.ts";
import type { Pack } from "../simulation/index.ts";

interface Step {
  readonly label: string;
  /** The pack on the other side of this step. */
  readonly pack: Pack;
}

/** The pack being edited, with its undo history. Plain data that is never modified. */
export interface WorkingCopy {
  readonly pack: Pack;
  /** The pack as last opened or saved. */
  readonly saved: Pack;
  readonly undo: readonly Step[];
  readonly redo: readonly Step[];
}

export const startEditing = (pack: Pack): WorkingCopy => ({ pack, saved: pack, undo: [], redo: [] });

/**
 * One undoable change. An edit may make a pack unplayable, but never one that
 * could not be opened again.
 */
export function applyEdit(copy: WorkingCopy, label: string, pack: Pack): WorkingCopy {
  if (pack === copy.pack) return copy;
  const problem = openingProblem(pack);
  if (problem) throw new Error(`That change is not allowed: ${problem.code} at ${problem.at}`);
  return { ...copy, pack, undo: [...copy.undo, { label, pack: copy.pack }], redo: [] };
}

export function undo(copy: WorkingCopy): WorkingCopy {
  const step = copy.undo.at(-1);
  if (!step) return copy;
  return {
    ...copy,
    pack: step.pack,
    undo: copy.undo.slice(0, -1),
    redo: [...copy.redo, { label: step.label, pack: copy.pack }],
  };
}

export function redo(copy: WorkingCopy): WorkingCopy {
  const step = copy.redo.at(-1);
  if (!step) return copy;
  return {
    ...copy,
    pack: step.pack,
    undo: [...copy.undo, { label: step.label, pack: copy.pack }],
    redo: copy.redo.slice(0, -1),
  };
}

/** Takes the pack that was written, because editing can continue while a file saves. */
export const markSaved = (copy: WorkingCopy, saved: Pack): WorkingCopy => ({ ...copy, saved });

export const hasChanges = (copy: WorkingCopy): boolean => copy.pack !== copy.saved;

