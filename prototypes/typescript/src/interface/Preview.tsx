import { useMemo, useState } from "react";
import { attackable, canCommand, optionsAt, type Option } from "../play/options.ts";
import {
  commit,
  currentFaction,
  findUnit,
  livingUnits,
  reachableTiles,
  sameTile,
  startBattle,
  toBattleLog,
  type Action,
  type Battle,
  type BattleEvent,
  type Pack,
  type Tile,
} from "../simulation/index.ts";
import type { Art } from "./art.ts";
import { BoardView } from "./BoardView.tsx";
import type { Scene } from "./board.ts";
import { parseSeed, type EditorStore } from "./store.ts";
import { wordFor } from "../play/words.ts";

interface Props {
  readonly store: EditorStore;
  readonly art: Art;
  readonly pack: Pack;
  readonly seed: number;
}

/** A plain way to fight the edited pack. It works on its own battle and never touches the pack. */
export function Preview({ store, art, pack, seed: firstSeed }: Props) {
  const [battle, setBattle] = useState(() => startBattle(pack, firstSeed));
  const [seedText, setSeedText] = useState(String(firstSeed));
  const [selected, setSelected] = useState<string | null>(null);
  const [destination, setDestination] = useState<Tile | null>(null);

  const unit = selected === null ? undefined : findUnit(battle, selected);
  const commands = selected !== null && canCommand(battle, selected);
  const options = commands && destination ? optionsAt(battle, selected, destination) : [];
  const seed = parseSeed(seedText);

  function clear(): void {
    setSelected(null);
    setDestination(null);
  }
  function act(action: Action): void {
    setBattle(commit(battle, action).battle);
    clear();
  }
  function reset(): void {
    if (seed === null) return;
    setBattle(startBattle(pack, seed));
    store.set({ seed: String(seed) });
    clear();
  }
  function press(tile: Tile): void {
    if (unit && commands && reachableTiles(battle, unit).some((r) => sameTile(r.tile, tile))) {
      setDestination(tile);
      return;
    }
    setSelected(livingUnits(battle).find((u) => sameTile(u.tile, tile))?.base.id ?? null);
    setDestination(null);
  }
  function saveLog(): void {
    const text = `${JSON.stringify(toBattleLog(battle), null, 1)}\n`;
    void store.saveLog(`${pack.id}-seed-${battle.seed}.json`, text);
  }

  const scene = useMemo((): Scene => {
    const moving = unit && commands ? unit : null;
    return {
      pack,
      units: livingUnits(battle).map((u) => ({
        id: u.base.id,
        sprite: u.base.sprite,
        faction: u.base.faction,
        tile: u === moving && destination ? destination : u.tile,
        hp: u.hp,
        maxHp: u.base.hp,
        acted: u.acted,
      })),
      objectives: Object.values(pack.objectives).flatMap((o) => o.victory.map((r) => r.tile)),
      selected: destination ?? unit?.tile ?? null,
      reachable: moving && !destination ? reachableTiles(battle, moving).map((r) => r.tile) : [],
      targets: moving ? attackable(battle, moving.base.id, destination).map((h) => h.tile) : [],
      showHealth: true,
    };
  }, [battle, commands, destination, pack, unit]);

  return (
    <div className="preview">
      <BoardView
        scene={scene}
        art={art}
        description={`Battle preview of ${pack.name}`}
        onPress={press}
      />
      <aside className="inspector">
        <div className="panel">
          <header className="row">
            <h2 data-testid="turn">
              Turn {battle.turn}: {wordFor(currentFaction(battle).id)}
            </h2>
            <button onClick={() => store.stopPlaying()}>Return to editing</button>
          </header>
          {battle.result && (
            <p className="result" role="status">
              {wordFor(battle.result.alliance)}: {battle.result.outcome} (
              {wordFor(battle.result.reason).toLowerCase()})
            </p>
          )}
          <div className="row">
            <label>
              Seed{" "}
              <input
                className="number"
                value={seedText}
                aria-invalid={seed === null}
                onChange={(e) => setSeedText(e.target.value)}
              />
            </label>
            <button disabled={seed === null} onClick={reset}>
              Reset battle
            </button>
            <button onClick={saveLog}>Save log</button>
          </div>
          {seed === null && <p className="fault">The seed must be a whole number.</p>}

          <h3>{unit ? `${unit.base.name}: ${unit.hp} of ${unit.base.hp} HP` : "Orders"}</h3>
          <p className="quiet">{hint(battle, unit !== undefined, commands, destination !== null)}</p>
          <div className="orders">
            {options.map((option) => (
              <button key={JSON.stringify(option.action)} onClick={() => act(option.action)}>
                <strong>{nameOf(option)}</strong>
                {option.forecast?.map((strike, i) => (
                  <small key={i}>
                    {nameIn(pack, strike.striker)}: hit {strike.hitChance}%, damage {strike.damage},
                    critical {strike.critChance}%
                  </small>
                ))}
              </button>
            ))}
            {destination && <button onClick={clear}>Cancel move</button>}
          </div>
          <button
            className="primary"
            disabled={battle.result !== null}
            onClick={() => act({ do: "end_phase" })}
          >
            End turn
          </button>

          <h3>What happened, latest first</h3>
          <ol className="events" data-testid="events">
            {battle.log.map((event, i) => <li key={i}>{describe(pack, event)}</li>).reverse()}
          </ol>
        </div>
      </aside>
    </div>
  );
}

const nameIn = (pack: Pack, id: string): string => pack.units.find((u) => u.id === id)?.name ?? id;
const nameOf = ({ action, target }: Option): string =>
  target ? `Attack ${target.base.name}` : wordFor(action.do);

function hint(battle: Battle, unit: boolean, commands: boolean, moved: boolean): string {
  if (battle.result) return "The battle is over. Reset it or return to editing.";
  if (moved) return "Choose an action.";
  if (commands) return "Click a blue tile to move there, or the unit's own tile to stay.";
  return unit ? "This unit cannot act now." : "Click one of your units.";
}

function describe(pack: Pack, event: BattleEvent): string {
  const name = (id: string) => nameIn(pack, id);
  switch (event.event) {
    case "battle_start":
      return `Battle starts with seed ${event.seed}`;
    case "phase_start":
      return `Turn ${event.turn}: ${wordFor(event.faction)} phase`;
    case "phase_end":
      return `${wordFor(event.faction)} phase ends`;
    case "action": {
      const act = event.do === "seize" ? "seizes" : "waits";
      const what = event.target === null ? act : `attacks ${name(event.target)}`;
      const move = event.from.join() === event.to.join() ? "" : `moves to ${event.to.join()} and `;
      return `${name(event.unit)} ${move}${what}`;
    }
    case "strike": {
      const pair = `${event.hit ? "hits" : "misses"} ${name(event.defender)}`;
      const damage = ` for ${event.damage}${event.crit ? ", a critical" : ""}. ${event.hp_left} HP left`;
      return `${name(event.attacker)} ${pair}${event.hit ? damage : ""}`;
    }
    case "defeated":
      return `${name(event.unit)} falls`;
    case "seized":
      return `${name(event.unit)} holds ${event.tile.join()}`;
    case "battle_end":
      return `${wordFor(event.alliance)}: ${event.outcome}`;
  }
}
