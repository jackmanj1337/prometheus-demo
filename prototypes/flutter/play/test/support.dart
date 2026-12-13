import 'dart:convert';
import 'dart:io';

import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_play/play.dart';

/// A frozen input. Tests run from the package's folder.
Object? readMilestoneFile(String name) =>
    jsonDecode(File('../../../milestone-0/$name').readAsStringSync());

Pack referencePack() =>
    Pack.fromJson(jsonObject(readMilestoneFile('reference-battle.json')));

List<BattleScript> scripts() => [
  for (final json in readMilestoneFile('action-scripts.json') as List)
    BattleScript.fromJson(jsonObject(json)),
];

BattleScript scriptNamed(String id) =>
    scripts().singleWhere((script) => script.id == id);

Tile at(int column, int row) => (column: column, row: row);

/// Plays [script] the way a person would, taking back each attack's move once.
void playScript(BattleSession session, BattleScript script) {
  Tile tileOf(String? id) => session.battle.livingUnit(id)!.tile;
  for (final command in script.commands) {
    session.playback.skip();
    switch (command) {
      case EndPhase():
        session.endPhase();
      case UnitCommand(:final unit, :final to, :final kind, :final target):
        session
          ..press(tileOf(unit))
          ..press(to);
        if (kind == ActionKind.attack) {
          session
            ..press(tileOf(target))
            ..back()
            ..back()
            ..press(to)
            ..press(tileOf(target));
        }
        session.act(kind);
    }
  }
  session.playback.skip();
}
