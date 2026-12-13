import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_editor/src/edits.dart';
import 'package:prometheus_editor/src/files.dart';
import 'package:prometheus_editor/src/preview_session.dart';
import 'package:prometheus_editor/src/working_copy.dart';

import 'support.dart';

void main() {
  late WorkingCopy copy;
  setUp(() => copy = WorkingCopy(referenceJson()));

  group('undo and redo', () {
    final edits = <String, Json Function(Json)>{
      'paint': (pack) => paintTerrain(pack, at(0, 0), '#'),
      'place a unit': (pack) => addUnitLike(pack, 1, at(5, 5)),
      'move a unit': (pack) => moveTo(pack, '/units/1', at(2, 7)),
      'delete a unit': (pack) => removeItem(pack, '/units', 1),
      'change a property': (pack) => setProperty(pack, '/units/0/hp', 25),
      'move the objective': (pack) => placeObjective(pack, 'allies', at(7, 7)),
    };

    test('each edit reverses and reapplies exactly', () {
      final texts = [copy.text];
      for (final MapEntry(key: label, value: edit) in edits.entries) {
        expect(copy.change(label, edit(copy.json)), isNull);
        expect(copy.text, isNot(texts.last), reason: label);
        texts.add(copy.text);
      }
      for (final (index, label) in edits.keys.indexed.toList().reversed) {
        expect(copy.undoLabel, label);
        copy.undo();
        expect(copy.text, texts[index]);
      }
      expect(copy.undoLabel, isNull);
      expect(copy.isSaved, isTrue);
      for (final (index, label) in edits.keys.indexed) {
        expect(copy.redoLabel, label);
        copy.redo();
        expect(copy.text, texts[index + 1]);
      }
      expect(copy.redoLabel, isNull);
    });

    test('a new edit after undo drops what could be redone', () {
      copy
        ..change('one', setProperty(copy.json, '/name', 'One'))
        ..undo()
        ..change('two', setProperty(copy.json, '/name', 'Two'))
        ..redo();
      expect(copy.pack.name, 'Two');
    });

    test('one gesture is one step, and returning to the start is none', () {
      final start = copy.text;
      final drag = Object();
      for (final tile in [at(2, 7), at(3, 7), at(4, 7)]) {
        copy.change('m', moveTo(copy.json, '/units/1', tile), gesture: drag);
      }
      copy.undo();
      expect(copy.text, start);

      final back = Object();
      for (final tile in [at(2, 7), at(1, 6)]) {
        copy.change('m', moveTo(copy.json, '/units/1', tile), gesture: back);
      }
      expect(copy.undoLabel, isNull);
    });

    test('undoing with nothing to undo does nothing', () {
      copy
        ..undo()
        ..redo();
      expect(copy.isSaved, isTrue);
    });
  });

  test('an edit that could not be reopened is refused', () {
    final before = copy.text;
    final problem = copy.change(
      'rename',
      setProperty(copy.json, '/units/1/id', 'captain'),
    );
    expect(problem!.code, ProblemCode.duplicateId);
    expect(copy.text, before);
    expect(copy.undoLabel, isNull);
  });

  test('renaming a unit or faction keeps everything that refers to it', () {
    copy
      ..change('u', setProperty(copy.json, '/units/0/id', 'leader'))
      ..change('f', setProperty(copy.json, '/factions/0/id', 'heroes'));
    expect(copy.isPlayable, isTrue);
    expect(readAt(copy.json, '/objectives/allies/defeat/0/unit'), 'leader');
    expect(readAt(copy.json, '/units/2/faction'), 'heroes');
    expect(copy.pack.units[0].name, 'Captain');
  });

  test('added units get free IDs and names', () {
    copy
      ..change('a', addUnitLike(copy.json, 1, at(5, 5)))
      ..change('b', addUnitLike(copy.json, 6, at(5, 6)));
    expect(
      [for (final u in copy.pack.units.skip(6)) u.id],
      ['blade_2', 'blade_3'],
    );
    expect(copy.pack.units.last.name, 'Blade 3');
  });

  test('a pack without units can get its first one', () {
    final empty = {...referenceJson(), 'units': <Object?>[]};
    final next = addFirstUnit(empty, at(3, 0), sprite: 'blade')!;
    expect(checkPack(next).opens, isTrue);
    expect(Pack.fromJson(next).units.single.hp, 1);
  });

  group('files', () {
    test('saving and reopening keeps the meaning', () {
      final path = copyOf('reference-battle.json');
      final opened = openPack(path);
      writeFileSafely(path, opened.text);
      expect(jsonEncode(readJson(path)), jsonEncode(referenceJson()));
      expect(Directory(folderOf(path)).listSync(), hasLength(1));
    });

    test('a failed save leaves no file behind and throws', () {
      final folder = folderOf(copyOf('reference-battle.json'));
      expect(
        () => writeFileSafely('$folder/missing/pack.json', 'x'),
        throwsA(isA<FileSystemException>()),
      );
      expect(Directory(folder).listSync(), hasLength(1));
    });

    test('refuses what cannot open, with a reason', () {
      expect(
        () => openPack(milestonePath('broken-packs/wrong_type.json')),
        throwsA(
          isFormatException.having(
            (error) => error.message,
            'message',
            contains('wrong_type at /units/0/hp'),
          ),
        ),
      );
      expect(
        () => openPack(milestonePath('specification.md')),
        throwsFormatException,
      );
    });
  });

  group('preview', () {
    final scripts = (jsonDecode(
      File(milestonePath('action-scripts.json')).readAsStringSync(),
    ) as List).map(jsonObject);

    /// Presses the tiles and buttons a person would for [script].
    void play(PreviewSession session, BattleScript script) {
      for (final command in script.commands) {
        switch (command) {
          case EndPhase():
            session.endTurn();
          case UnitCommand(:final unit, :final to, :final kind, :final target):
            session
              ..press(session.battle.livingUnit(unit)!.tile)
              ..press(to);
            if (target == null) {
              session.act(kind);
            } else {
              session.press(session.battle.livingUnit(target)!.tile);
            }
        }
      }
    }

    test('writes the same logs as the headless runner', () {
      for (final json in scripts.where((s) => s['setup'] == null)) {
        final script = BattleScript.fromJson(json);
        final session = PreviewSession(copy.pack, seed: script.seed);
        play(session, script);
        final log = jsonDecode(session.logText);
        expect(log, runScript(copy.pack, script), reason: script.id);
        session.reset(script.seed);
        play(session, script);
        expect(jsonDecode(session.logText), log, reason: 'after reset');
      }
    });

    test('cancelling a move commits nothing', () {
      final session = PreviewSession(copy.pack);
      final before = session.logText;
      session
        ..press(at(1, 6))
        ..press(at(3, 4));
      expect(session.targets.single.id, 'lancer');
      expect(session.canSeize, isFalse);
      session.cancel();
      expect(session.logText, before);
      expect(session.selected, isNull);
    });

    test('never changes the pack', () {
      final before = copy.text;
      final script = BattleScript.fromJson(
        scripts.firstWhere((s) => s['id'] == 'FULL_win_from_start'),
      );
      play(PreviewSession(copy.pack, seed: script.seed), script);
      expect(copy.text, before);
    });
  });
}
