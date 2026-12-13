import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_board/board.dart';

import 'edits.dart';
import 'file_dialog.dart';
import 'files.dart';
import 'pack_form.dart';
import 'preview_page.dart';
import 'skin_choice.dart';
import 'skin_controls.dart';
import 'working_copy.dart';

class EditorApp extends StatelessWidget {
  const EditorApp({this.openPath, super.key});

  /// A pack to open at the start.
  final String? openPath;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Prometheus editor',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: const Color(0xff2f6f8f),
      visualDensity: VisualDensity.compact,
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        width: 520,
      ),
    ),
    home: EditorPage(openPath: openPath),
  );
}

/// What pressing the map does.
enum _Tool { select, paint, addUnit, objective }

/// A part of the pack shown in the side panel, named as in the file.
enum _Section {
  units('Units'),
  objectives('Objectives'),
  terrain('Terrain'),
  weapons('Weapons'),
  interactions('Weapon interactions'),
  factions('Factions'),
  battle('Battle');

  const _Section(this.label);
  final String label;
}

const _selectedOutline = Color(0xffffffff);
const _problemOutline = Color(0xffff3030);

class EditorPage extends StatefulWidget {
  const EditorPage({this.openPath, super.key});

  final String? openPath;

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  final _skins = SkinChoice();
  final _anchors = FormAnchors();
  final _panelScroll = ScrollController();
  late final AppLifecycleListener _lifecycle;

  WorkingCopy? _copy;
  String _path = '';

  _Tool _tool = _Tool.select;
  String _brush = '';
  _Section _section = _Section.units;
  int _unit = 0;

  /// The thing whose tile the next press on the map chooses, if any.
  String? _picking;

  /// The press in progress, which makes one undo step.
  Object _gesture = Object();

  /// The unit to select next if the press does not become a drag.
  int? _unitBelow;

