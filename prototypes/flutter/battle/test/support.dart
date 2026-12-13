import 'dart:convert';
import 'dart:io';

import 'package:prometheus_battle/battle.dart';

/// Reads a frozen input, wherever the tests were started from.
Object? readMilestoneFile(String name) =>
    jsonDecode(File(milestonePath(name)).readAsStringSync());

String milestonePath(String name) {
  for (var folder = Directory.current; ; folder = folder.parent) {
    final file = File('${folder.path}/milestone-0/$name');
    if (file.existsSync()) return file.path;
    if (folder.path == folder.parent.path) {
      throw StateError('milestone-0/$name was not found above the tests');
    }
  }
}

/// A fresh copy of the reference battle, safe to edit.
Json referenceJson() => jsonObject(readMilestoneFile('reference-battle.json'));

Pack referencePack() => Pack.fromJson(referenceJson());

/// The reference battle's content on another map. Units not in [at] are left
/// out.
Pack packOn(
  List<String> grid,
  Map<String, Tile> at, {
  void Function(Json json)? edit,
}) {
  final json = referenceJson();
  json['grid'] = grid;
  json['units'] = [
    for (final unit in json['units'] as List)
      if (at[jsonObject(unit)['id']] case final tile?)
        {...jsonObject(unit), 'tile': tile.toJson()},
  ];
  edit?.call(json);
  return Pack.fromJson(json);
}

Tile at(int column, int row) => (column: column, row: row);

/// Draws chosen by a test. Running out fails the test.
final class FixedDraws implements DrawSource {
  FixedDraws(this.values);
  final List<int> values;
  int used = 0;

  @override
  int next() => values[used++];
}

List<T> eventsOf<T extends BattleEvent>(Battle battle) =>
    battle.events.whereType<T>().toList();
