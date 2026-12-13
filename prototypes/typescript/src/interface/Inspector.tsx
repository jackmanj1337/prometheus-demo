import {
  addDefeatRule,
  alliancesWithObjectives,
  removeRule,
  removeUnit,
  setValue,
} from "../editing/index.ts";
import {
  INTERACTION,
  SEIZE,
  TERRAIN,
  TURN_LIMIT,
  UNIT,
  WEAPON,
  type ObjectSpec,
  type Path,
  type ValueSpec,
} from "../pack/index.ts";
import type { Objectives } from "../simulation/index.ts";
import { Choice, Field, ProblemSpot, type Editing } from "./Field.tsx";
import type { Tab, Tool } from "./store.ts";
import { wordFor } from "../play/words.ts";

const TABS: readonly (readonly [Tab, string])[] = [
  ["unit", "Unit"],
  ["objectives", "Objectives"],
  ["rules", "Pack and rules"],
];

interface Props extends Editing {
  readonly tab: Tab;
  readonly tool: Tool;
  readonly selected: string | null;
}

export function Inspector({ tab, tool, selected, ...editing }: Props) {
  const index = editing.pack.units.findIndex((u) => u.id === selected);
  return (
    <aside className="inspector">
      <div role="tablist" className="tabs">
        {TABS.map(([id, name]) => (
          <button
            key={id}
            role="tab"
            aria-selected={tab === id}
            onClick={() => editing.store.set({ tab: id })}
          >
            {name}
          </button>
        ))}
      </div>
      <div className="panel" role="tabpanel">
        {tab === "unit" && index >= 0 && <UnitPanel key={selected} index={index} {...editing} />}
        {tab === "unit" && index < 0 && <p className="quiet">Select a unit to edit it.</p>}
        {tab === "objectives" &&
          alliancesWithObjectives(editing.pack).map(([alliance, objectives]) => (
            <AlliancePanel
              key={alliance}
              alliance={alliance}
              objectives={objectives}
              tool={tool}
              {...editing}
            />
          ))}
        {tab === "rules" && <RulesPanel {...editing} />}
      </div>
    </aside>
  );
}

interface FieldsProps extends Editing {
  readonly spec: ObjectSpec;
  readonly path: Path;
}

/** A field for each value an object holds. IDs of units are shown but never edited. */
function Fields({ spec, path, ...editing }: FieldsProps) {
  return Object.entries(spec.fields)
    .filter(([name]) => !(spec === UNIT && name === "id"))
    .map(([name, field]) => (
      <Field key={name} path={[...path, name]} spec={field as ValueSpec} {...editing} />
    ));
}

function UnitPanel({ index, ...editing }: Editing & { readonly index: number }) {
  const unit = editing.pack.units[index]!;
  return (
    <>
      <header className="row">
        <h2>{unit.name}</h2>
        <button
          className="danger"
          onClick={() => editing.store.edit("remove unit", (p) => removeUnit(p, unit.id))}
        >
          Remove unit
        </button>
      </header>
      <p className="quiet">ID: {unit.id}</p>
      <Fields spec={UNIT} path={["units", index]} {...editing} />
    </>
  );
}

interface AllianceProps extends Editing {
  readonly alliance: string;
  readonly objectives: Objectives;
  readonly tool: Tool;
}

