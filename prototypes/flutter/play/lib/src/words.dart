import 'package:prometheus_battle/battle.dart';

/// Turns an ID such as `keep_guard` into words.
String wordsFor(String id) {
  final words = id.replaceAll('_', ' ').trim();
  return words.isEmpty ? id : '${words[0].toUpperCase()}${words.substring(1)}';
}

String phaseName(Faction faction) => faction.controller == Controller.person
    ? 'Your phase'
    : '${wordsFor(faction.id)} phase';

String unitName(Pack pack, String id) =>
    pack.units.firstWhere((unit) => unit.id == id).name;

/// The short form shown on the map.
String strikeResult(StrikeMade strike) => switch (strike) {
  StrikeMade(hit: false) => 'Miss',
  StrikeMade(damage: 0) => 'No damage',
  StrikeMade(crit: true, :final damage) => 'Critical! -$damage',
  StrikeMade(:final damage) => '-$damage',
};

String resultTitle(BattleResult result) =>
    result.outcome == Outcome.victory ? 'Victory' : 'Defeat';

String resultReason(BattleResult result) => switch (result.reason) {
  EndReason.seize => 'The objective was seized.',
  EndReason.protect => 'A protected unit fell.',
  EndReason.turnLimit => 'The last turn ended.',
};

/// The goal of the person playing, in words.
List<String> goalsFor(Pack pack) {
  final faction = pack.factions.firstWhere(
    (faction) => faction.controller == Controller.person,
  );
  final rules = pack.objectives[faction.alliance];
  if (rules == null) return const [];
  final seizers = [
    for (final unit in pack.units)
      if (unit.canSeize &&
          pack.faction(unit.faction).alliance == faction.alliance)
        unit.name,
  ].join(' or ');
  return [
    if (rules.victory.length == 1)
      'Win: $seizers seizes the gold tile.'
    else if (rules.victory.length > 1)
      'Win: $seizers seizes every gold tile.',
    for (final rule in rules.defeat)
      switch (rule) {
        ProtectRule(:final unit) => 'Lose: ${unitName(pack, unit)} falls.',
        TurnLimitRule(:final turns) => 'Lose: turn $turns ends.',
      },
  ];
}

/// The last turn the person may play, when there is a limit.
int? lastTurn(Pack pack) {
  int? limit;
  for (final faction in pack.factions) {
    if (faction.controller != Controller.person) continue;
    for (final rule in pack.objectives[faction.alliance]?.defeat ?? const []) {
      if (rule case TurnLimitRule(:final turns)) {
        limit = limit == null || turns < limit ? turns : limit;
      }
    }
  }
  return limit;
}

/// One line for the list of events.
String describeEvent(Pack pack, BattleEvent event) {
  String name(String id) => unitName(pack, id);
  return switch (event) {
    BattleStarted(:final seed) => 'Battle starts with seed $seed',
    PhaseStarted(:final turn, :final faction) =>
      'Turn $turn: ${phaseName(pack.faction(faction)).toLowerCase()}',
    PhaseEnded(:final faction) => '${phaseName(pack.faction(faction))} ends',
    ActionTaken(:final unit, :final from, :final to, :final kind) => [
      name(unit),
      if (from != to) 'moves to ${to.recordText} and',
      switch (kind) {
        ActionKind.attack => 'attacks ${name(event.target!)}',
        ActionKind.wait => 'waits',
        ActionKind.seize => 'seizes the objective',
      },
    ].join(' '),
    StrikeMade(:final attacker, :final defender, hit: false) =>
      '${name(attacker)} misses ${name(defender)}',
    StrikeMade(:final attacker, :final defender, :final hpLeft) => [
      name(attacker),
      event.crit ? 'critically hits' : 'hits',
      name(defender),
      if (event.damage == 0) 'for no damage' else 'for ${event.damage}',
      '($hpLeft left)',
    ].join(' '),
    UnitDefeated(:final unit) => '${name(unit)} is defeated',
    TileSeized(:final unit) => '${name(unit)} seizes the objective',
    BattleEnded(:final result) =>
      '${resultTitle(result)}: ${resultReason(result)}',
  };
}
