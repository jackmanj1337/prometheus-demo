import 'dart:convert';
import 'dart:io';

import 'package:prometheus_battle/battle.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  final expected = jsonObject(readMilestoneFile('broken-packs/expected.json'));

  group('broken packs', () {
    for (final MapEntry(key: name, value: answer) in expected.entries) {
      test(name, () {
        final json = readMilestoneFile('broken-packs/$name');
        final before = jsonEncode(json);
        expect(checkPack(json).toJson(), answer);
        expect(jsonEncode(json), before);
      });
    }

    test('every code has a sample', () {
      final codes = {
        for (final answer in expected.values)
          for (final problem in jsonObject(answer)['problems'] as List)
            jsonObject(problem)['code'],
      };
      expect(codes, {for (final code in ProblemCode.values) code.code});
    });
  });

  test('the reference battle opens and can be played', () {
    expect(checkPack(referenceJson()).isPlayable, isTrue);
  });

  /// The problems after putting each value at its location.
  List<String> problems(Map<String, Object?> changes) {
    var json = referenceJson();
    for (final MapEntry(key: at, value: value) in changes.entries) {
      json = writeAt(json, at, value);
    }
    return [
      for (final problem in checkPack(json).problems)
        '${problem.code.code} ${problem.at}',
    ];
  }

  group('format', () {
    for (final (title, changes, problem) in [
      (
        'the version is checked first',
        {'/format_version': '1', '/name': 3},
        'unknown_version /format_version',
      ),
      (
        '1.0 is not version 1',
        {'/format_version': 1.0},
        'unknown_version /format_version',
      ),
      ('whole numbers only', {'/units/2/hp': 16.0}, 'wrong_type /units/2/hp'),
      ('no empty health', {'/units/2/hp': null}, 'wrong_type /units/2/hp'),
      (
        'a tile is two whole numbers',
        {
          '/units/2/tile': [1],
        },
        'wrong_type /units/2/tile',
      ),
      (
        'nested extra fields',
        {'/terrain/F/colour': 'green'},
        'unknown_field /terrain/F/colour',
      ),
      (
        'fields of one rule type are not allowed in another',
        {'/objectives/allies/defeat/1/unit': 'blade'},
        'unknown_field /objectives/allies/defeat/1/unit',
      ),
      (
        'symbols in locations are escaped',
        {
          '/terrain/~1': {'id': 'ramp', 'cost': 1, 'defense': 0},
        },
        'missing_field /terrain/~1/dodge',
      ),
      ('an empty grid', {'/grid': <String>[]}, 'uneven_grid /grid'),
      (
        'empty rows',
        {
          '/grid': ['', ''],
        },
        'uneven_grid /grid/0',
      ),
      (
        'an undefined grid symbol',
        {'/grid/2': '...?.#..'},
        'unknown_reference /grid/2',
      ),
      (
        'a fixed choice',
        {'/weapons/bow/attack': 'def'},
        'unknown_reference /weapons/bow/attack',
      ),
      (
        'an unknown rule type',
        {'/objectives/allies/victory/0/type': 'rout'},
        'unknown_reference /objectives/allies/victory/0/type',
      ),
      (
        'an undefined alliance',
        {
          '/objectives/others': {'victory': <Json>[], 'defeat': <Json>[]},
        },
        'unknown_reference /objectives/others',
      ),
      (
        'an undefined weapon in an interaction',
        {'/interactions/1/against': 'axe'},
        'unknown_reference /interactions/1/against',
      ),
      (
        'two factions with one ID',
        {
          '/factions/1/id': 'player',
          '/units/3/faction': 'player',
          '/units/4/faction': 'player',
          '/units/5/faction': 'player',
        },
        'duplicate_id /factions/1/id',
      ),
    ]) {
      test(title, () => expect(problems(changes), [problem]));
    }

    test('anything that is not an object is refused', () {
      for (final json in [null, 3, 'pack', <Object?>[]]) {
        expect(checkPack(json).opens, isFalse);
      }
    });
  });

  group('play', () {
    test('reports every problem', () {
      expect(
        problems({
          '/units/0/can_seize': false,
          '/units/1/tile': [0, 6],
          '/units/2/tile': [0, 6],
          '/units/3/tile': [2, 3],
          '/units/4/tile': [-1, 0],
          '/units/5/tile': [0, 8],
          '/objectives/allies/victory/0/tile': [8, 1],
          '/objectives/allies/defeat/0/unit': 'nobody',
        }),
        unorderedEquals([
          'no_eligible_unit /objectives/allies/victory/0',
          'invalid_objective_tile /objectives/allies/victory/0/tile',
          'missing_protected_unit /objectives/allies/defeat/0/unit',
          'overlapping_units /units/1/tile',
          'overlapping_units /units/2/tile',
          'unit_on_wall /units/3/tile',
          'unit_outside_map /units/4/tile',
          'unit_outside_map /units/5/tile',
        ]),
      );
    });

    test('a person with no objectives entry has no way to win', () {
      expect(problems({'/objectives': <String, Object?>{}}), [
        'missing_objective /objectives/allies/victory',
      ]);
    });

    test('an eligible unit on the other side does not count', () {
      expect(
        problems({'/units/0/can_seize': false, '/units/3/can_seize': true}),
        ['no_eligible_unit /objectives/allies/victory/0'],
      );
    });

    test('the AI needs no victory rule', () {
      expect(
        problems({
          '/objectives/foes': {'victory': <Json>[], 'defeat': <Json>[]},
        }),
        isEmpty,
      );
    });
  });

  test('a symbol outside the basic plane is one tile wide', () {
    final json = referenceJson();
    jsonObject(json['terrain'])['🌲'] = jsonObject(json['terrain'])['F'];
    (json['grid'] as List)[0] = '🌲.......';
    final pack = checkPack(json).pack!;
    expect(pack.terrainAt(at(0, 0)).id, 'forest');
    expect(pack.terrainAt(at(1, 0)).id, 'plain');
  });

  test('a negative cost is refused instead of searching for ever', () {
    final pack = Pack.fromJson(writeAt(referenceJson(), '/terrain/F/cost', -1));
    expect(() => Battle(pack, seed: 1), throwsFormatException);
  });

  group('saved text', () {
    test('keeps the meaning, the key order and whole numbers', () {
      final json = referenceJson();
      final text = encodePack(json);
      expect(jsonEncode(jsonDecode(text)), jsonEncode(json));
      expect(text, contains('"hp": 20, '));
      expect(encodePack(jsonObject(jsonDecode(text))), text);
    });

    test('keeps quotes, new lines and other alphabets', () {
      final json = writeAt(referenceJson(), '/name', 'A "b"\n\\ é 戦 🌲');
      expect(jsonDecode(encodePack(json)), json);
    });
  });

  group('writing at a location', () {
    test('changes a copy', () {
      final json = referenceJson();
      final edited = writeAt(json, '/units/3/tile', [5, 5]);
      expect(readAt(edited, '/units/3/tile'), [5, 5]);
      expect(json, referenceJson());
    });

    test('reading finds nothing at a location that does not exist', () {
      expect(readAt(referenceJson(), '/units/9/hp'), isNull);
      expect(readAt(referenceJson(), '/units/x/hp'), isNull);
      expect(readAt(referenceJson(), '/units/0/hp/deep'), isNull);
    });
  });

  group('check_pack command', () {
    ProcessResult check(String path) => Process.runSync(
      Platform.resolvedExecutable,
      ['bin/check_pack.dart', path],
      stdoutEncoding: utf8,
    );

    test('prints problems as JSON', () {
      const name = 'unit_on_wall.json';
      final result = check(milestonePath('broken-packs/$name'));
      expect(jsonDecode(result.stdout as String), expected[name]);
      expect(result.exitCode, 1);
    });

    test('accepts the reference battle', () {
      final result = check(milestonePath('reference-battle.json'));
      expect(jsonDecode(result.stdout as String), {
        'opens_for_editing': true,
        'problems': isEmpty,
      });
      expect(result.exitCode, 0);
    });

    test('explains a file that is not JSON', () {
      final result = check(milestonePath('specification.md'));
      final report = jsonObject(jsonDecode(result.stdout as String));
      expect(report['opens_for_editing'], isFalse);
      expect(report['error'], startsWith('Not valid JSON'));
      expect(result.exitCode, 1);
    });
  });
}