  /// The unit being dragged, when the press started on one.
  int? _dragged;
  Tile? _hovered;
  bool _isAsking = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async =>
          await _mayDiscard() ? AppExitResponse.exit : AppExitResponse.cancel,
    );
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await _skins.choose(0);
    } catch (error) {
      _tell('The skin could not be loaded. $error');
      return;
    }
    final path = widget.openPath;
    if (path != null && mounted) await _open(path);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _panelScroll.dispose();
    _copy?.dispose();
    _skins.dispose();
    super.dispose();
  }

  // Files

  String get _folder =>
      _path.isEmpty ? Directory.current.path : folderOf(_path);

  void _tell(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _chooseAndOpen() async {
    final path = await showFileDialog(
      context,
      title: 'Open a pack',
      folder: _folder,
    );
    if (path != null && await _mayDiscard() && mounted) await _open(path);
  }

  /// Opens a pack, or explains why not and keeps the one already open.
  Future<void> _open(String path) async {
    final WorkingCopy opened;
    try {
      opened = openPack(path);
    } catch (error) {
      final reason = switch (error) {
        FormatException(:final message) ||
        FileSystemException(:final message) => message,
        _ => '$error',
      };
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('${fileNameOf(path)} cannot be opened'),
          content: Text(reason),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    final old = _copy;
    setState(() {
      _copy = opened;
      _path = path;
      _tool = _Tool.select;
      _brush = opened.pack.terrain.keys.firstOrNull ?? '';
      _section = _Section.units;
      _unit = 0;
      _picking = null;
      _hovered = null;
    });
    old?.dispose();
  }

  bool _saveTo(String path) {
    final copy = _copy!;
    try {
      writeFileSafely(path, copy.text);
    } on FileSystemException catch (error) {
      _tell('The pack was not saved: ${error.message}');
      return false;
    }
    copy.markSaved();
    setState(() => _path = path);
    _tell('Saved ${fileNameOf(path)}');
    return true;
  }

  Future<void> _saveAs() async {
    final path = await showFileDialog(
      context,
      title: 'Save the pack as',
      folder: _folder,
      saveAs: fileNameOf(_path),
    );
    if (path != null) _saveTo(path);
  }

  /// Whether the open pack can be let go, after asking about unsaved changes.
  Future<bool> _mayDiscard() async {
    final copy = _copy;
    if (copy == null || copy.isSaved) return true;
    if (_isAsking) return false;
    _isAsking = true;
    final answer = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save your changes?'),
        content: Text('${fileNameOf(_path)} has changes that are not saved.'),
        actions: [
          for (final answer in ['Cancel', 'Discard', 'Save'])
            TextButton(
              onPressed: () => Navigator.pop(context, answer),
              child: Text(answer),
            ),
        ],
      ),
    );
    _isAsking = false;
    return switch (answer) {
      'Save' => _saveTo(_path),
      'Discard' => true,
      _ => false,
    };
  }

  // Playing

  Future<void> _play() async {
    final copy = _copy!;
    if (!copy.isPlayable) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            PreviewPage(pack: copy.pack, skins: _skins, folder: _folder),
      ),
    );
  }

  // Editing on the map

  /// The alliance whose objective the objective tool places.
  String? get _objectiveAlliance {
    final factions = _copy!.pack.factions;
    for (final faction in factions) {
      if (faction.controller == Controller.person) return faction.alliance;
    }
    return factions.firstOrNull?.alliance;
  }

  /// The selected unit, or null when the pack has none.
  int? get _selectedUnit {
    final count = _copy!.pack.units.length;
    return count == 0 ? null : _unit.clamp(0, count - 1);
  }

  void _press(Tile tile) {
    final copy = _copy!;
    // A text box keeps the focus otherwise, and would take Ctrl+Z.
    FocusManager.instance.primaryFocus?.unfocus();
    _gesture = Object();
    _unitBelow = null;
    if (_picking case final picking?) {
      setState(() => _picking = null);
      if (readAt(copy.json, picking) == null) return;
      copy.change('Move', moveTo(copy.json, picking, tile));
      return;
    }
    switch (_tool) {
      case _Tool.select:
        final here = [
          for (final (index, unit) in copy.pack.units.indexed)
            if (unit.tile == tile) index,
        ];
        if (here.isEmpty) return;
        if (_section == _Section.units && here.contains(_selectedUnit)) {
          _unitBelow = here[(here.indexOf(_selectedUnit!) + 1) % here.length];
        } else {
          _showUnit(here.last);
        }
        _dragged = _selectedUnit;
      case _Tool.paint:
        _paint(tile);
      case _Tool.addUnit:
        _addUnit(tile);
      case _Tool.objective:
        _placeObjective(tile);
        _showSection(_Section.objectives);
    }
  }

  void _drag(Tile tile) {
    final copy = _copy!;
    switch (_tool) {
      case _Tool.select:
        final unit = _dragged;
        if (unit == null) return;
        _unitBelow = null;
        copy.change(
          'Move unit',
          moveTo(copy.json, '/units/$unit', tile),
          gesture: _gesture,
        );
      case _Tool.paint:
        _paint(tile);
      case _Tool.objective:
        _placeObjective(tile);
      case _Tool.addUnit:
    }
  }

  void _release() {
    _dragged = null;
    if (_unitBelow case final unit?) _showUnit(unit);
    _unitBelow = null;
  }

  void _paint(Tile tile) {
    final copy = _copy!;
    copy.change(
      'Paint terrain',
      paintTerrain(copy.json, tile, _brush),
      gesture: _gesture,
    );
  }

  void _placeObjective(Tile tile) {
    final copy = _copy!;
    final alliance = _objectiveAlliance;
    if (alliance == null) return;
    copy.change(
      'Move objective',
      placeObjective(copy.json, alliance, tile),
      gesture: _gesture,
    );
  }

  void _addUnit(Tile tile) {
    final copy = _copy!;
    final pack = copy.pack;
    if (pack.units.any((unit) => unit.tile == tile)) {
      _tell('A unit already stands there.');
      return;
    }
    final like = _selectedUnit;
    final next = like == null
        ? addFirstUnit(
            copy.json,
            tile,
            sprite: _skins.skin!.sprites.keys.firstOrNull ?? 'unit',
          )
        : addUnitLike(copy.json, like, tile);
    if (next == null) {
      _tell('A unit needs a faction and a weapon in the pack.');
      return;
    }
    copy.change('Add unit', next);
    _showUnit(copy.pack.units.length - 1);
  }

  // The side panel

  void _showSection(_Section section) {
    if (section == _section) return;
    setState(() => _section = section);
    _scrollToTop();
  }

  void _showUnit(int index) {
    setState(() {
      _section = _Section.units;
      _unit = index;
    });
    _scrollToTop();
  }

  void _scrollToTop() {
    if (_panelScroll.hasClients) _panelScroll.jumpTo(0);
  }

  void _showProblem(PackProblem problem) {
    final parts = pointerParts(problem.at);
    if (parts case ['units', final index, ...]) {
      _showUnit(int.parse(index));
    } else {
      _showSection(_Section.values.byName(parts.first));
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _anchors.reveal(problem.at),
    );
  }

  @override
  Widget build(BuildContext context) {
    final copy = _copy;
    return ListenableBuilder(
      listenable: Listenable.merge([copy, _skins]),
      builder: (context, _) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyO, control: true):
              _chooseAndOpen,
          if (copy != null) ...{
            const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
                _saveTo(_path),
            const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
                copy.undo,
            const SingleActivator(LogicalKeyboardKey.keyY, control: true):
                copy.redo,
            const SingleActivator(
              LogicalKeyboardKey.keyZ,
              control: true,
              shift: true,
            ): copy.redo,
          },
        },
        child: FocusScope(
          autofocus: true,
          child: Scaffold(
            body: Column(
              children: [
                _toolbar(context),
                Expanded(
                  child: copy == null || _skins.skin == null
                      ? _welcome()
                      : _workspace(context, copy, _skins.skin!),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _welcome() => Center(
    child: FilledButton.icon(
      onPressed: _chooseAndOpen,
      icon: const Icon(Icons.folder_open),
      label: const Text('Open a pack'),
    ),
  );

  Widget _toolbar(BuildContext context) {
    final copy = _copy;
    final colours = Theme.of(context).colorScheme;
    Widget button(
      String label,
      IconData icon,
      VoidCallback? onPressed, {
      String? tip,
    }) => Tooltip(
      message: tip ?? label,
      child: TextButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label),
      ),
    );
    final undo = copy?.undoLabel;
    final redo = copy?.redoLabel;
    return Material(
      color: colours.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            button('Open', Icons.folder_open, _chooseAndOpen, tip: 'Ctrl+O'),
            button(
              'Save',
              Icons.save,
              copy == null ? null : () => _saveTo(_path),
              tip: 'Ctrl+S',
            ),
            button('Save as', Icons.save_as, copy == null ? null : _saveAs),
            const SizedBox(width: 12),
            button(
              'Undo',
              Icons.undo,
              undo == null ? null : copy!.undo,
              tip: undo == null ? 'Nothing to undo' : 'Undo: $undo (Ctrl+Z)',
            ),
            button(
              'Redo',
              Icons.redo,
              redo == null ? null : copy!.redo,
              tip: redo == null ? 'Nothing to redo' : 'Redo: $redo (Ctrl+Y)',
            ),
            const SizedBox(width: 12),
            Expanded(
              child: copy == null
                  ? const SizedBox.shrink()
                  : Text(
                      '${fileNameOf(_path)}'
                      '${copy.isSaved ? '' : '  (unsaved changes)'}',
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
            ),
            if (_skins.skin != null) SkinPicker(skins: _skins, folder: _folder),
            const SizedBox(width: 12),
            Tooltip(
              message: switch (copy) {
                null => 'Open a pack first',
                WorkingCopy(isPlayable: false, :final refusal) =>
                  refusal ?? 'Fix the problems listed first',
                _ => 'Play this battle without saving it',
              },
              child: FilledButton.icon(
                onPressed: copy?.isPlayable ?? false ? _play : null,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Play'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _workspace(BuildContext context, WorkingCopy copy, Skin skin) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(width: 190, child: _tools(context, copy, skin)),
      const VerticalDivider(width: 1),
      Expanded(
        child: Column(
          children: [
            SkinMessages(skin: skin, pack: copy.pack),
            if (_picking != null) _pickingBanner(context),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: _board(copy, skin),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text(_hoverText(copy.pack)),
            ),
          ],
        ),
      ),
      const VerticalDivider(width: 1),
      SizedBox(width: 350, child: _panel(context, copy, skin)),
    ],
  );

  Widget _pickingBanner(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.primaryContainer,
    child: Row(
      children: [
        const SizedBox(width: 12),
        const Expanded(child: Text('Click the map to choose the tile.')),
        TextButton(
          onPressed: () => setState(() => _picking = null),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );

  String _hoverText(Pack pack) {
    final tile = _hovered;
    if (tile == null || !pack.contains(tile)) return ' ';
    final units = [
      for (final unit in pack.units)
        if (unit.tile == tile) unit.name,
    ];
    return [
      'Tile ${tile.recordText}',
      pack.terrainAt(tile).id,
      ...units,
    ].join('  ·  ');
  }

  Widget _board(WorkingCopy copy, Skin skin) {
    final pack = copy.pack;
    final selected = _section == _Section.units ? _selectedUnit : null;
    return Board(
      key: const ValueKey('editor board'),
      pack: pack,
      skin: skin,
      units: [
        for (final unit in pack.units)
          BoardUnit(
            sprite: unit.sprite,
            faction: unit.faction,
            tile: unit.tile,
          ),
      ],
      outlines: {
        if (selected != null) pack.units[selected].tile: _selectedOutline,
        for (final problem in copy.problems)
          if (readAt(copy.json, problem.at) case [int column, int row])
            (column: column, row: row): _problemOutline,
      }..removeWhere((tile, _) => !pack.contains(tile)),
      onPress: _press,
      onDrag: _drag,
      onRelease: _release,
      onHover: (tile) {
        if (tile != _hovered) setState(() => _hovered = tile);
      },
    );
  }

  Widget _tools(BuildContext context, WorkingCopy copy, Skin skin) {
    final pack = copy.pack;
    Widget tool({
      required String label,
      required Widget icon,
      required _Tool tool,
      String? brush,
    }) => ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      selected: _tool == tool && (brush == null || brush == _brush),
      selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
      leading: SizedBox.square(dimension: 28, child: icon),
      title: Text(label),
      onTap: () => setState(() {
        _tool = tool;
        _brush = brush ?? _brush;
        _picking = null;
      }),
    );
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
      child: Text(text, style: Theme.of(context).textTheme.labelLarge),
    );
    final like = _selectedUnit;
    return Material(
      child: ListView(
        children: [
          heading('Map tools'),
          tool(
            label: 'Select and move',
            icon: const Icon(Icons.near_me_outlined),
            tool: _Tool.select,
          ),
          tool(
            label: like == null
                ? 'Add unit'
                : 'Add unit like ${pack.units[like].name}',
            icon: const Icon(Icons.person_add_alt),
            tool: _Tool.addUnit,
          ),
          tool(
            label: 'Move objective',
            icon: const Icon(Icons.flag_outlined),
            tool: _Tool.objective,
          ),
          heading('Paint terrain'),
          for (final MapEntry(key: symbol, value: terrain)
              in pack.terrain.entries)
            tool(
              label: terrain.id,
              icon: RawImage(
                image: skin.terrain[terrain.id],
                fit: BoxFit.fill,
                filterQuality: FilterQuality.none,
              ),
              tool: _Tool.paint,
              brush: symbol,
            ),
        ],
      ),
    );
  }

  Widget _panel(BuildContext context, WorkingCopy copy, Skin skin) {
    final refusal = copy.refusal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (copy.problems.isNotEmpty || refusal != null)
          _problemList(context, copy, refusal),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: DropdownButtonFormField<_Section>(
            key: ValueKey(_section),
            initialValue: _section,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Edit',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            items: [
              for (final section in _Section.values)
                DropdownMenuItem(value: section, child: Text(section.label)),
            ],
            onChanged: (section) => _showSection(section!),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            key: const ValueKey('panel'),
            controller: _panelScroll,
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
            child: _sectionForm(context, copy, skin),
          ),
        ),
      ],
    );
  }

  Widget _problemList(BuildContext context, WorkingCopy copy, String? refusal) {
    final colours = Theme.of(context).colorScheme;
    return Material(
      color: colours.errorContainer,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 200),
        child: ListView(
          key: const ValueKey('problems'),
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Fix before playing',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (refusal != null) ListTile(dense: true, title: Text(refusal)),
            for (final problem in copy.problems)
              ListTile(
                dense: true,
                title: Text(_subject(copy, problem)),
                subtitle: Text(problem.code.message),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showProblem(problem),
              ),
          ],
        ),
      ),
    );
  }

  /// Who or what [problem] is about, in the author's words.
  String _subject(WorkingCopy copy, PackProblem problem) =>
      switch (pointerParts(problem.at)) {
        ['units', final index, ...] => copy.pack.units[int.parse(index)].name,
        ['objectives', final alliance, ...] => 'Objectives for $alliance',
        _ => problem.at,
      };

  PackForm _form(WorkingCopy copy, Skin skin, String at) => PackForm(
    copy: copy,
    at: at,
    anchors: _anchors,
    sprites: skin.sprites.keys.toList(),
    onPickTile: (at) => setState(() => _picking = at),
  );

  Widget _sectionForm(BuildContext context, WorkingCopy copy, Skin skin) =>
      switch (_section) {
        _Section.units => _unitForm(copy, skin),
        _Section.objectives => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final alliance in {
              for (final faction in copy.pack.factions) faction.alliance,
            })
              ..._objectiveForms(context, copy, skin, alliance),
          ],
        ),
        _Section.battle => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final field in const ['name', 'id', 'pack_version', 'status'])
              _form(copy, skin, '/$field'),
          ],
        ),
        _ => _form(copy, skin, '/${_section.name}'),
      };

  Widget _unitForm(WorkingCopy copy, Skin skin) {
    final selected = _selectedUnit;
    if (selected == null) {
      return const Text('No units yet. Use "Add unit" and click the map.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                key: ValueKey(('unit', selected, copy.pack.units.length)),
                initialValue: selected,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Unit',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final (index, unit) in copy.pack.units.indexed)
                    DropdownMenuItem(value: index, child: Text(unit.name)),
                ],
                onChanged: (index) => _showUnit(index!),
              ),
            ),
            IconButton(
              tooltip: 'Delete unit',
              onPressed: () => copy.change(
                'Delete unit',
                removeItem(copy.json, '/units', selected),
              ),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        const Divider(height: 20),
        _form(copy, skin, '/units/$selected'),
      ],
    );
  }

  List<Widget> _objectiveForms(
    BuildContext context,
    WorkingCopy copy,
    Skin skin,
    String alliance,
  ) {
    final at = pointerTo('/objectives', alliance);
    final titles = Theme.of(context).textTheme;
    Widget rules(String list) => copy.pack.objectives.containsKey(alliance)
        ? _form(copy, skin, '$at/$list')
        : ProblemText(
            key: _anchors.at('$at/$list'),
            copy: copy,
            at: '$at/$list',
          );
    Widget add(String label, String list, Json rule) => Align(
      alignment: Alignment.centerLeft,
      widthFactor: 1,
      child: TextButton.icon(
        onPressed: () =>
            copy.change(label, addRule(copy.json, alliance, list, rule)),
        icon: const Icon(Icons.add, size: 18),
        label: Text(label),
      ),
    );
    final units = copy.pack.units;
    return [
      Text('Alliance: $alliance', style: titles.titleMedium),
      const SizedBox(height: 8),
      Text('Wins when all of these are met', style: titles.labelLarge),
      rules('victory'),
      add(
        'Add seize objective',
        'victory',
        seizeRule(_firstFreeTile(copy.pack)),
      ),
      const SizedBox(height: 8),
      Text('Loses when any of these is met', style: titles.labelLarge),
      rules('defeat'),
      Wrap(
        children: [
          if (units.isNotEmpty)
            add('Add protected unit', 'defeat', {
              'type': 'protect',
              'unit': units.first.id,
            }),
          add('Add turn limit', 'defeat', {'type': 'turn_limit', 'turns': 8}),
        ],
      ),
      const Divider(height: 28),
    ];
  }

  /// Somewhere valid for a new objective to start.
  static Tile _firstFreeTile(Pack pack) {
    for (var row = 0; row < pack.rows; row++) {
      for (var column = 0; column < pack.columns; column++) {
        final tile = (column: column, row: row);
        if (pack.isOpenTile(tile)) return tile;
      }
    }
    return (column: 0, row: 0);
  }
}