function AlliancePanel({ alliance, objectives, tool, ...editing }: AllianceProps) {
  const { store, pack, problems, reveal } = editing;
  const { victory, defeat } = objectives;
  const at = (...rest: Path): Path => ["objectives", alliance, ...rest];
  const picking = (index: number) =>
    tool.kind === "objective" && tool.alliance === alliance && tool.index === index;
  const pick = (index: number) => store.set({ tool: { kind: "objective", alliance, index } });

  const removeButton = (list: "victory" | "defeat", index: number) => (
    <button
      onClick={() => store.edit("remove objective", (p) => removeRule(p, alliance, list, index))}
    >
      Remove
    </button>
  );
  const units = pack.units.map((u) => [u.id, u.name] as const);
  const unitsWith = (id: string) =>
    units.some(([known]) => known === id) ? units : [[id, `${id} (missing)`] as const, ...units];

  return (
    <section>
      <h2>{wordFor(alliance)}</h2>
      <h3>Win by doing all of these</h3>
      {victory.map((_, i) => (
        <ProblemSpot key={i} path={at("victory", i)} problems={problems} reveal={reveal}>
          <div className="card">
            <div className="row">
              <strong>Seize</strong>
              <button aria-pressed={picking(i)} onClick={() => pick(i)}>
                {picking(i) ? "Click a tile" : "Move on map"}
              </button>
              {removeButton("victory", i)}
            </div>
            <Field path={at("victory", i, "tile")} spec={SEIZE.fields.tile} {...editing} />
          </div>
        </ProblemSpot>
      ))}
      <ProblemSpot path={at("victory")} problems={problems} reveal={reveal}>
        <button aria-pressed={picking(victory.length)} onClick={() => pick(victory.length)}>
          {picking(victory.length) ? "Click a tile on the map" : "Add a seize objective"}
        </button>
      </ProblemSpot>

      <h3>Lose if any of these happens</h3>
      {defeat.map((rule, i) => (
        <div key={i} className="card">
          <div className="row">
            <strong>{rule.type === "protect" ? "A protected unit falls" : "Time runs out"}</strong>
            {removeButton("defeat", i)}
          </div>
          {rule.type === "turn_limit" ? (
            <Field
              path={at("defeat", i, "turns")}
              spec={TURN_LIMIT.fields.turns}
              label="Last turn"
              {...editing}
            />
          ) : (
            <ProblemSpot path={at("defeat", i, "unit")} problems={problems} reveal={reveal}>
              <div className="field">
                <span className="name">Unit</span>
                <Choice
                  label="Protected unit"
                  value={rule.unit}
                  options={unitsWith(rule.unit)}
                  save={(id) =>
                    store.edit("edit protected unit", (p) =>
                      setValue(p, at("defeat", i, "unit"), id),
                    )
                  }
                />
              </div>
            </ProblemSpot>
          )}
        </div>
      ))}
      <div className="row">
        <button
          disabled={units.length === 0}
          onClick={() =>
            store.edit("add defeat rule", (p) =>
              addDefeatRule(p, alliance, { type: "protect", unit: units[0]![0] }),
            )
          }
        >
          Protect a unit
        </button>
        <button
          onClick={() =>
            store.edit("add defeat rule", (p) =>
              addDefeatRule(p, alliance, { type: "turn_limit", turns: 8 }),
            )
          }
        >
          Add a turn limit
        </button>
      </div>
    </section>
  );
}

function RulesPanel(editing: Editing) {
  const { pack } = editing;
  return (
    <>
      <h2>Pack</h2>
      <Field path={["name"]} spec={{ kind: "text" }} {...editing} />
      <p className="quiet">
        ID: {pack.id}. Version: {pack.pack_version}. Status: {pack.status}.
      </p>
      <h2>Terrain</h2>
      {Object.entries(pack.terrain).map(([symbol, { id }]) => (
        <details key={symbol}>
          <summary>
            {wordFor(id)} <code>{symbol}</code>
          </summary>
          <Fields spec={TERRAIN} path={["terrain", symbol]} {...editing} />
        </details>
      ))}
      <h2>Weapons</h2>
      {Object.entries(pack.weapons).map(([id, weapon]) => (
        <details key={id}>
          <summary>{weapon.name}</summary>
          <Fields spec={WEAPON} path={["weapons", id]} {...editing} />
        </details>
      ))}
      <h2>Weapon relationships</h2>
      {pack.interactions.map((rule, i) => (
        <details key={i}>
          <summary>
            {pack.weapons[rule.weapon]!.name} against {pack.weapons[rule.against]!.name}
          </summary>
          <Fields spec={INTERACTION} path={["interactions", i]} {...editing} />
        </details>
      ))}
    </>
  );
}
