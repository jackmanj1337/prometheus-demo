import 'pack.dart';
import 'tile.dart';

enum ActionKind { attack, wait, seize }

enum Outcome { victory, defeat }

enum EndReason {
  seize('seize'),
  protect('protect'),
  turnLimit('turn_limit');

  const EndReason(this.code);
  final String code;
}

/// How a battle ended, from the point of view of [alliance].
final class BattleResult {
  const BattleResult(this.alliance, this.outcome, this.reason);

  final String alliance;
  final Outcome outcome;
  final EndReason reason;

  Json toJson() => {
    'alliance': alliance,
    'outcome': outcome.name,
    'reason': reason.code,
  };
}

/// One entry in the event log.
sealed class BattleEvent {
  const BattleEvent();
  Json toJson();
}

final class BattleStarted extends BattleEvent {
  const BattleStarted(this.seed, this.turn);
  final int seed;
  final int turn;

  @override
  Json toJson() => {'event': 'battle_start', 'seed': seed, 'turn': turn};
}

final class PhaseStarted extends BattleEvent {
  const PhaseStarted(this.turn, this.faction);
  final int turn;
  final String faction;

  @override
  Json toJson() => {'event': 'phase_start', 'turn': turn, 'faction': faction};
}

final class PhaseEnded extends BattleEvent {
  const PhaseEnded(this.turn, this.faction);
  final int turn;
  final String faction;

  @override
  Json toJson() => {'event': 'phase_end', 'turn': turn, 'faction': faction};
}

final class ActionTaken extends BattleEvent {
  const ActionTaken({
    required this.unit,
    required this.from,
    required this.to,
    required this.kind,
    this.target,
  });
  final String unit;
  final Tile from;
  final Tile to;
  final ActionKind kind;
  final String? target;

  @override
  Json toJson() => {
    'event': 'action',
    'unit': unit,
    'from': from.toJson(),
    'to': to.toJson(),
    'do': kind.name,
    'target': target,
  };
}

final class StrikeMade extends BattleEvent {
  const StrikeMade({
    required this.attacker,
    required this.defender,
    required this.hitChance,
    required this.hitRolls,
    required this.hit,
    required this.critChance,
    required this.critRoll,
    required this.crit,
    required this.damage,
    required this.hpLeft,
  });

  /// The unit striking, even on a counter.
  final String attacker;
  final String defender;
  final int hitChance;
  final (int, int) hitRolls;
  final bool hit;
  final int critChance;

  /// Null after a miss, when no critical value is drawn.
  final int? critRoll;
  final bool crit;

  /// After a critical, before limiting it to the health left.
  final int damage;
  final int hpLeft;

  @override
  Json toJson() => {
    'event': 'strike',
    'attacker': attacker,
    'defender': defender,
    'hit_chance': hitChance,
    'hit_rolls': [hitRolls.$1, hitRolls.$2],
    'hit': hit,
    'crit_chance': critChance,
    'crit_roll': critRoll,
    'crit': crit,
    'damage': damage,
    'hp_left': hpLeft,
  };
}

final class UnitDefeated extends BattleEvent {
  const UnitDefeated(this.unit);
  final String unit;

  @override
  Json toJson() => {'event': 'defeated', 'unit': unit};
}

final class TileSeized extends BattleEvent {
  const TileSeized(this.unit, this.tile);
  final String unit;
  final Tile tile;

  @override
  Json toJson() => {'event': 'seized', 'unit': unit, 'tile': tile.toJson()};
}

final class BattleEnded extends BattleEvent {
  const BattleEnded(this.turn, this.result);
  final int turn;
  final BattleResult result;

  @override
  Json toJson() => {'event': 'battle_end', 'turn': turn, ...result.toJson()};
}
