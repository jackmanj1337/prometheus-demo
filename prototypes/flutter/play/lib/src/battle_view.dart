import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_board/board.dart';

import 'battle_menu.dart';
import 'battle_session.dart';
import 'compact_dialog.dart';
import 'controls.dart';
import 'platform_files_native.dart'
    if (dart.library.js_interop) 'platform_files_web.dart';
import 'playback.dart';
import 'seed_dialog.dart';
import 'skin_choice.dart';
import 'skin_controls.dart';
import 'unit_details.dart';
import 'words.dart';

const _reachable = Color(0x992f7dff);
const _targetFill = Color(0x66ff3030);
const _selected = Color(0xffffffff);
const _destination = Color(0xff00e5ff);
const _target = Color(0xffff3030);

const _cueColours = {
  CueKind.hit: Color(0xffffffff),
  CueKind.critical: Color(0xffffd400),
  CueKind.miss: Color(0xff9fd8ff),
  CueKind.defeated: Color(0xffff8a80),
  CueKind.seized: Color(0xffffd400),
};

/// Plays one battle: the map beside a panel that holds every choice.
///
/// The panel sits below the map instead when the space is taller than wide.
class BattleView extends StatefulWidget {
  const BattleView({
    required this.session,
    required this.skins,
    required this.folder,
    required this.leaveLabel,
    required this.onLeave,
    this.logName,
    super.key,
  });

  final BattleSession session;
  final SkinChoice skins;

  /// Where file dialogs start.
  final String folder;
  final String leaveLabel;
  final VoidCallback onLeave;

  /// Suggested for the saved log, instead of the pack and seed.
  final String? logName;

  @override
  State<BattleView> createState() => _BattleViewState();
}

class _BattleViewState extends State<BattleView> {
  final _boardFocus = FocusNode(debugLabel: 'board');
  final _panelFocus = FocusScopeNode(debugLabel: 'panel');
  late Stage _stage = _session.stage;

  /// Says for a moment what became of a saved log.
  String? _notice;
  Timer? _noticeTimer;

  /// The tile a controller points at, starting at the first ready unit.
  late Tile _cursor = _session.ready.firstOrNull?.tile ?? (column: 0, row: 0);
  bool _showsCursor = false;

  /// The tile whose unit the panel describes.
  Tile? _pointed;

