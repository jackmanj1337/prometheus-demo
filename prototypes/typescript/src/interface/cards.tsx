import type { Option } from "../play/options.ts";
import { wordFor } from "../play/words.ts";
import { sameTile, terrainAt, type BattleUnit, type Pack, type Tile } from "../simulation/index.ts";
import type { Art } from "./art.ts";

interface TeamProps {
  readonly art: Art;
  readonly faction: string;
  readonly suffix?: string;
}

/** A team's name beside the colour of its rings. */
export function Team({ art, faction, suffix = "" }: TeamProps) {
  return (
    <span className="team">
      <i style={{ background: art.ring(faction) ?? "#ff2bd6" }} />
      {wordFor(faction)}
      {suffix}
    </span>
  );
}

const STATS = ["str", "mag", "def", "res", "skl", "spd", "luk"] as const;

interface UnitProps {
  readonly pack: Pack;
  readonly art: Art;
  readonly unit: BattleUnit;
}

export function UnitCard({ pack, art, unit: { base, hp, mov, acted } }: UnitProps) {
  const weapon = pack.weapons[base.weapon]!;
  const [near, far] = weapon.range;
  return (
    <div className="card unit" data-testid="unit">
      <div className="row">
        <strong>{base.name}</strong>
        <Team art={art} faction={base.faction} suffix={acted ? ", has acted" : ""} />
      </div>
      <p>
        <b>
          HP {hp} of {base.hp}
        </b>{" "}
        · Moves {mov}
      </p>
      <p>
        {weapon.name} · Range {near === far ? near : `${near} to ${far}`} · Might {weapon.might}
      </p>
      <dl className="stats">
        {STATS.map((name) => (
          <div key={name}>
            <dt title={wordFor(name)}>{name.toUpperCase()}</dt>
            <dd>{base[name]}</dd>
          </div>
        ))}
      </dl>
    </div>
  );
}

const signed = (value: number) => (value < 0 ? String(value) : `+${value}`);

export function Ground({ pack, tile }: { readonly pack: Pack; readonly tile: Tile }) {
  const terrain = terrainAt(pack, tile);
  if (!terrain) return null;
  const { id, cost, dodge, defense } = terrain;
  const bonus = dodge || defense ? ` · Dodge ${signed(dodge)} · Defence ${signed(defense)}` : "";
  const isObjective = Object.values(pack.objectives).some((o) =>
    o.victory.some((rule) => sameTile(rule.tile, tile)),
  );
  return (
    <p className="ground">
      <b>{wordFor(id)}</b> at {tile.join()} · {cost === null ? "Cannot be entered" : `Cost ${cost}`}
      {bonus}
      {isObjective && " · Objective"}
    </p>
  );
}

interface ForecastProps {
  readonly pack: Pack;
  readonly art: Art;
  readonly attacker: BattleUnit;
  readonly option: Option;
}

/** Both sides of an attack. The numbers are the same list the battle will carry out. */
export function ForecastTable({ pack, art, attacker, option }: ForecastProps) {
  const strikes = option.forecast!;
  const sides = [attacker, option.target!].map((unit) => {
    const own = strikes.filter((s) => s.striker === unit.base.id);
    return { unit, odds: own[0], times: own.length };
  });
  const row = (name: string, value: (side: (typeof sides)[number]) => string) => (
    <tr>
      <th scope="row">{name}</th>
      {sides.map((side) => (
        <td key={side.unit.base.id}>{value(side)}</td>
      ))}
    </tr>
  );
  const nameOf = (id: string) => pack.units.find((u) => u.id === id)!.name;
  return (
    <div className="card forecast" data-testid="forecast">
      <table>
        <thead>
          <tr>
            <td />
            {sides.map(({ unit }) => (
              <th key={unit.base.id} scope="col">
                {unit.base.name}
                <br />
                <Team art={art} faction={unit.base.faction} />
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {row("HP", ({ unit }) => String(unit.hp))}
          {row("Damage", ({ odds, times }) =>
            odds ? `${odds.damage}${times > 1 ? ` × ${times}` : ""}` : "No counter",
          )}
          {row("Hit", ({ odds }) => (odds ? `${odds.hitChance}%` : "–"))}
          {row("Critical", ({ odds }) => (odds ? `${odds.critChance}%` : "–"))}
        </tbody>
      </table>
      <p className="quiet">Order: {strikes.map((s) => nameOf(s.striker)).join(", then ")}</p>
    </div>
  );
}
