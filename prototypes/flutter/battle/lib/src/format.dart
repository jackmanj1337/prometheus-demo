import 'pack.dart';
import 'pointer.dart';

/// What can be wrong with a pack.
enum ProblemCode {
  // These stop a pack from opening.
  unknownVersion('unknown_version', 'This pack version is not supported.'),
  unknownField('unknown_field', 'This field is not part of the format.'),
  missingField('missing_field', 'A required field is missing.'),
  wrongType('wrong_type', 'This value has the wrong type.'),
  unevenGrid('uneven_grid', 'Map rows must all have the same width.'),
  unknownReference('unknown_reference', 'This name or choice is not defined.'),
  duplicateId('duplicate_id', 'Another entry already uses this ID.'),

  // These open for editing but block play.
  missingObjective(
    'missing_objective',
    'The player has no way to win. Add a seize objective.',
    blocksOpening: false,
  ),
  noEligibleUnit(
    'no_eligible_unit',
    'No unit on this side can seize. Let one of its units seize.',
    blocksOpening: false,
  ),
  invalidObjectiveTile(
    'invalid_objective_tile',
    'This objective is on a wall or off the map.',
    blocksOpening: false,
  ),
  missingProtectedUnit(
    'missing_protected_unit',
    'The unit to protect is not in this pack.',
    blocksOpening: false,
  ),
  unitOutsideMap(
    'unit_outside_map',
    'This unit is off the map.',
    blocksOpening: false,
  ),
  unitOnWall('unit_on_wall', 'This unit is on a wall.', blocksOpening: false),
  overlappingUnits(
    'overlapping_units',
    'Another unit already stands here.',
    blocksOpening: false,
  );

  const ProblemCode(this.code, this.message, {this.blocksOpening = true});
  final String code;
  final String message;
  final bool blocksOpening;
}

/// One problem and where it is, such as `/units/3/tile`.
final class PackProblem {
  const PackProblem(this.code, this.at);
  final ProblemCode code;
  final String at;

  Json toJson() => {'code': code.code, 'at': at};

  @override
  String toString() =>
      '${code.message} (${code.code} at ${at.isEmpty ? '/' : at})';
}

/// The shape of one value in a pack. Reading, validation and the editor's
/// forms all use these definitions.
sealed class Shape {
  const Shape();
}

final class PlainText extends Shape {
  const PlainText();
}

final class Flag extends Shape {
  const Flag();
}

final class WholeNumber extends Shape {
  const WholeNumber({this.least, this.orNull = false});

  /// The lowest value the editor offers. The format sets no limits, so a pack
  /// with a lower value still opens.
  final int? least;
  final bool orNull;
}

/// A whole number and another, such as `[column, row]`.
final class NumberPair extends Shape {
  const NumberPair(this.first, this.second, {this.least});
  final String first;
  final String second;
  final int? least;
}

/// One of a fixed list of words.
final class Choice extends Shape {
  const Choice(this.options);
  final List<String> options;
}

enum ReferenceKind { weapon, faction, unit }

/// The name of something defined elsewhere in the pack.
final class Reference extends Shape {
  const Reference(this.kind);
  final ReferenceKind kind;

  /// A missing protected unit blocks play instead of opening.
  bool get neededToOpen => kind != ReferenceKind.unit;
}

/// An object with exactly these fields.
final class Fields extends Shape {
  const Fields(this.fields);
  final Map<String, Shape> fields;
}

/// An object whose `type` decides its other fields.
final class Tagged extends Shape {
  const Tagged(this.kinds);
  final Map<String, Fields> kinds;
}

final class ListOf extends Shape {
  const ListOf(this.item);
  final Shape item;
}

/// An object whose keys the author chooses.
final class Named extends Shape {
  const Named(this.item);
  final Shape item;
}

const _stat = WholeNumber(least: 0);
const _tile = NumberPair('Column', 'Row');

const unitShape = Fields({
  'id': PlainText(),
  'sprite': PlainText(),
  'name': PlainText(),
  'faction': Reference(ReferenceKind.faction),
  'tile': _tile,
  'hp': WholeNumber(least: 1),
  'str': _stat,
  'mag': _stat,
  'def': _stat,
  'res': _stat,
  'skl': _stat,
  'spd': _stat,
  'luk': _stat,
  'mov': _stat,
  'weapon': Reference(ReferenceKind.weapon),
  'can_seize': Flag(),
});

