import 'format.dart';
import 'pack.dart';
import 'pointer.dart';
import 'tile.dart';

/// The result of checking a pack.
final class PackCheck {
  const PackCheck._(this.problems, this.pack);

  /// The first problem found when the pack cannot open, otherwise every
  /// problem that blocks play.
  final List<PackProblem> problems;

  /// The pack, or null when it cannot open.
  final Pack? pack;

  bool get opens => pack != null;
  bool get isPlayable => opens && problems.isEmpty;

  Json toJson() => {
    'opens_for_editing': opens,
    'problems': [for (final problem in problems) problem.toJson()],
  };
}

/// Checks decoded pack JSON. Never throws and never changes [json].
PackCheck checkPack(Object? json) {
  final problem = findFormatProblem(json);
  if (problem != null) return PackCheck._(List.unmodifiable([problem]), null);
  final pack = Pack.fromJson(jsonObject(json));
  return PackCheck._(List.unmodifiable(_playProblems(pack)), pack);
}

Iterable<PackProblem> _playProblems(Pack pack) sync* {
  final alliances = {
    for (final faction in pack.factions)
      if (faction.controller == Controller.person) faction.alliance,
  };
  for (final alliance in alliances) {
    if (pack.objectives[alliance]?.victory.isEmpty ?? true) {
      yield PackProblem(
        ProblemCode.missingObjective,
        '${pointerTo('/objectives', alliance)}/victory',
      );
    }
  }

  final unitIds = {for (final unit in pack.units) unit.id};
  for (final MapEntry(key: alliance, value: rules) in pack.objectives.entries) {
    final at = pointerTo('/objectives', alliance);
    final eligible = pack.units.any(
      (unit) =>
          unit.canSeize && pack.faction(unit.faction).alliance == alliance,
    );
    for (final (index, rule) in rules.victory.indexed) {
      if (!eligible) {
        yield PackProblem(ProblemCode.noEligibleUnit, '$at/victory/$index');
      }
      if (!pack.isOpenTile(rule.tile)) {
        yield PackProblem(
          ProblemCode.invalidObjectiveTile,
          '$at/victory/$index/tile',
        );
      }
    }
    for (final (index, rule) in rules.defeat.indexed) {
      if (rule is ProtectRule && !unitIds.contains(rule.unit)) {
        yield PackProblem(
          ProblemCode.missingProtectedUnit,
          '$at/defeat/$index/unit',
        );
      }
    }
  }

  final taken = <Tile>{};
  for (final (index, unit) in pack.units.indexed) {
    final at = '/units/$index/tile';
    if (!pack.contains(unit.tile)) {
      yield PackProblem(ProblemCode.unitOutsideMap, at);
    } else if (!pack.isOpenTile(unit.tile)) {
      yield PackProblem(ProblemCode.unitOnWall, at);
    }
    if (!taken.add(unit.tile)) {
      yield PackProblem(ProblemCode.overlappingUnits, at);
    }
  }
}
