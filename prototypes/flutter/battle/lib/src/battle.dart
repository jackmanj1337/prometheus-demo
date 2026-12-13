import 'ai.dart';
import 'combat.dart';
import 'dice.dart';
import 'events.dart';
import 'movement.dart';
import 'pack.dart';
import 'tile.dart';

/// Why a command was refused.
enum Rejection {
  battleOver('battle_over'),
  notYourUnit('not_your_unit'),
  alreadyActed('already_acted'),
  cannotReach('cannot_reach'),
  invalidTarget('invalid_target'),
  cannotSeize('cannot_seize');

  const Rejection(this.code);
  final String code;
}

sealed class Command {
  const Command();
}

final class EndPhase extends Command {
  const EndPhase();
}

/// Move [unit] to a tile and act there, as one committed action.
final class UnitCommand extends Command {
  const UnitCommand(this.unit, this.to, this.kind, {this.target});
  final String unit;
  final Tile to;
  final ActionKind kind;

  /// Only used when attacking.
  final String? target;
}

/// Changes to the starting state, for tests and playtests.
final class BattleSetup {
  const BattleSetup({
    this.turn = 1,
    this.removed = const {},
    this.units = const {},
  });

  final int turn;
  final Set<String> removed;
  final Map<String, UnitSetup> units;
}

typedef UnitSetup = ({Tile? tile, int? hp, int? movement});

/// A unit's state within one battle. Only [Battle] can change it.
final class BattleUnit {
  BattleUnit._(this.definition, this.alliance, UnitSetup? setup)
    : _tile = setup?.tile ?? definition.tile,
      _hp = setup?.hp ?? definition.hp,
      movement = setup?.movement ?? definition.movement;

  final UnitDefinition definition;
  final String alliance;
  final int movement;

  Tile _tile;
  int _hp;
  bool _acted = false;

  String get id => definition.id;
  Tile get tile => _tile;
  int get hp => _hp;
  bool get isAlive => _hp > 0;

  /// Whether the unit has used its action this phase.
  bool get hasActed => _acted;
}

/// One running battle, and the only place battle state changes.
///
/// AI phases run inside [apply], or inside the constructor when an AI faction
/// is listed first, so control always returns in a person's phase or at the
/// end. The pack itself is never changed.
final class Battle {
  Battle(
    this.pack, {
    required int seed,
    BattleSetup setup = const BattleSetup(),
  }) : units = _startingUnits(pack, setup),
       _dice = Dice(seed),
       _turn = setup.turn {
    final refusal = refusalFor(pack);
    if (refusal != null) throw FormatException(refusal);
    _events.add(BattleStarted(seed, _turn));
    _startPhase();
    _runAiPhases();
  }

  /// Why [pack] cannot start a battle, or null. Validation has no code for
  /// these, but starting anyway could run for ever.
  static String? refusalFor(Pack pack) {
    if (!pack.factions.any((f) => f.controller == Controller.person)) {
      return 'A battle needs a person-controlled faction.';
    }
    if (pack.terrain.values.any((terrain) => (terrain.cost ?? 0) < 0)) {
      return 'Terrain cannot have a negative cost.';
    }
    return null;
  }

  final Pack pack;

  /// Every unit that started, in pack order, including the fallen.
  final List<BattleUnit> units;

  final Dice _dice;
  final List<BattleEvent> _events = [];
  final Set<({String alliance, Tile tile})> _seized = {};
  int _turn;
  int _factionIndex = 0;
  BattleResult? _result;

  int get turn => _turn;
  Faction get currentFaction => pack.factions[_factionIndex];
  BattleResult? get result => _result;
  List<BattleEvent> get events => List.unmodifiable(_events);

  static List<BattleUnit> _startingUnits(Pack pack, BattleSetup setup) {
    final known = {for (final unit in pack.units) unit.id};
    for (final id in setup.removed.followedBy(setup.units.keys)) {
      if (!known.contains(id)) {
        throw FormatException('Setup names an unknown unit: $id');
      }
    }
    return List.unmodifiable([
      for (final unit in pack.units)
        if (!setup.removed.contains(unit.id))
          BattleUnit._(
            unit,
            pack.faction(unit.faction).alliance,
            setup.units[unit.id],
          ),
    ]);
  }

  BattleUnit? livingUnit(String? id) {
    for (final unit in units) {
      if (unit.id == id && unit.isAlive) return unit;
    }
    return null;
  }

  List<BattleUnit> hostilesOf(BattleUnit unit) => [
    for (final other in units)
      if (other.isAlive && other.alliance != unit.alliance) other,
  ];

  /// Tiles where [unit] could stop, including its own.
  Set<Tile> reachableTiles(BattleUnit unit) {
    final occupants = {
      for (final other in units)
        if (other.isAlive && other.id != unit.id) other.tile: other.alliance,
    };
    final costs = movementCosts(
      pack,
      unit.tile,
      limit: unit.movement,
      blocked: (tile) =>
          occupants.containsKey(tile) && occupants[tile] != unit.alliance,
    );
    return {
      for (final tile in costs.keys)
        if (tile == unit.tile || !occupants.containsKey(tile)) tile,
    };
  }

  /// Hostiles that [unit] could attack from [tile], in pack order.
  List<BattleUnit> targetsFrom(BattleUnit unit, Tile tile) {
    final weapon = pack.weaponOf(unit.definition);
    return [
      for (final other in hostilesOf(unit))
        if (weapon.reaches(tile.distanceTo(other.tile))) other,
    ];
  }