  BattleSession get _session => widget.session;
  Pack get _pack => _session.pack;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSession);
    _placeFocus();
  }

  @override
  void dispose() {
    _session.removeListener(_onSession);
    _noticeTimer?.cancel();
    _boardFocus.dispose();
    _panelFocus.dispose();
    super.dispose();
  }

  void _onSession() {
    final stage = _session.stage;
    if (stage == _stage) return;
    _stage = stage;
    _placeFocus();
  }

  /// Puts the focus where the next choice is: the map, or the first button of
  /// a menu. A dialog on top keeps the focus until it closes.
  void _placeFocus() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    switch (_stage) {
      case Stage.watching || Stage.choosingUnit || Stage.choosingTile:
        _boardFocus.requestFocus();
      case Stage.choosingAction || Stage.forecast || Stage.over:
        final button = _panelFocus.traversalDescendants.firstOrNull;
        (button ?? _panelFocus).requestFocus();
    }
  });

  // Commands from the keyboard or a controller

  void _moveCursor(TraversalDirection direction) {
    final (columns, rows) = switch (direction) {
      TraversalDirection.up => (0, -1),
      TraversalDirection.down => (0, 1),
      TraversalDirection.left => (-1, 0),
      TraversalDirection.right => (1, 0),
    };
    final next = (column: _cursor.column + columns, row: _cursor.row + rows);
    _pointCursorAt(_pack.contains(next) ? next : _cursor);
  }

  void _pointCursorAt(Tile tile) => setState(() {
    _cursor = tile;
    _pointed = tile;
    _showsCursor = true;
  });

  void _pointAtNextUnit({required bool backwards}) {
    final ready = _session.ready;
    if (ready.isEmpty || !_boardFocus.hasPrimaryFocus) return;
    final current = ready.indexWhere((unit) => unit.tile == _cursor);
    final next = current < 0 ? 0 : current + (backwards ? -1 : 1);
    _pointCursorAt(ready[next % ready.length].tile);
  }

  void _back() {
    if (_stage == Stage.watching) {
      _session.playback.skip();
    } else if (_stage != Stage.over) {
      _session.back();
    }
  }

  // Pointers

  void _press(Tile tile) {
    setState(() {
      _cursor = tile;
      _pointed = tile;
      _showsCursor = false;
    });
    _session.press(tile);
  }

  void _hover(Tile? tile) {
    if (tile == _pointed) return;
    setState(() {
      _pointed = tile;
      _showsCursor = false;
    });
  }

  // The battle menu

  Future<void> _openMenu() async {
    final choice = await showBattleMenu(
      context,
      canEndTurn: _stage != Stage.watching && _stage != Stage.over,
      isFast: _session.isFast,
      leaveLabel: widget.leaveLabel,
      skins: widget.skins,
      folder: widget.folder,
    );
    if (!mounted) return;
    switch (choice) {
      case MenuChoice.endTurn:
        await _endTurn();
      case MenuChoice.saveLog:
        await _saveLog();
      case MenuChoice.events:
        await showLines(context, title: 'Events', lines: _lines);
      case MenuChoice.restart:
        await _restart();
      case MenuChoice.speed:
        _session.isFast = !_session.isFast;
      case MenuChoice.leave:
        return widget.onLeave();
      case null:
    }
    _placeFocus();
  }

  /// Ends the turn, after asking when a unit could still act.
  Future<void> _endTurn() async {
    final ready = _session.ready;
    if (ready.isNotEmpty) {
      final ends = await askToEndTurn(context, ready);
      if (!ends || !mounted) return;
    }
    _session.endPhase();
  }

  Future<void> _restart() async {
    final seed = await showSeedDialog(
      context,
      seed: _session.seed,
      action: 'Restart battle',
    );
    if (seed == null || !mounted) return;
    _session.restart(seed);
    setState(() {
      _pointed = null;
      _cursor = _session.ready.firstOrNull?.tile ?? _cursor;
    });
  }

  Future<void> _saveLog() async {
    final name = widget.logName ?? '${_pack.id}-seed-${_session.seed}';
    final message = await saveJsonFile(
      context,
      title: 'Save battle log',
      folder: widget.folder,
      name: '$name.json',
      text: _session.logText,
    );
    if (message == null || !mounted) return;
    _noticeTimer?.cancel();
    setState(() => _notice = message);
    _noticeTimer = Timer(const Duration(seconds: 4), () {
      setState(() => _notice = null);
    });
  }

  List<String> get _lines => [
    for (final event in _session.playback.seen) describeEvent(_pack, event),
  ];

  // What is shown

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) => _back()),
      OpenMenuIntent: CallbackAction<OpenMenuIntent>(
        onInvoke: (_) => unawaited(_openMenu()),
      ),
      NextUnitIntent: CallbackAction<NextUnitIntent>(
        onInvoke: (intent) => _pointAtNextUnit(backwards: intent.backwards),
      ),
    },
    child: ListenableBuilder(
      listenable: Listenable.merge([_session, widget.skins]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final BoxConstraints(maxWidth: width, maxHeight: height) =
              constraints;
          if (height > width) {
            final below = max(height - width, height * 0.42);
            return Column(
              children: [
                Expanded(child: _board()),
                SizedBox(
                  height: below,
                  child: _panel(context, below, isSmall: height < 1100),
                ),
              ],
            );
          }
          final isSmall = height < 600;
          final panel = isSmall ? max(width - height, width * 0.4) : 380.0;
          return Row(
            children: [
              Expanded(child: _board()),
              SizedBox(
                width: panel,
                child: _panel(context, height, isSmall: isSmall),
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _board() {
    final session = _session;
    final playback = session.playback;
    final isWatching = _stage == Stage.watching;
    final targets = isWatching ? const <BattleUnit>[] : session.targets;
    return Listener(
      onPointerDown: (event) {
        if (event.buttons & kSecondaryButton != 0) _back();
      },
      child: Actions(
        actions: {
          DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
            onInvoke: (intent) => _moveCursor(intent.direction),
          ),
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _pointCursorAt(_cursor);
              return session.press(_cursor);
            },
          ),
        },
        child: Focus(
          focusNode: _boardFocus,
          child: Stack(
            children: [
              Positioned.fill(
                child: Board(
                  pack: _pack,
                  skin: widget.skins.skin!,
                  units: _units(),
                  fills: {
                    if (!isWatching)
                      for (final tile in session.reachable) tile: _reachable,
                    for (final target in targets) target.tile: _targetFill,
                  },
                  outlines: {
                    if (session.selected case final unit?) unit.tile: _selected,
                    ?session.destination: _destination,
                    for (final target in targets) target.tile: _target,
                    ?session.target?.tile: _selected,
                    if (isWatching) ...{
                      ?playback.actor?.tile: _selected,
                      ?playback.target?.tile: _target,
                    },
                  },
                  labels: [
                    if (playback.cue case final cue?)
                      BoardLabel(cue.tile, cue.text, _cueColours[cue.kind]!),
                  ],
                  cursor: _showsCursor ? _cursor : null,
                  onPress: _press,
                  onHover: _hover,
                ),
              ),
              if (playback.banner case final banner?) _Banner(banner),
              if (_stage == Stage.over)
                _Banner(resultTitle(session.battle.result!)),
              if (_notice case final notice?)
                _Banner(notice, at: Alignment.topCenter, size: 16),
            ],
          ),
        ),
      ),
    );
  }

  List<BoardUnit> _units() {
    final playback = _session.playback;
    final cue = playback.cue?.tile;
    return [
      for (final unit in playback.units)
        // A fallen unit stays until its defeat has been shown.
        if (unit.isStanding ||
            unit.tile == cue &&
                (unit == playback.actor || unit == playback.target))
          BoardUnit(
            name: unit.definition.name,
            sprite: unit.definition.sprite,
            faction: unit.definition.faction,
            tile: unit.unit == _session.selected
                ? _session.destination ?? unit.tile
                : unit.tile,
            health: unit.health,
            isSpent: unit.isSpent || !unit.isStanding,
          ),
    ];
  }

  Widget _panel(BuildContext context, double height, {required bool isSmall}) {
    final theme = Theme.of(context).textTheme;
    final skin = widget.skins.skin!;
    final playback = _session.playback;
    final limit = lastTurn(_pack);
    final showsLines =
        !isSmall || _stage == Stage.choosingUnit && _pointedUnit == null;
    final choices = SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: _choices(context),
      ),
    );
    return FocusScope(
      node: _panelFocus,
      child: Padding(
        padding: EdgeInsets.all(isSmall ? 8 : 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Turn ${playback.turn}', style: theme.titleLarge),
                      if (limit != null) Text('of $limit'),
                      TeamName(
                        skin: skin,
                        faction: playback.faction,
                        text: phaseName(playback.faction),
                      ),
                    ],
                  ),
                ),
                // It has its own key and controller button, so the focus goes
                // straight to the choices below.
                ExcludeFocus(
                  child: OutlinedButton.icon(
                    style: touchable,
                    onPressed: () => unawaited(_openMenu()),
                    icon: const Icon(Icons.menu),
                    label: const Text('Menu'),
                  ),
                ),
              ],
            ),
            SkinMessages(skin: skin, pack: _pack),
            SizedBox(height: isSmall ? 6 : 14),
            if (showsLines)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: height * 0.6),
                child: choices,
              )
            else
              Expanded(child: choices),
            if (showsLines) ...[
              const Divider(height: 16),
              Expanded(child: EventLines(_lines)),
            ],
            if (_stage == Stage.choosingUnit) ...[
              const SizedBox(height: 8),
              FilledButton(
                style: touchable,
                onPressed: () => unawaited(_endTurn()),
                child: const Text('End turn'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  ShownUnit? get _pointedUnit => switch (_pointed) {
    final tile? => _session.playback.unitAt(tile),
    null => null,
  };

  Widget _details(ShownUnit unit, {Tile? at}) => UnitDetails(
    unit: unit,
    tile: at ?? unit.tile,
    pack: _pack,
    skin: widget.skins.skin!,
  );

  /// The part of the panel that changes with what can be done next.
  List<Widget> _choices(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final session = _session;
    final playback = session.playback;
    final selected = playback.unitNamed(session.selected?.id);
    Widget main(String label, VoidCallback onPressed) => FilledButton(
      style: touchable,
      onPressed: onPressed,
      child: Text(label),
    );
    Widget other(String label, VoidCallback onPressed) => OutlinedButton(
      style: touchable,
      onPressed: onPressed,
      child: Text(label),
    );
    Widget buttons(List<Widget> children) =>
        Wrap(spacing: 8, runSpacing: 8, children: children);

    switch (_stage) {
      case Stage.watching:
        return [
          Text(
            playback.caption,
            key: const ValueKey('caption'),
            style: theme.titleLarge,
          ),
          for (final unit in [playback.actor, playback.target])
            if (unit != null)
              HealthLine(unit: unit, pack: _pack, skin: widget.skins.skin!),
          other('Skip', playback.skip),
        ];
      case Stage.choosingUnit:
        final names = session.ready.map((unit) => unit.definition.name);
        return [
          Text(
            names.isEmpty
                ? 'Every unit has acted.'
                : 'Choose a unit: ${names.join(', ')}.',
            style: theme.titleMedium,
          ),
          if (_pointedUnit case final unit?)
            _details(unit)
          else
            Text(goalsFor(_pack).join('\n')),
        ];
      case Stage.choosingTile:
        return [
          Text(
            'Choose a blue tile to act from.'
            '${session.targets.isEmpty ? '' : ' Red units are within reach.'}',
            style: theme.titleMedium,
          ),
          _details(_pointedUnit ?? selected!),
          other('Cancel', session.back),
        ];
      case Stage.choosingAction:
        return [
          Text(
            '${selected!.definition.name}: choose an action.',
            style: theme.titleMedium,
          ),
          buttons([
            for (final target in session.targets)
              main(
                'Attack ${target.definition.name}',
                () => session.aimAt(target),
              ),
            if (session.canSeize)
              main('Seize', () => session.act(ActionKind.seize)),
            main('Wait', () => session.act(ActionKind.wait)),
            other('Undo move', session.back),
          ]),
          _details(selected, at: session.destination),
        ];
      case Stage.forecast:
        return [
          ForecastTable(
            strikes: session.forecast,
            attacker: selected!,
            from: session.destination!,
            defender: playback.unitNamed(session.target!.id)!,
            pack: _pack,
          ),
          buttons([
            main('Attack', () => session.act(ActionKind.attack)),
            other('Back', session.back),
          ]),
        ];
      case Stage.over:
        final result = session.battle.result!;
        return [
          Text(resultTitle(result), style: theme.headlineMedium),
          Text(resultReason(result), style: theme.titleMedium),
          buttons([
            main('Save log', () => unawaited(_saveLog())),
            other('Play again', () => unawaited(_restart())),
            other(widget.leaveLabel, widget.onLeave),
          ]),
        ];
    }
  }
}

/// Large words over the map that never take a press. Its place in a [Stack]
/// must be positioned, or the map would shrink to fit it.
class _Banner extends StatelessWidget {
  const _Banner(this.text, {this.at = Alignment.center, this.size = 28});
  final String text;
  final Alignment at;
  final double size;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: IgnorePointer(
      child: Align(
        alignment: at,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xe6101820),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xffffffff), width: 2),
          ),
          child: Text(
            text,
            style: TextStyle(
              color: const Color(0xffffffff),
              fontSize: size,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    ),
  );
}
