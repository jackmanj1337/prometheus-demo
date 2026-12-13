import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_play/play.dart';

import 'support.dart';

BattleSession _sessionFor(BattleScript script) =>
    BattleSession(referencePack(), seed: script.seed, setup: script.setup);

BattleScript _part(BattleScript script, List<Command> commands) => BattleScript(
  id: script.id,
  seed: script.seed,
  setup: script.setup,
  commands: commands,
);

void main() {
  test('every legal script gives the headless runner\'s log, twice', () {
    var played = 0;
    for (final script in scripts()) {
      final expected = runScript(referencePack(), script);
      if ((expected['rejected']! as List).isNotEmpty) continue;
      final session = _sessionFor(script);
      playScript(session, script);
      expect(jsonDecode(session.logText), expected, reason: script.id);
      session.restart(script.seed);
      playScript(session, script);
      expect(jsonDecode(session.logText), expected, reason: 'after restart');
      played++;
    }
    expect(played, 16);
  });

  test('a battle left at any point continues to the same log', () {
    final json = jsonObject(readMilestoneFile('reference-battle.json'));
    for (final script in scripts()) {
      final expected = runScript(referencePack(), script);
      if ((expected['rejected']! as List).isNotEmpty) continue;
      for (var left = 0; left <= script.commands.length; left++) {
        final before = _sessionFor(script);
        final first = script.commands.take(left).toList();
        playScript(before, _part(script, first));
        expect(before.commands, hasLength(left));
        final text = SavedBattle(json, _part(script, before.commands)).text;

        final saved = SavedBattle.fromText(text);
        final after = BattleSession.resume(
          Pack.fromJson(saved.pack),
          saved.script,
        );
        expect(after.logText, before.logText);
        expect(after.stage, isNot(Stage.watching));
        playScript(after, _part(script, script.commands.skip(left).toList()));
        expect(
          jsonDecode(after.logText),
          expected,
          reason: '${script.id}, left after $left',
        );
      }
    }
  });

  test('a damaged save is refused with a reason', () {
    for (final text in ['', '[]', '{}', '{"save_version": 2}', '{"save_']) {
      expect(
        () => SavedBattle.fromText(text),
        throwsFormatException,
        reason: text,
      );
    }
    final script = scriptNamed('R8_rejections');
    expect(
      () => BattleSession.resume(referencePack(), script),
      throwsFormatException,
    );
  });

  test('choosing, forecasting and going back commit nothing', () {
    final session = BattleSession(referencePack());
    final before = session.logText;
    expect(session.stage, Stage.choosingUnit);
    session.press(at(1, 6));
    expect(session.stage, Stage.choosingTile);
    expect(session.targets.map((unit) => unit.id), ['lancer']);
    session.press(at(3, 4));
    expect(session.stage, Stage.choosingAction);
    expect(session.canSeize, isFalse);
    session.press(at(4, 4));
    expect(session.stage, Stage.forecast);
    expect(session.forecast.first.striker.id, 'blade');
    for (final stage in [
      Stage.choosingAction,
      Stage.choosingTile,
      Stage.choosingUnit,
      Stage.choosingUnit,
    ]) {
      session.back();
      expect(session.stage, stage);
    }
    expect(session.logText, before);
    expect(session.playback.unitAt(at(1, 6))!.unit.id, 'blade');
  });

  test('only a person\'s ready units can be chosen', () {
    final session = BattleSession(referencePack());
    session.press(at(4, 4));
    expect(session.selected, isNull);
    session
      ..press(at(0, 7))
      ..press(at(0, 7))
      ..act(ActionKind.wait);
    session.playback.skip();
    session.press(at(0, 7));
    expect(session.selected, isNull);
    expect(session.ready.map((unit) => unit.id), ['captain', 'blade']);
  });

  test('a unit can change its tile or make way for another unit', () {
    final session = BattleSession(referencePack())
      ..press(at(1, 6))
      ..press(at(3, 4))
      ..press(at(4, 4))
      ..press(at(1, 5));
    expect(session.destination, at(1, 5));
    expect(session.target, isNull);
    session.press(at(0, 7));
    expect(session.selected!.id, 'mage');
    expect(session.destination, isNull);
  });

  testWidgets('enemy actions are shown one at a time, then match the battle', (
    tester,
  ) async {
    final session = BattleSession(referencePack());
    final shown = <String>[];
    final lancerTiles = <Tile>[];
    session.addListener(() {
      final playback = session.playback;
      if (shown.isEmpty || shown.last != playback.caption) {
        shown.add(playback.caption);
      }
      final tile = playback.unitNamed('lancer')!.tile;
      if (lancerTiles.lastOrNull != tile) lancerTiles.add(tile);
    });
    session.endPhase();
    expect(session.stage, Stage.watching);
    expect(
      session.battle.currentFaction.id,
      'player',
      reason: 'the simulation is already done',
    );
    session.press(at(1, 6));
    expect(
      session.selected,
      isNull,
      reason: 'nothing to choose while watching',
    );

    await tester.pump(const Duration(seconds: 60));
    expect(session.stage, Stage.choosingUnit);
    expect(shown, containsAllInOrder(['Enemy phase', 'Your phase', '']));
    expect(
      shown.where((caption) => caption.startsWith('Lancer')).first,
      'Lancer moves to 1,5 and attacks Blade',
    );
    // It walks, one neighbouring tile at a time.
    expect(lancerTiles.first, at(4, 4));
    expect(lancerTiles.last, at(1, 5));
    for (var i = 1; i < lancerTiles.length; i++) {
      expect(lancerTiles[i].distanceTo(lancerTiles[i - 1]), 1);
    }
    for (final unit in session.playback.units) {
      expect((unit.tile, unit.health), (unit.unit.tile, unit.unit.hp));
    }
    expect(session.playback.seen, hasLength(session.battle.events.length));
    session.dispose();
  });

  testWidgets('speed and skipping never change the log', (tester) async {
    final script = scriptNamed('A6_enemy_approach');
    final logs = <String>{};
    for (final isFast in [false, true]) {
      final session = _sessionFor(script)
        ..isFast = isFast
        ..endPhase();
      await tester.pump(const Duration(seconds: 60));
      expect(session.stage, Stage.choosingUnit);
      logs.add(session.logText);
      session.dispose();
    }
    final skipped = _sessionFor(script)..endPhase();
    skipped.playback.skip();
    logs.add(skipped.logText);
    expect(logs, hasLength(1));
  });

  test('a faction that acts before the person is shown acting', () {
    final json = jsonObject(readMilestoneFile('reference-battle.json'));
    json['factions'] = (json['factions']! as List).reversed.toList();
    final session = BattleSession(Pack.fromJson(json));
    expect(session.stage, Stage.watching);
    expect(session.playback.unitNamed('lancer')!.tile, at(4, 4));
    session.playback.skip();
    expect(session.stage, Stage.choosingUnit);
    expect(session.playback.unitNamed('lancer')!.tile, isNot(at(4, 4)));
    session.dispose();
  });

  test('strikes are named for what they did', () {
    StrikeMade strike({required bool hit, bool crit = false, int damage = 0}) =>
        StrikeMade(
          attacker: 'mage',
          defender: 'lancer',
          hitChance: 50,
          hitRolls: (0, 0),
          hit: hit,
          critChance: 5,
          critRoll: hit ? 0 : null,
          crit: crit,
          damage: damage,
          hpLeft: 3,
        );
    expect(strikeResult(strike(hit: false)), 'Miss');
    expect(strikeResult(strike(hit: true)), 'No damage');
    expect(strikeResult(strike(hit: true, damage: 6)), '-6');
    expect(
      strikeResult(strike(hit: true, crit: true, damage: 18)),
      'Critical! -18',
    );
  });
}
