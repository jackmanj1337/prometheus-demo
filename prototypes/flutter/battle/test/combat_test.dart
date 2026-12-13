import 'package:prometheus_battle/battle.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  /// Plans an exchange on a straight line, with the defender on [ground].
  List<StrikeForecast> plan(
    String attacker,
    String defender, {
    int distance = 1,
    String ground = '.',
    String attackerGround = '.',
    void Function(Json json)? edit,
  }) {
    final tiles = {attacker: at(0, 0), defender: at(distance, 0)};
    final pack = packOn(
      ['$attackerGround${'.' * (distance - 1)}$ground'],
      tiles,
      edit: edit,
    );
    Combatant fighter(String id) {
      final unit = pack.units.firstWhere((unit) => unit.id == id);
      return (unit: unit, tile: unit.tile, hp: unit.hp);
    }

    return planExchange(pack, fighter(attacker), fighter(defender));
  }

  List<Object> numbers(StrikeForecast strike) => [
    strike.striker.id,
    strike.hitChance,
    strike.damage,
    strike.critChance,
  ];

  void setStat(Json json, String id, String field, int value) {
    final units = (json['units'] as List).map(jsonObject);
    units.firstWhere((unit) => unit['id'] == id)[field] = value;
  }

  group('worked checks', () {
    test('Captain attacks Lancer', () {
      expect(plan('captain', 'lancer').map(numbers), [
        ['captain', 86, 7, 2],
        ['lancer', 72, 6, 0],
      ]);
    });

    test('Captain attacks Keep Guard and follows up at a lead of 5', () {
      expect(plan('captain', 'keep_guard').map(numbers), [
        ['captain', 93, 4, 3],
        ['keep_guard', 69, 7, 0],
        ['captain', 93, 4, 3],
      ]);
    });

    test('Keep Guard in forest', () {
      final strikes = plan('captain', 'keep_guard', ground: 'F');
      expect(numbers(strikes[0]), ['captain', 78, 3, 3]);
      expect(strikes[1].hitChance, 69, reason: 'own forest never helps');
    });

    test('Mage attacks Keep Guard at range 2 with no counter', () {
      expect(plan('mage', 'keep_guard', distance: 2).map(numbers), [
        ['mage', 97, 9, 3],
      ]);
    });

    test('Lancer attacks Blade', () {
      expect(plan('lancer', 'blade').map(numbers), [
        ['lancer', 82, 9, 0],
        ['blade', 86, 4, 7],
      ]);
    });

    test('a hit needs the rounded-down average below the chance', () {
      expect(rollsHit(71, 72, 72), isTrue);
      expect(rollsHit(71, 73, 72), isFalse);
    });
  });

  test('a countered attacker gains its own forest', () {
    final counter = plan('captain', 'lancer', attackerGround: 'F')[1];
    expect(numbers(counter), ['lancer', 57, 5, 0]);
  });

  test('a faster defender follows up only if its weapon reaches', () {
    expect(plan('keep_guard', 'captain').map((strike) => strike.striker.id), [
      'keep_guard',
      'captain',
      'captain',
    ]);
    expect(
      plan(
        'mage',
        'lancer',
        distance: 2,
        edit: (json) => setStat(json, 'lancer', 'spd', 30),
      ),
      hasLength(1),
    );
  });

  test('a lead of 4 earns no follow-up', () {
    expect(
      plan(
        'captain',
        'keep_guard',
        edit: (json) => setStat(json, 'captain', 'spd', 6),
      ),
      hasLength(2),
    );
  });

  test('weight above strength slows a unit', () {
    final pack = referencePack();
    final speeds = {
      for (final unit in pack.units) unit.id: battleSpeed(pack, unit),
    };
    expect(speeds['mage'], 5);
    expect(speeds['captain'], 7);
  });

  test('chances clamp to 0 and 100, and damage to 0', () {
    void extremes(Json json) {
      setStat(json, 'captain', 'skl', 200);
      setStat(json, 'keep_guard', 'skl', 0);
      setStat(json, 'captain', 'spd', 100);
      setStat(json, 'captain', 'def', 50);
    }

    final strikes = plan('captain', 'keep_guard', edit: extremes);
    expect(numbers(strikes[0]), ['captain', 100, 4, 100]);
    expect(numbers(strikes[1]), ['keep_guard', 0, 0, 0]);
  });

  group('rolling', () {
    final pack = packOn(
      ['...'],
      {'mage': at(0, 0), 'captain': at(1, 0), 'keep_guard': at(2, 0)},
    );
    Combatant fighter(String id, {int? hp}) {
      final unit = pack.units.firstWhere((unit) => unit.id == id);
      return (unit: unit, tile: unit.tile, hp: hp ?? unit.hp);
    }

    test('a critical triples damage, shown before limiting to health', () {
      final draws = FixedDraws([0, 0, 2]);
      final events = resolveExchange(
        pack,
        fighter('mage'),
        fighter('keep_guard'),
        draws,
      );
      final strike = events.first as StrikeMade;
      expect((strike.crit, strike.damage, strike.hpLeft), (true, 27, 0));
      expect((events.last as UnitDefeated).unit, 'keep_guard');
    });

    test('a roll equal to the crit chance is not critical', () {
      final events = resolveExchange(
        pack,
        fighter('mage'),
        fighter('keep_guard'),
        FixedDraws([0, 0, 3]),
      );
      expect((events.single as StrikeMade).crit, isFalse);
    });

    test('a miss draws no crit value and the exchange carries on', () {
      final draws = FixedDraws([99, 99, 0, 0, 50, 99, 99]);
      final strikes = resolveExchange(
        pack,
        fighter('captain'),
        fighter('keep_guard'),
        draws,
      ).cast<StrikeMade>();
      expect(strikes, hasLength(3));
      expect(draws.used, 7);
      expect(strikes.first.critRoll, isNull);
      expect((strikes.first.damage, strikes.first.hpLeft), (0, 22));
      expect(strikes[1].hpLeft, 13);
    });

    test('a fall cancels the counter and follow-up', () {
      final draws = FixedDraws([0, 0, 50]);
      final events = resolveExchange(
        pack,
        fighter('captain'),
        fighter('keep_guard', hp: 1),
        draws,
      );
      expect(events, hasLength(2));
      expect(draws.used, 3);
    });
  });
}