const packShape = Fields({
  'format_version': WholeNumber(),
  'id': PlainText(),
  'name': PlainText(),
  'pack_version': PlainText(),
  'status': PlainText(),
  'terrain': Named(
    Fields({
      'id': PlainText(),
      'cost': WholeNumber(least: 0, orNull: true),
      'defense': WholeNumber(),
      'dodge': WholeNumber(),
    }),
  ),
  'grid': ListOf(PlainText()),
  'weapons': Named(
    Fields({
      'name': PlainText(),
      'might': _stat,
      'hit': _stat,
      'crit': _stat,
      'weight': _stat,
      'range': NumberPair('From', 'To', least: 0),
      'attack': Choice(['str', 'mag']),
      'defense': Choice(['def', 'res']),
    }),
  ),
  'interactions': ListOf(
    Fields({
      'weapon': Reference(ReferenceKind.weapon),
      'against': Reference(ReferenceKind.weapon),
      'hit': WholeNumber(),
      'damage': WholeNumber(),
    }),
  ),
  'factions': ListOf(
    Fields({
      'id': PlainText(),
      'alliance': PlainText(),
      'controller': Choice(['person', 'ai']),
    }),
  ),
  'units': ListOf(unitShape),
  'objectives': Named(
    Fields({
      'victory': ListOf(
        Tagged({
          'seize': Fields({'type': PlainText(), 'tile': _tile}),
        }),
      ),
      'defeat': ListOf(
        Tagged({
          'protect': Fields({
            'type': PlainText(),
            'unit': Reference(ReferenceKind.unit),
          }),
          'turn_limit': Fields({
            'type': PlainText(),
            'turns': WholeNumber(least: 1),
          }),
        }),
      ),
    }),
  ),
});

/// The shape at [pointer] in [json], or null when the format has none there.
Shape? shapeAt(Object? json, String pointer) {
  Shape? shape = packShape;
  var at = '';
  for (final part in pointerParts(pointer)) {
    if (shape is Tagged) shape = shape.kinds[readAt(json, '$at/type')];
    shape = switch (shape) {
      Fields(:final fields) => fields[part],
      ListOf(:final item) || Named(:final item) => item,
      _ => null,
    };
    at = pointerTo(at, part);
  }
  return shape is Tagged ? shape.kinds[readAt(json, '$at/type')] : shape;
}

/// The names that [kind] can refer to, in pack order.
Iterable<String> namesOf(Json json, ReferenceKind kind) => switch (kind) {
  ReferenceKind.weapon => jsonObject(json['weapons']).keys,
  ReferenceKind.faction => _ids(json['factions']),
  ReferenceKind.unit => _ids(json['units']),
};

Iterable<String> _ids(Object? items) =>
    (items as List).map((item) => jsonObject(item)['id'] as String);

/// The first problem that stops [json] from opening, or null.
PackProblem? findFormatProblem(Object? json) {
  if (json is! Map) return const PackProblem(ProblemCode.wrongType, '');
  final version = json['format_version'];
  // `1.0 == 1` in Dart, so the type matters too.
  if (version is! int || version != 1) {
    return const PackProblem(ProblemCode.unknownVersion, '/format_version');
  }
  // Later checks rely on earlier ones, so the order matters.
  return _shapeProblems(json, packShape, '').firstOrNull ??
      _gridProblems(jsonObject(json)).firstOrNull ??
      _referenceProblems(jsonObject(json)).firstOrNull ??
      _duplicateProblems(jsonObject(json)).firstOrNull;
}

