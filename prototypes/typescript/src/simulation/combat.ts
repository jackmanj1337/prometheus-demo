import type { Dice } from "./dice.ts";
import { gridDistance, terrainAt } from "./map.ts";
import type { BattleUnit, Pack, Tile, Weapon } from "./types.ts";

const FOLLOW_UP_LEAD = 5;
const CRITICAL_MULTIPLIER = 3;

/** One side of an exchange: a unit, and the tile it fights from. */
export interface Fighter {
  readonly unit: BattleUnit;
  readonly tile: Tile;
}

export interface Odds {
  readonly hitChance: number;
  readonly critChance: number;
  /** Damage of an ordinary hit, before any critical. */
  readonly damage: number;
}

export interface PlannedStrike extends Odds {
  readonly kind: "attack" | "counter" | "follow_up";
  readonly striker: string;
  readonly struck: string;
}

const percent = (value: number): number => Math.min(100, Math.max(0, value));

export function weaponOf(pack: Pack, unit: BattleUnit): Weapon {
  const weapon = pack.weapons[unit.base.weapon];
  if (!weapon) throw new Error(`Unknown weapon: ${unit.base.weapon}`);
  return weapon;
}

export const battleSpeed = (pack: Pack, unit: BattleUnit): number =>
  unit.base.spd - Math.max(0, weaponOf(pack, unit).weight - unit.base.str);

export function inRange(pack: Pack, unit: BattleUnit, from: Tile, target: Tile): boolean {
  const [min, max] = weaponOf(pack, unit).range;
  const distance = gridDistance(from, target);
  return distance >= min && distance <= max;
}

/** Only the struck unit's terrain matters, whoever started the exchange. */
export function strikeOdds(pack: Pack, striker: Fighter, struck: Fighter): Odds {
  const weapon = weaponOf(pack, striker.unit);
  const terrain = terrainAt(pack, struck.tile);
  const bonuses = pack.interactions.filter(
    (i) => i.weapon === striker.unit.base.weapon && i.against === struck.unit.base.weapon,
  );
  const hitBonus = bonuses.reduce((sum, i) => sum + i.hit, 0);
  const damageBonus = bonuses.reduce((sum, i) => sum + i.damage, 0);

  const from = striker.unit.base;
  const to = struck.unit.base;
  const accuracy = 2 * from.skl + from.luk + weapon.hit + hitBonus;
  const dodge = 2 * battleSpeed(pack, struck.unit) + to.luk + (terrain?.dodge ?? 0);
  const power = from[weapon.attack] + weapon.might + damageBonus;
  const protection = to[weapon.defense] + (terrain?.defense ?? 0);
  return {
    hitChance: percent(accuracy - dodge),
    critChance: percent(Math.floor(from.skl / 2) + weapon.crit - to.luk),
    damage: Math.max(0, power - protection),
  };
}

/**
 * Every strike of an exchange if nobody falls. This is both the forecast shown
 * to a player and the list the battle then carries out.
 */
export function planExchange(pack: Pack, attacker: Fighter, defender: Fighter): PlannedStrike[] {
  const strike = (kind: PlannedStrike["kind"], by: Fighter, at: Fighter): PlannedStrike => ({
    kind,
    striker: by.unit.base.id,
    struck: at.unit.base.id,
    ...strikeOdds(pack, by, at),
  });
  const defenderReaches = inRange(pack, defender.unit, defender.tile, attacker.tile);
  const lead = battleSpeed(pack, attacker.unit) - battleSpeed(pack, defender.unit);

  const strikes = [strike("attack", attacker, defender)];
  if (defenderReaches) strikes.push(strike("counter", defender, attacker));
  if (lead >= FOLLOW_UP_LEAD) strikes.push(strike("follow_up", attacker, defender));
  else if (-lead >= FOLLOW_UP_LEAD && defenderReaches)
    strikes.push(strike("follow_up", defender, attacker));
  return strikes;
}

export interface StrikeRoll {
  readonly hitRolls: readonly [number, number];
  readonly hit: boolean;
  readonly critRoll: number | null;
  readonly crit: boolean;
  readonly damage: number;
}

export function rollStrike(odds: Odds, dice: Dice): StrikeRoll {
  const hitRolls = [dice(), dice()] as const;
  const hit = Math.floor((hitRolls[0] + hitRolls[1]) / 2) < odds.hitChance;
  const critRoll = hit ? dice() : null;
  const crit = critRoll !== null && critRoll < odds.critChance;
  const damage = hit ? odds.damage * (crit ? CRITICAL_MULTIPLIER : 1) : 0;
  return { hitRolls, hit, critRoll, crit, damage };
}
