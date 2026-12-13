import 'dart:math';

import 'dice.dart';
import 'events.dart';
import 'pack.dart';
import 'tile.dart';

/// The Battle Speed lead that earns a follow-up.
const followUpLead = 5;

const _criticalMultiplier = 3;

/// A unit taking part in an exchange, at the tile it fights from.
typedef Combatant = ({UnitDefinition unit, Tile tile, int hp});

int battleSpeed(Pack pack, UnitDefinition unit) =>
    unit.speed - max(0, pack.weaponOf(unit).weight - unit.stat(Stat.str));

/// Whether the average of two rolls, rounded down, is below [chance].
bool rollsHit(int first, int second, int chance) =>
    (first + second) ~/ 2 < chance;

/// The displayed and executed odds for one blow.
final class StrikeForecast {
  const StrikeForecast._({
    required this.striker,
    required this.struck,
    required this.hitChance,
    required this.critChance,
    required this.damage,
  });

  /// Only the tile of the unit being struck matters, even for an attacker
  /// being countered.
  factory StrikeForecast(Pack pack, UnitDefinition striker, Combatant target) {
    final struck = target.unit;
    final weapon = pack.weaponOf(striker);
    final ground = pack.terrainAt(target.tile);
    var accuracy = 2 * striker.skill + striker.luck + weapon.hit;
    var power = striker.stat(weapon.attack) + weapon.might;
    for (final rule in pack.interactions) {
      if (rule.weapon == striker.weapon && rule.against == struck.weapon) {
        accuracy += rule.hit;
        power += rule.damage;
      }
    }
    final dodge = 2 * battleSpeed(pack, struck) + struck.luck + ground.dodge;
    final protection = struck.stat(weapon.defense) + ground.defense;
    final critical = striker.skill ~/ 2 + weapon.crit - struck.luck;
    return StrikeForecast._(
      striker: striker,
      struck: struck,
      hitChance: (accuracy - dodge).clamp(0, 100),
      critChance: critical.clamp(0, 100),
      damage: max(0, power - protection),
    );
  }

  final UnitDefinition striker;
  final UnitDefinition struck;
  final int hitChance;
  final int critChance;

  /// Damage from a normal hit. A critical triples it.
  final int damage;
}

/// The strikes an exchange will attempt, in order, fixed before any roll.
List<StrikeForecast> planExchange(
  Pack pack,
  Combatant attacker,
  Combatant defender,
) {
  final distance = attacker.tile.distanceTo(defender.tile);
  final lead =
      battleSpeed(pack, attacker.unit) - battleSpeed(pack, defender.unit);
  final attack = StrikeForecast(pack, attacker.unit, defender);
  final counter = pack.weaponOf(defender.unit).reaches(distance)
      ? StrikeForecast(pack, defender.unit, attacker)
      : null;
  return [
    attack,
    ?counter,
    if (lead >= followUpLead) attack,
    if (lead <= -followUpLead) ?counter,
  ];
}

/// Rolls the planned strikes, stopping when a unit falls.
List<BattleEvent> resolveExchange(
  Pack pack,
  Combatant attacker,
  Combatant defender,
  DrawSource draws,
) {
  final health = {attacker.unit.id: attacker.hp, defender.unit.id: defender.hp};
  final events = <BattleEvent>[];
  for (final plan in planExchange(pack, attacker, defender)) {
    final rolls = (draws.next(), draws.next());
    final hit = rollsHit(rolls.$1, rolls.$2, plan.hitChance);
    final critRoll = hit ? draws.next() : null;
    final crit = critRoll != null && critRoll < plan.critChance;
    final damage = hit ? plan.damage * (crit ? _criticalMultiplier : 1) : 0;
    final hpLeft = max(0, health[plan.struck.id]! - damage);
    health[plan.struck.id] = hpLeft;
    events.add(
      StrikeMade(
        attacker: plan.striker.id,
        defender: plan.struck.id,
        hitChance: plan.hitChance,
        hitRolls: rolls,
        hit: hit,
        critChance: plan.critChance,
        critRoll: critRoll,
        crit: crit,
        damage: damage,
        hpLeft: hpLeft,
      ),
    );
    if (hpLeft == 0) {
      events.add(UnitDefeated(plan.struck.id));
      break;
    }
  }
  return events;
}
