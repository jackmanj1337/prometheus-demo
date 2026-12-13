import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_board/board.dart';

import 'file_dialog.dart';
import 'files.dart';
import 'preview_session.dart';
import 'skin_choice.dart';
import 'skin_controls.dart';

const _reachable = Color(0x553399ff);
const _selected = Color(0xffffffff);
const _destination = Color(0xff00e5ff);
const _target = Color(0xffff3030);

/// Plays the working copy as it is now. Returning leaves the editor untouched.
class PreviewPage extends StatefulWidget {
  const PreviewPage({
    required this.pack,
    required this.skins,
    required this.folder,
    super.key,
  });

  final Pack pack;
  final SkinChoice skins;

  /// Where the save dialog starts.
  final String folder;

  @override
  State<PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<PreviewPage> {
  late final _session = PreviewSession(widget.pack);
  late final _seedText = TextEditingController(text: '${_session.seed}');
  String? _seedError;

  @override
  void dispose() {
    _session.dispose();
    _seedText.dispose();
    super.dispose();
  }

  void _reset() {
    final seed = int.tryParse(_seedText.text.trim());
    setState(() => _seedError = seed == null ? 'Enter a whole number' : null);
    if (seed != null) _session.reset(seed);
  }

  Future<void> _saveLog() async {
    final path = await showFileDialog(
      context,
      title: 'Save battle log',
      folder: widget.folder,
      saveAs: '${widget.pack.id}-seed-${_session.seed}.json',
    );
    if (path == null || !mounted) return;
    String message;
    try {
      writeFileSafely(path, _session.logText);
      message = 'Log saved to $path';
    } on FileSystemException catch (error) {
      message = 'The log was not saved: ${error.message}';
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_session, widget.skins]),
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text('Preview: ${widget.pack.name}'),
        actions: [
          SkinPicker(skins: widget.skins, folder: widget.folder),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.edit),
            label: const Text('Return to editor'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                SkinMessages(skin: widget.skins.skin!, pack: widget.pack),
                Expanded(child: _board()),
              ],
            ),
          ),
          SizedBox(width: 360, child: _panel(context)),
        ],
      ),
    ),
  );

  Widget _board() {
    final session = _session;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Board(
        key: const ValueKey('preview board'),
        pack: session.pack,
        skin: widget.skins.skin!,
        units: [
          for (final unit in session.battle.units)
            if (unit.isAlive)
              BoardUnit(
                sprite: unit.definition.sprite,
                faction: unit.definition.faction,
                tile: unit == session.selected
                    ? session.destination ?? unit.tile
                    : unit.tile,
                health: unit.hp,
                isSpent: unit.hasActed,
              ),
        ],
        fills: {for (final tile in session.reachable) tile: _reachable},
        outlines: {
          if (session.selected case final unit?) unit.tile: _selected,
          ?session.destination: _destination,
          for (final target in session.targets) target.tile: _target,
        },
        onPress: session.press,
      ),
    );
  }

  Widget _panel(BuildContext context) {
    final battle = _session.battle;
    final events = battle.events;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('seed'),
                  controller: _seedText,
                  onSubmitted: (_) => _reset(),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[-\d]')),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Seed',
                    helperText: 'In use: ${_session.seed}',
                    errorText: _seedError,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _reset,
                icon: const Icon(Icons.replay),
                label: const Text('Reset battle'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Turn ${battle.turn}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          ..._actions(context),
          const Divider(height: 24),
          Expanded(
            child: ListView.builder(
              reverse: true,
              itemCount: events.length,
              itemBuilder: (_, index) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(_describe(events[events.length - 1 - index])),
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _saveLog,
            icon: const Icon(Icons.save_alt),
            label: const Text('Save log'),
          ),
        ],
      ),
    );
  }

  List<Widget> _actions(BuildContext context) {
    final session = _session;
    if (session.battle.result case final result?) {
      return [
        Text(
          '${result.alliance}: ${result.outcome.name} (${switch (result.reason) {
            EndReason.seize => 'objective seized',
            EndReason.protect => 'protected unit fell',
            EndReason.turnLimit => 'out of turns',
          }})',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ];
    }
    final unit = session.selected;
    return [
      if (unit == null)
        const Text('Choose one of your units.')
      else if (session.destination == null)
        Text('${unit.definition.name}: choose a blue tile to act from.')
      else ...[
        Text('${unit.definition.name} at ${session.destination!.recordText}'),
        const SizedBox(height: 6),
        for (final target in session.targets) ...[
          FilledButton(
            onPressed: () => session.act(ActionKind.attack, target: target),
            child: Text('Attack ${target.definition.name}'),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 8),
            child: Text(
              [
                for (final strike in session.forecast(target))
                  '${strike.striker.name}: hit ${strike.hitChance}, '
                      'damage ${strike.damage}, crit ${strike.critChance}',
              ].join('\n'),
            ),
          ),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (session.canSeize)
              FilledButton(
                onPressed: () => session.act(ActionKind.seize),
                child: const Text('Seize'),
              ),
            FilledButton.tonal(
              onPressed: () => session.act(ActionKind.wait),
              child: const Text('Wait'),
            ),
            TextButton(
              onPressed: session.cancel,
              child: const Text('Cancel move'),
            ),
          ],
        ),
      ],
      const SizedBox(height: 8),
      OutlinedButton(onPressed: session.endTurn, child: const Text('End turn')),
    ];
  }

  String _name(String id) =>
      widget.pack.units.firstWhere((unit) => unit.id == id).name;

  String _describe(BattleEvent event) => switch (event) {
    BattleStarted(:final seed) => 'Battle starts with seed $seed',
    PhaseStarted(:final turn, :final faction) =>
      'Turn $turn: $faction phase starts',
    PhaseEnded(:final faction) => '$faction phase ends',
    ActionTaken(:final unit, :final from, :final to, :final kind) =>
      '${_name(unit)}: '
          '${from == to ? 'stays' : 'moves to ${to.recordText}'}, ${kind.name}',
    StrikeMade(:final attacker, :final defender, hit: false) =>
      '    ${_name(attacker)} misses ${_name(defender)}',
    StrikeMade(
      :final attacker,
      :final defender,
      :final crit,
      :final damage,
      :final hpLeft,
    ) =>
      '    ${_name(attacker)} ${crit ? 'critically hits' : 'hits'} '
          '${_name(defender)} for $damage, $hpLeft left',
    UnitDefeated(:final unit) => '    ${_name(unit)} falls',
    TileSeized(:final unit) => '    ${_name(unit)} seizes the objective',
    BattleEnded(:final result) =>
      'Battle ends: ${result.alliance} ${result.outcome.name}',
  };
}