Iterable<PackProblem> _shapeProblems(
  Object? json,
  Shape shape,
  String at,
) sync* {
  final fits = switch (shape) {
    PlainText() || Choice() || Reference() => json is String,
    Flag() => json is bool,
    WholeNumber(:final orNull) => json is int || (orNull && json == null),
    NumberPair() => json is List && json.length == 2 && json.every(_isWhole),
    ListOf() => json is List,
    Fields() || Tagged() || Named() => json is Map,
  };
  if (!fits) {
    yield PackProblem(ProblemCode.wrongType, at);
    return;
  }
  switch (shape) {
    case Fields(:final fields):
      final object = jsonObject(json);
      for (final key in object.keys) {
        if (!fields.containsKey(key)) {
          yield PackProblem(ProblemCode.unknownField, pointerTo(at, key));
        }
      }
      for (final key in fields.keys) {
        if (!object.containsKey(key)) {
          yield PackProblem(ProblemCode.missingField, pointerTo(at, key));
        }
      }
      for (final MapEntry(:key, :value) in fields.entries) {
        yield* _shapeProblems(object[key], value, pointerTo(at, key));
      }
    case Tagged(:final kinds):
      final object = jsonObject(json);
      final type = object['type'];
      final fields = kinds[type];
      if (fields != null) {
        yield* _shapeProblems(json, fields, at);
      } else {
        yield PackProblem(switch (type) {
          String() => ProblemCode.unknownReference,
          null when !object.containsKey('type') => ProblemCode.missingField,
          _ => ProblemCode.wrongType,
        }, '$at/type');
      }
    case ListOf(:final item):
      for (final (index, value) in (json as List).indexed) {
        yield* _shapeProblems(value, item, pointerTo(at, index));
      }
    case Named(:final item):
      for (final MapEntry(:key, :value) in jsonObject(json).entries) {
        yield* _shapeProblems(value, item, pointerTo(at, key));
      }
    default:
  }
}

bool _isWhole(Object? value) => value is int;

Iterable<PackProblem> _gridProblems(Json json) sync* {
  final rows = [
    for (final row in json['grid'] as List) gridSymbols(row as String),
  ];
  if (rows.isEmpty) yield const PackProblem(ProblemCode.unevenGrid, '/grid');
  for (final (index, row) in rows.indexed) {
    if (row.isEmpty || row.length != rows.first.length) {
      yield PackProblem(ProblemCode.unevenGrid, '/grid/$index');
    }
  }
}

Iterable<PackProblem> _referenceProblems(Json json) sync* {
  final symbols = jsonObject(json['terrain']).keys.toSet();
  for (final (index, row) in (json['grid'] as List).indexed) {
    if (!symbols.containsAll(gridSymbols(row as String))) {
      yield PackProblem(ProblemCode.unknownReference, '/grid/$index');
    }
  }
  yield* _unknownNames(json, json, packShape, '');
  final alliances = {
    for (final faction in json['factions'] as List)
      jsonObject(faction)['alliance'],
  };
  for (final alliance in jsonObject(json['objectives']).keys) {
    if (!alliances.contains(alliance)) {
      yield PackProblem(
        ProblemCode.unknownReference,
        pointerTo('/objectives', alliance),
      );
    }
  }
}

Iterable<PackProblem> _unknownNames(
  Json pack,
  Object? json,
  Shape shape,
  String at,
) sync* {
  switch (shape) {
    case Choice(:final options) when !options.contains(json):
      yield PackProblem(ProblemCode.unknownReference, at);
    case Reference(:final kind, neededToOpen: true)
        when !namesOf(pack, kind).contains(json):
      yield PackProblem(ProblemCode.unknownReference, at);
    case Fields(:final fields):
      for (final MapEntry(:key, :value) in fields.entries) {
        final child = jsonObject(json)[key];
        yield* _unknownNames(pack, child, value, pointerTo(at, key));
      }
    case Tagged(:final kinds):
      final fields = kinds[jsonObject(json)['type']]!;
      yield* _unknownNames(pack, json, fields, at);
    case ListOf(:final item):
      for (final (index, value) in (json as List).indexed) {
        yield* _unknownNames(pack, value, item, pointerTo(at, index));
      }
    case Named(:final item):
      for (final MapEntry(:key, :value) in jsonObject(json).entries) {
        yield* _unknownNames(pack, value, item, pointerTo(at, key));
      }
    default:
  }
}

Iterable<PackProblem> _duplicateProblems(Json json) sync* {
  for (final (list, kind) in [
    ('factions', ReferenceKind.faction),
    ('units', ReferenceKind.unit),
  ]) {
    final seen = <String>{};
    for (final (index, id) in namesOf(json, kind).indexed) {
      if (!seen.add(id)) {
        yield PackProblem(ProblemCode.duplicateId, '/$list/$index/id');
      }
    }
  }
}