  /// Whether [unit] could seize while standing on [tile].
  bool canSeizeAt(BattleUnit unit, Tile tile) =>
      unit.definition.canSeize &&
      !_seized.contains((alliance: unit.alliance, tile: tile)) &&
      (pack.objectives[unit.alliance]?.victory.any((r) => r.tile == tile) ??
          false);

  /// The strikes that would follow if [unit] attacked [target] from [from].
  List<StrikeForecast> forecast(
    BattleUnit unit,
    Tile from,
    BattleUnit target,
  ) => planExchange(
    pack,
    _combatant(unit, from),
    _combatant(target, target.tile),
  );

  /// The reason [command] is illegal now, or null when it is legal.
  Rejection? check(Command command) {
    if (_result != null) return Rejection.battleOver;
    if (command is! UnitCommand) return null;
    final unit = livingUnit(command.unit);
    if (unit == null || unit.definition.faction != currentFaction.id) {
      return Rejection.notYourUnit;
    }
    if (unit.hasActed) return Rejection.alreadyActed;
    if (!reachableTiles(unit).contains(command.to)) {
      return Rejection.cannotReach;
    }
    switch (command.kind) {
      case ActionKind.attack:
        final targets = targetsFrom(unit, command.to);
        final legal = targets.any((target) => target.id == command.target);
        return legal ? null : Rejection.invalidTarget;
      case ActionKind.seize:
        return canSeizeAt(unit, command.to) ? null : Rejection.cannotSeize;
      case ActionKind.wait:
        return null;
    }
  }

  /// Commits [command], then runs any AI phases that follow.
  ///
  /// An illegal command changes nothing and returns the reason.
  Rejection? apply(Command command) {
    final rejection = check(command);
    if (rejection != null) return rejection;
    switch (command) {
      case EndPhase():
        _endPhase();
        _runAiPhases();
      case UnitCommand():
        _commit(command);
    }
    return null;
  }

  /// Carries out a legal command from either controller.
  void _commit(UnitCommand command) {
    final unit = livingUnit(command.unit)!;
    final from = unit.tile;
    final UnitCommand(:to, :kind) = command;
    final target = kind == ActionKind.attack
        ? livingUnit(command.target)!
        : null;
    final record = [
      unit.id,
      from.recordText,
      to.recordText,
      kind.name,
      target?.id ?? '-',
    ].join('|');
    _events.add(
      ActionTaken(
        unit: unit.id,
        from: from,
        to: to,
        kind: kind,
        target: target?.id,
      ),
    );
    unit._tile = to;
    unit._acted = true;
    if (target != null) {
      final exchange = resolveExchange(
        pack,
        _combatant(unit, to),
        _combatant(target, target.tile),
        _dice.drawsFor(record),
      );
      for (final strike in exchange.whereType<StrikeMade>()) {
        (strike.defender == unit.id ? unit : target)._hp = strike.hpLeft;
      }
      _events.addAll(exchange);
    } else if (kind == ActionKind.seize) {
      _seized.add((alliance: unit.alliance, tile: to));
      _events.add(TileSeized(unit.id, to));
    }
    _dice.commit(record);
    if (kind != ActionKind.wait) _checkObjectives();
  }

  static Combatant _combatant(BattleUnit unit, Tile tile) =>
      (unit: unit.definition, tile: tile, hp: unit.hp);

  void _startPhase() {
    for (final unit in units) {
      unit._acted = false;
    }
    _events.add(PhaseStarted(_turn, currentFaction.id));
  }

  void _endPhase() {
    _events.add(PhaseEnded(_turn, currentFaction.id));
    _dice.commit('end_phase|${currentFaction.id}');
    _factionIndex = (_factionIndex + 1) % pack.factions.length;
    if (_factionIndex == 0) _turn++;
    _checkObjectives();
    if (_result == null) _startPhase();
  }

  void _runAiPhases() {
    while (_result == null && currentFaction.controller == Controller.ai) {
      for (final unit in units) {
        if (!unit.isAlive || unit.definition.faction != currentFaction.id) {
          continue;
        }
        _commit(chooseAiAction(this, unit));
        if (_result != null) return;
      }
      _endPhase();
    }
  }

  void _checkObjectives() {
    final result = _findDefeat() ?? _findVictory();
    if (result == null) return;
    _result = result;
    _events.add(BattleEnded(_turn, result));
  }

  BattleResult? _findDefeat() {
    for (final MapEntry(key: alliance, value: rules)
        in pack.objectives.entries) {
      for (final rule in rules.defeat) {
        final reason = switch (rule) {
          ProtectRule(:final unit) when livingUnit(unit) == null =>
            EndReason.protect,
          TurnLimitRule(:final turns) when _turn > turns => EndReason.turnLimit,
          _ => null,
        };
        if (reason != null) {
          return BattleResult(alliance, Outcome.defeat, reason);
        }
      }
    }
    return null;
  }

  BattleResult? _findVictory() {
    for (final MapEntry(key: alliance, value: rules)
        in pack.objectives.entries) {
      final met = rules.victory.every(
        (rule) => _seized.contains((alliance: alliance, tile: rule.tile)),
      );
      if (met && rules.victory.isNotEmpty) {
        return BattleResult(alliance, Outcome.victory, EndReason.seize);
      }
    }
    return null;
  }
}
