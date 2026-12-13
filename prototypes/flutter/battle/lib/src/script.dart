import 'battle.dart';
import 'events.dart';
import 'pack.dart';
import 'tile.dart';

/// A seed, a starting state and a person's commands.
final class BattleScript {
  const BattleScript({
    required this.id,
    required this.seed,
    this.setup = const BattleSetup(),
    this.commands = const [],
  });

  BattleScript.fromJson(Json json)
    : id = json['id'] as String,
      seed = json['seed'] as int,
      setup = _setup(json['setup']),
      commands = [
        for (final item in json['actions'] as List) _command(jsonObject(item)),
      ];

  final String id;
  final int seed;
  final BattleSetup setup;
  final List<Command> commands;

  Json toJson() => {
    'id': id,
    'seed': seed,
    'setup': {
      'turn': setup.turn,
      'remove': [...setup.removed],
      'units': {
        for (final MapEntry(key: unit, value: changes) in setup.units.entries)
          unit: {
            'tile': ?changes.tile?.toJson(),
            'hp': ?changes.hp,
            'mov': ?changes.movement,
          },
      },
    },
    'actions': [
      for (final command in commands)
        switch (command) {
          EndPhase() => {'do': 'end_phase'},
          UnitCommand(:final unit, :final to, :final kind, :final target) => {
            'unit': unit,
            'to': to.toJson(),
            'do': kind.name,
            'target': ?target,
          },
        },
    ],
  };

  static BattleSetup _setup(Object? json) {
    if (json == null) return const BattleSetup();
    final setup = jsonObject(json);
    return BattleSetup(
      turn: setup['turn'] as int? ?? 1,
      removed: {...(setup['remove'] as List? ?? const []).cast<String>()},
      units: {
        for (final MapEntry(:key, :value) in jsonObject(
          setup['units'] ?? const <String, Object?>{},
        ).entries)
          key: _unitSetup(jsonObject(value)),
      },
    );
  }

  static UnitSetup _unitSetup(Json json) => (
    tile: json['tile'] == null ? null : tileFromJson(json['tile']),
    hp: json['hp'] as int?,
    movement: json['mov'] as int?,
  );

  static Command _command(Json json) {
    if (json['do'] == 'end_phase') return const EndPhase();
    return UnitCommand(
      json['unit'] as String,
      tileFromJson(json['to']),
      ActionKind.values.byName(json['do'] as String),
      target: json['target'] as String?,
    );
  }
}

/// Runs [script] and returns its output in the shared log form.
Json runScript(Pack pack, BattleScript script) {
  final battle = Battle(pack, seed: script.seed, setup: script.setup);
  final rejected = <Json>[];
  for (final (index, command) in script.commands.indexed) {
    final reason = battle.apply(command);
    if (reason != null) {
      rejected.add({'action': index, 'reason': reason.code});
    }
  }
  return battleLog(battle, rejected: rejected);
}

/// The saved log form shared by the runner and both apps.
Json battleLog(Battle battle, {List<Json> rejected = const []}) => {
  'rejected': rejected,
  'result': battle.result?.toJson(),
  'log': [for (final event in battle.events) event.toJson()],
};
