import 'package:prometheus_battle/battle.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  final vectors = jsonObject(readMilestoneFile('dice-vectors.json'));
  final record = vectors['record'] as String;
  final expected = vectors['draws'] as List;

  test('matches the shared dice vectors', () {
    final dice = Dice(vectors['seed'] as int);
    expect(dice.history, vectors['history_start']);
    final draws = dice.drawsFor(record);
    expect([for (final _ in expected) draws.next()], expected);
    dice.commit(record);
    expect(dice.history, vectors['history_after']);
  });

  test('the same decision repeats, and drawing changes no history', () {
    final dice = Dice(7);
    final first = dice.drawsFor(record);
    final again = dice.drawsFor(record);
    expect([first.next(), first.next()], [again.next(), again.next()]);
    expect(dice.history, vectors['history_start']);
  });
}
