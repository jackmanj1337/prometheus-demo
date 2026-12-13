import 'package:prometheus_battle/battle.dart';

/// Authoring changes. Each returns a changed copy and leaves the pack it was
/// given alone.

Json paintTerrain(Json pack, Tile tile, String symbol) {
  final at = '/grid/${tile.row}';
  final row = gridSymbols(readAt(pack, at)! as String);
  return writeAt(pack, at, ([...row]..[tile.column] = symbol).join());
}

/// Moves whatever has its `tile` inside [at], such as a unit or a seize rule.
Json moveTo(Json pack, String at, Tile tile) =>
    writeAt(pack, '$at/tile', tile.toJson());

/// Adds a unit like the one at [like], with its own ID and name.
Json addUnitLike(Json pack, int like, Tile tile) {
  final units = pack['units']! as List<Object?>;
  final original = jsonObject(units[like]);
  final (id, number) = _freeId(pack, original['id']! as String);
  final name = (original['name']! as String).replaceFirst(_numbered, '');
  return {
    ...pack,
    'units': [
      ...units,
      {...original, 'id': id, 'name': '$name $number', 'tile': tile.toJson()},
    ],
  };
}

/// Adds a plain unit, for a pack that has none to copy.
///
/// Returns null when the pack has no faction or no weapon to give it.
Json? addFirstUnit(Json pack, Tile tile, {required String sprite}) {
  final faction = namesOf(pack, ReferenceKind.faction).firstOrNull;
  final weapon = namesOf(pack, ReferenceKind.weapon).firstOrNull;
  if (faction == null || weapon == null) return null;
  return {
    ...pack,
    'units': [
      ...pack['units']! as List<Object?>,
      {
        for (final MapEntry(:key, :value) in unitShape.fields.entries)
          key: switch (key) {
            'id' => 'unit',
            'name' => 'Unit',
            'sprite' => sprite,
            'faction' => faction,
            'weapon' => weapon,
            'tile' => tile.toJson(),
            'can_seize' => false,
            _ => (value as WholeNumber).least ?? 0,
          },
      },
    ],
  };
}

final _numbered = RegExp(r'[ _]\d+$');

(String, int) _freeId(Json pack, String id) {
  final taken = namesOf(pack, ReferenceKind.unit).toSet();
  final base = id.replaceFirst(_numbered, '');
  var number = 2;
  while (taken.contains('${base}_$number')) {
    number++;
  }
  return ('${base}_$number', number);
}

Json removeItem(Json pack, String list, int index) => writeAt(
  pack,
  list,
  [...readAt(pack, list)! as List<Object?>]..removeAt(index),
);

/// Adds a rule, creating the alliance's objectives when there are none yet.
Json addRule(Json pack, String alliance, String list, Json rule) {
  final objectives = jsonObject(pack['objectives']);
  final rules = jsonObject(
    objectives[alliance] ?? {'victory': <Object?>[], 'defeat': <Object?>[]},
  );
  return {
    ...pack,
    'objectives': {
      ...objectives,
      alliance: {
        ...rules,
        list: [...rules[list]! as List<Object?>, rule],
      },
    },
  };
}

Json seizeRule(Tile tile) => {'type': 'seize', 'tile': tile.toJson()};

/// Moves the alliance's first seize rule, or adds one when it has none.
Json placeObjective(Json pack, String alliance, Tile tile) {
  final at = '${pointerTo('/objectives', alliance)}/victory/0';
  return readAt(pack, at) == null
      ? addRule(pack, alliance, 'victory', seizeRule(tile))
      : moveTo(pack, at, tile);
}

/// Writes one property. Renaming a unit or faction also renames it wherever
/// the pack refers to it, so nothing is left pointing at the old name.
Json setProperty(Json pack, String at, Object? value) {
  final old = readAt(pack, at);
  final changed = writeAt(pack, at, value);
  final kind = switch (pointerParts(at)) {
    ['units', _, 'id'] => ReferenceKind.unit,
    ['factions', _, 'id'] => ReferenceKind.faction,
    _ => null,
  };
  return kind == null
      ? changed
      : jsonObject(_rename(changed, packShape, kind, old, value));
}

Object? _rename(
  Object? json,
  Shape shape,
  ReferenceKind kind,
  Object? old,
  Object? name,
) {
  Object? visit(Object? json, Shape shape) =>
      _rename(json, shape, kind, old, name);
  return switch (shape) {
    Reference(kind: final own) when own == kind && json == old => name,
    Fields(:final fields) => {
      for (final MapEntry(:key, :value) in jsonObject(json).entries)
        key: visit(value, fields[key]!),
    },
    Tagged(:final kinds) => visit(json, kinds[jsonObject(json)['type']]!),
    Named(:final item) => {
      for (final MapEntry(:key, :value) in jsonObject(json).entries)
        key: visit(value, item),
    },
    ListOf(:final item) => [
      for (final value in json! as List<Object?>) visit(value, item),
    ],
    _ => json,
  };
}
