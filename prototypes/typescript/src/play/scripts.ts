import type { Action, Script, Setup, Tile } from "../simulation/index.ts";

/**
 * Checks an action script file's shape, so a typing mistake stops with a clear
 * message. It never judges whether an action is legal; the simulation does that.
 */
export function parseScripts(data: unknown): Script[] {
  const scripts = list(data, "scripts").map(parseScript);
  const files = new Set<string>();
  for (const { id } of scripts) {
    const file = id.toLowerCase();
    if (files.has(file)) throw new Error(`Two scripts would write ${id}.json`);
    files.add(file);
  }
  return scripts;
}

function parseScript(data: unknown, index: number): Script {
  const at = `scripts/${index}`;
  const script = object(data, at, ["id", "seed", "setup", "actions"]);
  const id = text(script["id"], `${at}/id`);
  if (!/^[\w-]+$/.test(id)) throw new Error(`${at}/id cannot be used as a file name: ${id}`);
  return {
    id,
    seed: whole(script["seed"], `${at}/seed`),
    ...(script["setup"] !== undefined && { setup: parseSetup(script["setup"], `${at}/setup`) }),
    actions: list(script["actions"], `${at}/actions`).map((action, i) =>
      parseAction(action, `${at}/actions/${i}`),
    ),
  };
}

function parseSetup(data: unknown, at: string): Setup {
  const { turn, remove, units } = object(data, at, ["turn", "remove", "units"]);
  return {
    ...(turn !== undefined && { turn: whole(turn, `${at}/turn`, 1) }),
    ...(remove !== undefined && {
      remove: list(remove, `${at}/remove`).map((id, i) => text(id, `${at}/remove/${i}`)),
    }),
    ...(units !== undefined && {
      units: Object.fromEntries(
        Object.entries(object(units, `${at}/units`)).map(([id, change]) => [
          id,
          parseUnitChange(change, `${at}/units/${id}`),
        ]),
      ),
    }),
  };
}

function parseUnitChange(data: unknown, at: string) {
  const change = object(data, at, ["tile", "hp", "mov"]);
  return {
    ...(change["tile"] !== undefined && { tile: tile(change["tile"], `${at}/tile`) }),
    ...(change["hp"] !== undefined && { hp: whole(change["hp"], `${at}/hp`, 1) }),
    ...(change["mov"] !== undefined && { mov: whole(change["mov"], `${at}/mov`, 0) }),
  };
}

function parseAction(data: unknown, at: string): Action {
  const action = object(data, at, ["unit", "to", "do", "target"]);
  const kind = action["do"];
  if (kind === "end_phase") return { do: kind };
  if (kind !== "attack" && kind !== "wait" && kind !== "seize")
    throw new Error(`${at}/do must be attack, wait, seize or end_phase`);
  const unit = text(action["unit"], `${at}/unit`);
  const to = tile(action["to"], `${at}/to`);
  if (kind !== "attack") return { do: kind, unit, to };
  const target = action["target"] ?? null;
  return { do: kind, unit, to, target: target === null ? null : text(target, `${at}/target`) };
}

function object(data: unknown, at: string, fields?: string[]): Record<string, unknown> {
  if (typeof data !== "object" || data === null || Array.isArray(data))
    throw new Error(`${at} must be an object`);
  const unknown = fields && Object.keys(data).find((key) => !fields.includes(key));
  if (unknown !== undefined) throw new Error(`${at} has an unknown field: ${unknown}`);
  return data as Record<string, unknown>;
}

function list(data: unknown, at: string): unknown[] {
  if (!Array.isArray(data)) throw new Error(`${at} must be a list`);
  return data;
}

function text(data: unknown, at: string): string {
  if (typeof data !== "string") throw new Error(`${at} must be text`);
  return data;
}

function whole(data: unknown, at: string, min = -Infinity): number {
  if (!Number.isSafeInteger(data) || (data as number) < min)
    throw new Error(`${at} must be a whole number${min > -Infinity ? ` of at least ${min}` : ""}`);
  return data as number;
}

function tile(data: unknown, at: string): Tile {
  const values = list(data, at);
  if (values.length !== 2) throw new Error(`${at} must be [column, row]`);
  return [whole(values[0], at), whole(values[1], at)];
}
