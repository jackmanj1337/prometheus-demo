import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:prometheus_battle/battle.dart';

import 'playback.dart';

/// What the person can do next.
enum Stage {
  /// Watching events. Nothing can be commanded.
  watching,
  choosingUnit,
  choosingTile,

  /// The unit is shown at its new tile, and can still take the move back.
  choosingAction,

  /// The forecast for one target is open.
  forecast,
  over,
}

/// One battle being played, and what is chosen but not yet committed.
///
/// Mouse, touch and controller all act through this, so they can be mixed at
/// any time. It reads the pack and never changes it.
final class BattleSession extends ChangeNotifier {
  BattleSession(this.pack, {this._seed = 1, this.setup = const BattleSetup()}) {
    _start();
  }

  /// Returns to where [script] stops, by giving its commands again.
  ///
  /// Throws a [FormatException] when a command no longer fits [pack].
  BattleSession.resume(this.pack, BattleScript script)
    : _seed = script.seed,
      setup = script.setup {
    _start(script.commands);
  }

  final Pack pack;
  final BattleSetup setup;
  int _seed;
  late Battle _battle;
  late Playback _playback;
  BattleUnit? _selected;
  Tile? _destination;
  BattleUnit? _target;
  bool _isFast = false;
  List<Command> _commands = [];

  int get seed => _seed;
  Battle get battle => _battle;

  /// What the person has commanded so far. With the pack, the seed and the
  /// setup, it is enough to repeat the whole battle.
  List<Command> get commands => List.unmodifiable(_commands);
  Playback get playback => _playback;

  Stage get stage {
    if (_playback.isBusy) return Stage.watching;
    if (_battle.result != null) return Stage.over;
    if (_target != null) return Stage.forecast;
    if (_destination != null) return Stage.choosingAction;
    if (_selected != null) return Stage.choosingTile;
    return Stage.choosingUnit;
  }

  bool get isFast => _isFast;
  set isFast(bool value) {
    _isFast = value;
    _playback.isFast = value;
    notifyListeners();
  }

  BattleUnit? get selected => _selected;

  /// Where the selected unit would act, once chosen.
  Tile? get destination => _destination;

  /// The unit whose forecast is open.
  BattleUnit? get target => _target;

  Set<Tile> get reachable => switch (_selected) {
    final unit? => _battle.reachableTiles(unit),
    null => const {},
  };

  /// Units the selected unit could attack from its destination or, until one
  /// is chosen, from any tile it can reach.
  List<BattleUnit> get targets => switch ((_selected, _destination)) {
    (final unit?, final tile?) => _battle.targetsFrom(unit, tile),
    (final unit?, null) => () {
      final found = {
        for (final tile in _battle.reachableTiles(unit))
          ..._battle.targetsFrom(unit, tile),
      };
      return _battle.units.where(found.contains).toList();
    }(),
    _ => const [],
  };

  bool get canSeize => switch ((_selected, _destination)) {
    (final unit?, final tile?) => _battle.canSeizeAt(unit, tile),
    _ => false,
  };

  /// The exchange if the selected unit attacked [target] now.
  List<StrikeForecast> get forecast =>
      _battle.forecast(_selected!, _destination!, _target!);

  /// The person's units that can still act, in pack order.
  List<BattleUnit> get ready => [
    for (final unit in _battle.units)
      if (_isReady(unit)) unit,
  ];

  bool _isReady(BattleUnit unit) =>
      stage != Stage.over &&
      unit.isAlive &&
      !unit.hasActed &&
      unit.definition.faction == _battle.currentFaction.id;

  /// Chooses whatever [tile] means now: a unit, then a tile to act from, then
  /// a target. It never commits anything.
  void press(Tile tile) {
    if (stage case Stage.watching || Stage.over) return;
    final unit = _unitAt(tile);
    if (_destination != null && unit != null && targets.contains(unit)) {
      _target = unit;
    } else if (reachable.contains(tile)) {
      _destination = tile;
      _target = null;
    } else if (unit != null && _isReady(unit)) {
      _selected = unit;
      _destination = null;
      _target = null;
    } else {
      back();
      return;
    }
    notifyListeners();
  }

  /// Opens the forecast for [unit], which must be one of [targets].
  void aimAt(BattleUnit unit) {
    _target = unit;
    notifyListeners();
  }

  /// Takes back the last choice: the target, then the move, then the unit.
  void back() {
    if (_target != null) {
      _target = null;
    } else if (_destination != null) {
      _destination = null;
    } else {
      _selected = null;
    }
    notifyListeners();
  }

  /// Commits the move together with its action.
  void act(ActionKind kind) {
    final unit = _selected!;
    final destination = _destination!;
    final command = UnitCommand(
      unit.id,
      destination,
      kind,
      target: _target?.id,
    );
    final rejection = _battle.apply(command);
    assert(rejection == null, 'the menu offered an illegal action');
    if (rejection != null) return;
    _commands.add(command);
    _playback.unitNamed(unit.id)!.tile = destination;
    _showResult();
  }

  void endPhase() {
    if (_battle.apply(const EndPhase()) != null) return;
    _commands.add(const EndPhase());
    _showResult();
  }

  /// Starts again from the beginning.
  void restart(int seed) {
    _seed = seed;
    _playback.dispose();
    _start();
    notifyListeners();
  }

  /// The log in the form the headless runner writes.
  String get logText =>
      '${const JsonEncoder.withIndent('  ').convert(battleLog(_battle))}\n';

  @override
  void dispose() {
    _playback.dispose();
    super.dispose();
  }

  void _start([List<Command> commands = const []]) {
    _clear();
    _battle = Battle(pack, seed: _seed, setup: setup);
    _commands = [];
    for (final command in commands) {
      if (_battle.apply(command) case final rejection?) {
        throw FormatException('An action no longer fits: ${rejection.code}');
      }
      _commands.add(command);
    }
    _playback = Playback(_battle, setup: setup);
    if (commands.isNotEmpty) _playback.skip();
    _playback
      ..isFast = _isFast
      ..addListener(notifyListeners);
  }

  void _showResult() {
    _clear();
    _playback.play();
  }

  void _clear() {
    _selected = null;
    _destination = null;
    _target = null;
  }

  BattleUnit? _unitAt(Tile tile) {
    for (final unit in _battle.units) {
      if (unit.isAlive && unit.tile == tile) return unit;
    }
    return null;
  }
}
