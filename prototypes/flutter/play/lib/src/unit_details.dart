import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_board/board.dart';

import 'playback.dart';
import 'words.dart';

/// A team's ring colour beside some words, so colour is never the only clue.
class TeamName extends StatelessWidget {
  const TeamName({
    required this.skin,
    required this.faction,
    this.text,
    super.key,
  });

  final Skin skin;
  final Faction faction;

  /// Shown instead of the team's name.
  final String? text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: skin.teamRings[faction.id] ?? const Color(0xffff00ff),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xffffffff), width: 1.5),
        ),
      ),
      Text(
        text ?? wordsFor(faction.id),
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ],
  );
}

/// One unit's name, team and health.
class HealthLine extends StatelessWidget {
  const HealthLine({
    required this.unit,
    required this.pack,
    required this.skin,
    super.key,
  });

  final ShownUnit unit;
  final Pack pack;
  final Skin skin;

  @override
  Widget build(BuildContext context) {
    final UnitDefinition(:name, :hp, :faction) = unit.definition;
    final full = hp < 1 ? 1 : hp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 3,
      children: [
        Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(name, style: Theme.of(context).textTheme.titleMedium),
            TeamName(skin: skin, faction: pack.faction(faction)),
            Text('${unit.health}/$hp health'),
          ],
        ),
        SizedBox(
          width: 220,
          child: LinearProgressIndicator(
            value: (unit.health / full).clamp(0, 1),
            minHeight: 8,
            color: const Color(0xff4caf50),
            backgroundColor: const Color(0xff7a2b2b),
          ),
        ),
      ],
    );
  }
}

/// Everything about a unit that affects a choice, and the ground it is on.
class UnitDetails extends StatelessWidget {
  const UnitDetails({
    required this.unit,
    required this.tile,
    required this.pack,
    required this.skin,
    super.key,
  });

  final ShownUnit unit;

  /// Where the unit stands, or would after its move.
  final Tile tile;
  final Pack pack;
  final Skin skin;

  @override
  Widget build(BuildContext context) {
    final definition = unit.definition;
    final weapon = pack.weaponOf(definition);
    final range = weapon.minRange == weapon.maxRange
        ? '${weapon.minRange}'
        : '${weapon.minRange} to ${weapon.maxRange}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        HealthLine(unit: unit, pack: pack, skin: skin),
        Text(
          '${weapon.name}, range $range. Moves ${unit.unit.movement}.'
          '${definition.canSeize ? ' Can seize.' : ''}',
        ),
        Text(
          [
            for (final stat in Stat.values)
              '${stat.name.toUpperCase()} ${definition.stat(stat)}',
            'SKL ${definition.skill}',
            'SPD ${definition.speed}',
            'LUK ${definition.luck}',
          ].join('  '),
        ),
        Text(describeGround(pack, tile)),
      ],
    );
  }
}

String describeGround(Pack pack, Tile tile) {
  final ground = pack.terrainAt(tile);
  final name = wordsFor(ground.id).toLowerCase();
  return ground.defense == 0 && ground.dodge == 0
      ? 'On $name.'
      : 'On $name: +${ground.defense} defence, +${ground.dodge} dodge.';
}

/// Both sides of the exchange that would follow, before anything is rolled.
class ForecastTable extends StatelessWidget {
  const ForecastTable({
    required this.strikes,
    required this.attacker,
    required this.from,
    required this.defender,
    required this.pack,
    super.key,
  });

  final List<StrikeForecast> strikes;
  final ShownUnit attacker;

  /// Where the attacker would stand.
  final Tile from;
  final ShownUnit defender;
  final Pack pack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final units = [attacker, defender];
    final sides = [
      for (final unit in units)
        [
          for (final strike in strikes)
            if (strike.striker.id == unit.unit.id) strike,
        ],
    ];

    TableRow row(String label, String Function(int side) value) => TableRow(
      children: [
        for (final (index, text) in [label, value(0), value(1)].indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
            child: Text(
              text,
              style: index == 0 ? theme.bodyMedium : theme.titleMedium,
            ),
          ),
      ],
    );
    String odds(int side, String Function(StrikeForecast strike) value) =>
        sides[side].isEmpty ? '–' : value(sides[side].first);

    return Column(
      key: const ValueKey('forecast'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Table(
          columnWidths: const {0: FixedColumnWidth(84)},
          children: [
            row('', (side) => units[side].definition.name),
            row(
              'Health',
              (side) => '${units[side].health}/${units[side].definition.hp}',
            ),
            row(
              'Damage',
              (side) => odds(
                side,
                (strike) => sides[side].length > 1
                    ? '${strike.damage} × ${sides[side].length}'
                    : '${strike.damage}',
              ),
            ),
            row('Hit', (side) => odds(side, (s) => '${s.hitChance}%')),
            row('Critical', (side) => odds(side, (s) => '${s.critChance}%')),
          ],
        ),
        Text(
          'Order: ${strikes.map((strike) => strike.striker.name).join(', ')}.'
          '${sides[1].isEmpty ? ' No counter.' : ''}',
        ),
        Text(
          '${attacker.definition.name}: ${describeGround(pack, from)} '
          '${defender.definition.name}: ${describeGround(pack, defender.tile)}',
        ),
      ],
    );
  }
}
