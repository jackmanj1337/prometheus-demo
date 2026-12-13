import 'format.dart';
import 'tile.dart';

typedef Json = Map<String, Object?>;

Json jsonObject(Object? value) => (value as Map).cast<String, Object?>();

/// One row of the grid as whole characters, so any symbol counts as one tile.
List<String> gridSymbols(String row) => [
  for (final rune in row.runes) String.fromCharCode(rune),
];

enum Stat { str, mag, def, res }

enum Controller { person, ai }

/// The authored, unchanging content of one battle.
///
/// A pack can exist with problems that block play. `checkPack` finds those.
final class Pack {
  /// Throws a [FormatException] when the pack cannot open.
  factory Pack.fromJson(Json json) {
    final problem = findFormatProblem(json);
    if (problem != null) throw FormatException('$problem');
    return Pack._(json);
  }

  Pack._(Json json)
    : id = json['id'] as String,
      name = json['name'] as String,
      grid = List.unmodifiable([
        for (final row in json['grid'] as List) gridSymbols(row as String),
      ]),
      terrain = _named(json['terrain'], (_, item) => Terrain.fromJson(item)),
      weapons = _named(json['weapons'], Weapon.fromJson),
      interactions = _listed(json['interactions'], Interaction.fromJson),
      factions = _listed(json['factions'], Faction.fromJson),
      units = _listed(json['units'], UnitDefinition.fromJson),
      objectives = _named(
        json['objectives'],
        (_, item) => Objectives.fromJson(item),
      );

  final String id;
  final String name;

  /// Terrain symbols by row, then column. Every row has the same width.
  final List<List<String>> grid;

  /// Keyed by grid symbol.
  final Map<String, Terrain> terrain;
  final Map<String, Weapon> weapons;
  final List<Interaction> interactions;
  final List<Faction> factions;
  final List<UnitDefinition> units;

  /// Keyed by alliance.
  final Map<String, Objectives> objectives;

  int get rows => grid.length;
  int get columns => grid.first.length;

  bool contains(Tile tile) =>
      tile.row >= 0 &&
      tile.row < grid.length &&
      tile.column >= 0 &&
      tile.column < grid[tile.row].length;

  Terrain terrainAt(Tile tile) => terrain[grid[tile.row][tile.column]]!;

  /// Whether [tile] is on the map and not impassable.
  bool isOpenTile(Tile tile) => contains(tile) && terrainAt(tile).cost != null;

  Faction faction(String id) =>
      factions.firstWhere((faction) => faction.id == id);

  Weapon weaponOf(UnitDefinition unit) => weapons[unit.weapon]!;

  static List<T> _listed<T>(Object? json, T Function(Json item) read) =>
      List.unmodifiable([
        for (final item in json as List) read(jsonObject(item)),
      ]);

  static Map<String, T> _named<T>(
    Object? json,
    T Function(String name, Json item) read,
  ) => Map.unmodifiable({
    for (final MapEntry(:key, :value) in jsonObject(json).entries)
      key: read(key, jsonObject(value)),
  });
}

final class Terrain {
  Terrain.fromJson(Json json)
    : id = json['id'] as String,
      cost = json['cost'] as int?,
      defense = json['defense'] as int,
      dodge = json['dodge'] as int;

  final String id;

  /// Movement needed to enter, or null when impassable.
  final int? cost;
  final int defense;
  final int dodge;
}

final class Weapon {
  Weapon.fromJson(this.id, Json json)
    : name = json['name'] as String,
      might = json['might'] as int,
      hit = json['hit'] as int,
      crit = json['crit'] as int,
      weight = json['weight'] as int,
      minRange = (json['range'] as List)[0] as int,
      maxRange = (json['range'] as List)[1] as int,
      attack = Stat.values.byName(json['attack'] as String),
      defense = Stat.values.byName(json['defense'] as String);

  final String id;
  final String name;
  final int might;
  final int hit;
  final int crit;
  final int weight;
  final int minRange;
  final int maxRange;
  final Stat attack;
  final Stat defense;

  bool reaches(int distance) => distance >= minRange && distance <= maxRange;
}

/// A bonus or penalty when one weapon is used against another.
final class Interaction {
  Interaction.fromJson(Json json)
    : weapon = json['weapon'] as String,
      against = json['against'] as String,
      hit = json['hit'] as int,
      damage = json['damage'] as int;

  final String weapon;
  final String against;
  final int hit;
  final int damage;
}

final class Faction {
  Faction.fromJson(Json json)
    : id = json['id'] as String,
      alliance = json['alliance'] as String,
      controller = Controller.values.byName(json['controller'] as String);

  final String id;
  final String alliance;
  final Controller controller;
}

final class UnitDefinition {
  UnitDefinition.fromJson(Json json)
    : id = json['id'] as String,
      sprite = json['sprite'] as String,
      name = json['name'] as String,
      faction = json['faction'] as String,
      tile = tileFromJson(json['tile']),
      hp = json['hp'] as int,
      skill = json['skl'] as int,
      speed = json['spd'] as int,
      luck = json['luk'] as int,
      movement = json['mov'] as int,
      weapon = json['weapon'] as String,
      canSeize = json['can_seize'] as bool,
      _stats = {for (final stat in Stat.values) stat: json[stat.name] as int};

  final String id;
  final String sprite;
  final String name;
  final String faction;
  final Tile tile;
  final int hp;
  final int skill;
  final int speed;
  final int luck;
  final int movement;
  final String weapon;
  final bool canSeize;
  final Map<Stat, int> _stats;

  int stat(Stat stat) => _stats[stat]!;
}

/// One alliance's rules. Every victory rule must be met; any defeat rule is
/// enough.
final class Objectives {
  Objectives.fromJson(Json json)
    : victory = Pack._listed(json['victory'], SeizeRule.fromJson),
      defeat = Pack._listed(json['defeat'], DefeatRule.fromJson);

  final List<SeizeRule> victory;
  final List<DefeatRule> defeat;
}

final class SeizeRule {
  const SeizeRule(this.tile);

  factory SeizeRule.fromJson(Json json) => switch (json) {
    {'type': 'seize', 'tile': final tile} => SeizeRule(tileFromJson(tile)),
    _ => throw FormatException('Unknown victory rule: $json'),
  };

  final Tile tile;
}

sealed class DefeatRule {
  const DefeatRule();

  factory DefeatRule.fromJson(Json json) => switch (json) {
    {'type': 'protect', 'unit': final String unit} => ProtectRule(unit),
    {'type': 'turn_limit', 'turns': final int turns} => TurnLimitRule(turns),
    _ => throw FormatException('Unknown defeat rule: $json'),
  };
}

final class ProtectRule extends DefeatRule {
  const ProtectRule(this.unit);
  final String unit;
}

final class TurnLimitRule extends DefeatRule {
  const TurnLimitRule(this.turns);
  final int turns;
}
