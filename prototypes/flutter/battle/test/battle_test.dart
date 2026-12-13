import 'dart:convert';

import 'package:prometheus_battle/battle.dart';
import 'package:test/test.dart';

import 'support.dart';

const _wait = ActionKind.wait;
const _attack = ActionKind.attack;
const _seize = ActionKind.seize;

void main() {
  group('movement', () {
    test('the Captain\'s shortest route to the objective costs 11', () {
      final pack = referencePack();
      expect(movementCosts(pack, at(0, 6))[at(6, 1)], 11);
    });

    test('passes allies, not enemies, and stops on neither', () {
      final battle = Battle(
        packOn(
          ['.....'],
          {'captain': at(1, 0), 'blade': at(2, 0), 'lancer': at(0, 0)},
        ),
        seed: 1,
      );
      expect(battle.reachableTiles(battle.livingUnit('captain')!), {
        at(1, 0),
        at(3, 0),
        at(4, 0),
      });
    });

    test('forest costs 2 and walls cannot be entered', () {
      final battle = Battle(
        packOn(['.FF.', '#...'], {'captain': at(0, 0), 'lancer': at(3, 1)}),
        seed: 1,
      );
      expect(battle.reachableTiles(battle.livingUnit('captain')!), {
        at(0, 0),
        at(1, 0),
        at(2, 0),
        at(1, 1),
        at(2, 1),
      });
    });
  });

  group('AI', () {
    /// Where [enemy] goes and whom it attacks when the person ends the phase.
    ActionTaken firstEnemyAction(Pack pack) {
      final battle = Battle(pack, seed: 1)..apply(const EndPhase());
      return eventsOf<ActionTaken>(battle).first;
    }

    test('destination ties go to the lowest row, then column', () {
      final action = firstEnemyAction(
        packOn(
          ['...', '...', '...'],
          {'captain': at(1, 1), 'lancer': at(2, 2)},
        ),
      );
      expect(action.to, at(1, 0));
    });

    test('a walled-off hostile is ignored while another can be reached', () {
      final action = firstEnemyAction(
        packOn(
          ['.#.......'],
          {'captain': at(0, 0), 'lancer': at(2, 0), 'blade': at(8, 0)},
        ),
      );
      expect((action.to, action.kind), (at(6, 0), _wait));
    });

    test('grid distance decides when every hostile is walled off', () {
      final action = firstEnemyAction(
        packOn(
          ['.#....#.'],
          {'captain': at(0, 0), 'lancer': at(3, 0), 'blade': at(7, 0)},
        ),
      );
      expect(action.to, at(2, 0));
    });

    test('target ties go to the first listed', () {
      final action = firstEnemyAction(
        packOn(
          ['.........'],
          {'blade': at(0, 0), 'lancer': at(4, 0), 'captain': at(8, 0)},
        ),
      );
      expect((action.to, action.target), (at(7, 0), 'captain'));
    });

    test('every living enemy acts once, in pack order', () {
      final battle = Battle(referencePack(), seed: 1)..apply(const EndPhase());
      expect(eventsOf<ActionTaken>(battle).map((action) => action.unit), [
        'lancer',
        'archer',
        'keep_guard',
      ]);
      expect(battle.currentFaction.id, 'player');
      expect(battle.turn, 2);
    });
  });

  group('commands', () {
    Battle seizeBattle({String? victory}) => Battle(
      packOn(
        ['....'],
        {'captain': at(0, 0), 'blade': at(3, 0)},
        edit: (json) {
          jsonObject(jsonObject(json['objectives'])['allies'])['victory'] =
              jsonDecode(victory ?? '[{"type": "seize", "tile": [1, 0]}]');
        },
      ),
      seed: 1,
    );

    test('rejections come in the written order and change nothing', () {
      final battle = Battle(referencePack(), seed: 1);
      final events = battle.events.length;
      Rejection? waitAt(String unit, Tile to) =>
          battle.apply(UnitCommand(unit, to, _wait));
      expect(waitAt('nobody', at(9, 9)), Rejection.notYourUnit);
      expect(waitAt('lancer', at(9, 9)), Rejection.notYourUnit);
      expect(waitAt('captain', at(9, 9)), Rejection.cannotReach);
      expect(
        battle.apply(
          UnitCommand('captain', at(0, 6), _attack, target: 'blade'),
        ),
        Rejection.invalidTarget,
      );
      expect(
        battle.apply(UnitCommand('captain', at(0, 6), _seize)),
        Rejection.cannotSeize,
      );
      expect(battle.events, hasLength(events));
      expect(battle.livingUnit('captain')!.hasActed, isFalse);
      expect(waitAt('captain', at(0, 6)), isNull);
      expect(waitAt('captain', at(9, 9)), Rejection.alreadyActed);
    });

    test('only an eligible unit on the tile may seize', () {
      final battle = seizeBattle();
      final captain = battle.livingUnit('captain')!;
      expect(battle.canSeizeAt(captain, at(1, 0)), isTrue);
      expect(battle.canSeizeAt(captain, at(0, 0)), isFalse);
      expect(battle.canSeizeAt(battle.livingUnit('blade')!, at(1, 0)), isFalse);
    });

    test('seizing wins and nothing follows', () {
      final battle = seizeBattle();
      expect(battle.apply(UnitCommand('captain', at(1, 0), _seize)), isNull);
      expect(battle.result!.toJson(), {
        'alliance': 'allies',
        'outcome': 'victory',
        'reason': 'seize',
      });
      expect(battle.events.last, isA<BattleEnded>());
      expect(battle.apply(const EndPhase()), Rejection.battleOver);
      expect(battle.events.last, isA<BattleEnded>());
    });

    test('every victory rule must be met', () {
      final battle = seizeBattle(
        victory:
            '[{"type": "seize", "tile": [1, 0]},'
            ' {"type": "seize", "tile": [2, 0]}]',
      );
      battle.apply(UnitCommand('captain', at(1, 0), _seize));
      expect(battle.result, isNull);
      battle.apply(const EndPhase());
      battle.apply(UnitCommand('captain', at(2, 0), _seize));
      expect(battle.result!.outcome, Outcome.victory);
    });

    test('the turn limit logs turn 9 with no phase after it', () {
      final battle = Battle(
        packOn(['..'], {'captain': at(0, 0)}),
        seed: 1,
        setup: const BattleSetup(turn: 8),
      )..apply(const EndPhase());
      final ended = battle.events.last as BattleEnded;
      expect((ended.turn, ended.result.reason), (9, EndReason.turnLimit));
      expect(battle.events[battle.events.length - 2], isA<PhaseEnded>());
    });
  });

  test('a forecast changes nothing and matches what happens', () {
    final battle = Battle(
      referencePack(),
      seed: 1,
      setup: BattleSetup(
        units: {'blade': (tile: at(3, 5), hp: null, movement: null)},
      ),
    );
    final blade = battle.livingUnit('blade')!;
    final lancer = battle.livingUnit('lancer')!;
    final events = battle.events.length;
    final forecast = battle.forecast(blade, at(3, 4), lancer);
    expect(battle.events, hasLength(events));
    expect(blade.tile, at(3, 5));

    battle.apply(UnitCommand('blade', at(3, 4), _attack, target: 'lancer'));
    final strikes = eventsOf<StrikeMade>(battle);
    expect(strikes, isNotEmpty);
    for (final (index, strike) in strikes.indexed) {
      expect(strike.hitChance, forecast[index].hitChance);
      expect(strike.critChance, forecast[index].critChance);
    }
  });

  test('every script repeats exactly and leaves the pack unchanged', () {
    final pack = referencePack();
    for (final json in readMilestoneFile('action-scripts.json') as List) {
      final script = BattleScript.fromJson(jsonObject(json));
      final shared = jsonEncode(runScript(pack, script));
      expect(jsonEncode(runScript(pack, script)), shared);
      expect(jsonEncode(runScript(referencePack(), script)), shared);
    }
  });

  test('a setup naming an unknown unit is refused', () {
    expect(
      () => Battle(
        referencePack(),
        seed: 1,
        setup: const BattleSetup(removed: {'nobody'}),
      ),
      throwsFormatException,
    );
  });
}
