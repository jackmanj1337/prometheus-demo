import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:prometheus_battle/battle.dart';

import 'words.dart';

/// A unit as the player sees it, which can lag behind the simulation.
final class ShownUnit {
  ShownUnit._(this.unit, this.tile, this.health);

  final BattleUnit unit;
  Tile tile;
  int health;
  bool isSpent = false;

  UnitDefinition get definition => unit.definition;
  bool get isStanding => health > 0;
}

enum CueKind { hit, critical, miss, defeated, seized }

/// What just happened on one tile.
typedef Cue = ({Tile tile, String text, CueKind kind});

/// Shows events one at a time after the simulation has already decided them.
///
/// It changes only what is shown, so its speed or skipping it cannot change a
/// result.
final class Playback extends ChangeNotifier {
  Playback(this.battle, {BattleSetup setup = const BattleSetup()})
    : units = [
        for (final unit in battle.units)
          ShownUnit._(
            unit,
            setup.units[unit.id]?.tile ?? unit.definition.tile,
            setup.units[unit.id]?.hp ?? unit.definition.hp,
          ),
      ],
      _turn = setup.turn,
      _faction = battle.pack.factions.first {
    // There is nothing to watch before a person's first phase.
    if (battle.currentFaction == _faction && battle.result == null) {
      skip();
    } else {
      play();
    }
  }

  final Battle battle;

  /// Every unit that started, in pack order, including the fallen.
  final List<ShownUnit> units;

  /// Shortens every pause. It never changes what is shown.
  bool isFast = false;

  int _turn;
  Faction _faction;
  int _shown = 0;
  Timer? _timer;
  ActionTaken? _action;
  List<Tile> _route = const [];
  Cue? _cue;
  String? _banner;
  String _caption = '';

  int get turn => _turn;
  Faction get faction => _faction;

  /// Events the player has seen, oldest first.
  List<BattleEvent> get seen => battle.events.sublist(0, _shown);

  /// Whether something has yet to be shown.
  bool get isBusy => _timer != null;

  /// The unit acting now.
  ShownUnit? get actor => unitNamed(_action?.unit);

  /// The unit being attacked now.
  ShownUnit? get target => unitNamed(_action?.target);
  Cue? get cue => _cue;

  /// Announces a phase, briefly.
  String? get banner => _banner;

  /// The current event in words.
  String get caption => _caption;

  ShownUnit? unitNamed(String? id) {
    for (final unit in units) {
      if (unit.unit.id == id) return unit;
    }
    return null;
  }

  ShownUnit? unitAt(Tile tile) {
    for (final unit in units) {
      if (unit.isStanding && unit.tile == tile) return unit;
    }
    return null;
  }

  /// Shows new events at a pace a person can follow.
  void play() {
    if (_timer != null) return;
    _step();
    notifyListeners();
  }

  /// Shows everything at once.
  void skip() {
    _timer?.cancel();
    _timer = null;
    while (_advance() != null) {}
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _step() {
    int? pause;
    do {
      pause = _advance();
    } while (pause == 0);
    _timer = pause == null
        ? null
        : Timer(Duration(milliseconds: pause ~/ (isFast ? 3 : 1)), () {
            _step();
            notifyListeners();
          });
  }

  /// Shows the next thing. Returns how many milliseconds it should stay, or
  /// null when there is nothing left. 0 means it needs no time of its own.
  int? _advance() {
    _cue = null;
    _banner = null;
    if (_route.isNotEmpty) {
      final [next, ...rest] = _route;
      actor!.tile = next;
      _route = rest;
      return rest.isEmpty ? 450 : 130;
    }
    if (_shown == battle.events.length) {
      _finishAction();
      _caption = '';
      assert(_matchesBattle(), 'the board no longer shows the battle');
      return null;
    }
    final event = battle.events[_shown++];
    if (event is! StrikeMade &&
        event is! UnitDefeated &&
        event is! TileSeized) {
      _finishAction();
    }
    _caption = describeEvent(battle.pack, event);
    switch (event) {
      case BattleStarted():
        return 0;
      case PhaseStarted():
        _turn = event.turn;
        _faction = battle.pack.faction(event.faction);
        for (final unit in units) {
          unit.isSpent = false;
        }
        _banner = phaseName(_faction);
        _caption = _banner!;
        return 900;
      case PhaseEnded():
        return 0;
      case ActionTaken():
        return _showAction(event);
      case StrikeMade():
        final struck = unitNamed(event.defender)!..health = event.hpLeft;
        _cue = (
          tile: struck.tile,
          text: strikeResult(event),
          kind: !event.hit
              ? CueKind.miss
              : event.crit
              ? CueKind.critical
              : CueKind.hit,
        );
        return 1100;
      case UnitDefeated():
        _cue = (
          tile: unitNamed(event.unit)!.tile,
          text: 'Defeated',
          kind: CueKind.defeated,
        );
        return 1000;
      case TileSeized():
        _cue = (tile: event.tile, text: 'Seized', kind: CueKind.seized);
        return 1000;
      case BattleEnded():
        _turn = event.turn;
        return 0;
    }
  }

  int _showAction(ActionTaken event) {
    _action = event;
    final unit = actor!;
    // A person's move was already shown while they chose what to do.
    if (unit.tile == event.to) {
      return battle.pack.faction(unit.definition.faction).controller ==
              Controller.ai
          ? 900
          : 0;
    }
    bool isHostile(Tile tile) => switch (unitAt(tile)) {
      final other? => other.unit.alliance != unit.unit.alliance,
      null => false,
    };
    _route = cheapestRoute(
      battle.pack,
      unit.tile,
      event.to,
      blocked: isHostile,
    );
    return 600;
  }

  void _finishAction() {
    actor?.isSpent = true;
    _action = null;
  }

  bool _matchesBattle() =>
      _turn == battle.turn &&
      units.every(
        (shown) =>
            shown.health == shown.unit.hp &&
            (!shown.isStanding ||
                shown.tile == shown.unit.tile &&
                    shown.isSpent == shown.unit.hasActed),
      );
}
