import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_play/play.dart';

/// Chooses a pack, a seed and a skin, then starts the battle.
class StartPage extends StatefulWidget {
  const StartPage({required this.saves, this.openPath, super.key});

  final String? openPath;

  /// Where a battle is kept for later.
  final SaveSlot saves;

  @override
  State<StartPage> createState() => _StartPageState();
}

class _StartPageState extends State<StartPage> {
  final _skins = SkinChoice();
  Pack? _pack;

  /// What [_pack] was read from, to keep with a saved battle.
  Json _packJson = const {};
  String _folder = startFolder();
  int _seed = 1;

  /// A starting state for testing, from a file of action scripts.
  BattleScript? _testSetup;

  /// Why the last file was refused.
  String? _refusal;

  late bool _hasSave = widget.saves.read() != null;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _skins.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    await _try('The skin could not be loaded', () => _skins.choose(0));
    await _openReference();
    if (widget.openPath case final path?) {
      await _openPack(fileNameOf(path), () {
        _folder = folderOf(path);
        return readPackFile(path);
      });
    }
  }

  /// Runs [change]. If it fails, says why and leaves everything as it was.
  Future<void> _try(String failure, FutureOr<void> Function() change) async {
    String? refusal;
    try {
      await change();
    } catch (error) {
      refusal = '$failure. ${reasonFor(error)}';
    }
    if (mounted) setState(() => _refusal = refusal);
  }

  Future<void> _openReference() =>
      _try('The reference battle could not be opened', () async {
        final data = await rootBundle.load('assets/reference-battle.json');
        final text = utf8.decode(Uint8List.sublistView(data));
        _use(jsonObject(jsonDecode(text)));
      });

  Future<void> _openPack(String name, FutureOr<Json> Function() read) =>
      _try('$name cannot be played', () async => _use(await read()));

  void _use(Json json) {
    _pack = _playable(json);
    _packJson = json;
    _testSetup = null;
  }

  /// Throws a [FormatException] naming every problem that blocks play.
  static Pack _playable(Json json) {
    final check = checkPack(json);
    if (!check.isPlayable) {
      throw FormatException(
        check.problems.map((problem) => '$problem').join('\n'),
      );
    }
    if (Battle.refusalFor(check.pack!) case final refusal?) {
      throw FormatException(refusal);
    }
    return check.pack!;
  }

  Future<void> _choosePack() async {
    final file = await _pick('Open a pack');
    if (file == null) return;
    await _openPack(file.name, () async => parsePack(await file.readText()));
  }

  /// Asks for a file. Returns null when cancelled or impossible.
  Future<PickedFile?> _pick(String title) async {
    PickedFile? file;
    await _try('No file was opened', () async {
      file = await pickJsonFile(context, title: title, folder: _folder);
    });
    if (file case final file?) _folder = file.folder;
    return file;
  }

  Future<void> _chooseTestSetup() async {
    final file = await _pick('Open action scripts');
    if (file == null) return;
    await _try('${file.name} has no test setup to use', () async {
      final scripts = [
        for (final json in parseJson(await file.readText()) as List<Object?>)
          BattleScript.fromJson(jsonObject(json)),
      ];
      if (!mounted) return;
      final chosen = await _askWhich(scripts);
      if (chosen == null) return;
      // Finds out now whether the setup fits this pack.
      Battle(_pack!, seed: chosen.seed, setup: chosen.setup);
      _testSetup = chosen;
      _seed = chosen.seed;
    });
  }

  Future<BattleScript?> _askWhich(List<BattleScript> scripts) =>
      showDialog<BattleScript>(
        context: context,
        builder: (context) => CompactDialog(
          title: 'Start from which script?',
          actions: [
            TextButton(
              style: touchable,
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (index, script) in scripts.indexed)
                  OutlinedButton(
                    style: touchable,
                    autofocus: index == 0,
                    onPressed: () => Navigator.pop(context, script),
                    child: Text(script.id),
                  ),
              ],
            ),
          ),
        ),
      );

  Future<void> _chooseSeed() async {
    final seed = await showSeedDialog(context, seed: _seed, action: 'Use seed');
    if (seed != null && mounted) setState(() => _seed = seed);
  }

  Future<void> _play() => _enter(
    BattleSession(
      _pack!,
      seed: _seed,
      setup: _testSetup?.setup ?? const BattleSetup(),
    ),
    _packJson,
    _testSetup?.id ?? '',
  );

  Future<void> _resume() async {
    final saved = widget.saves.read();
    if (saved == null) return;
    await _try('The saved battle cannot be continued', () {
      final SavedBattle(:pack, :script) = SavedBattle.fromText(saved);
      final session = BattleSession.resume(_playable(pack), script);
      unawaited(_enter(session, pack, script.id));
    });
  }

  Future<void> _enter(BattleSession session, Json pack, String script) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _BattlePage(
          session: session,
          pack: pack,
          script: script,
          saves: widget.saves,
          skins: _skins,
          folder: _folder,
        ),
      ),
    );
    if (mounted) setState(() => _hasSave = widget.saves.read() != null);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _skins,
        builder: (context, _) {
          final pack = _pack;
          if (pack == null || _skins.skin == null) {
            return Center(
              child: _refusal == null
                  ? const CircularProgressIndicator()
                  : Text(_refusal!),
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: _choices(context, pack),
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget _choices(BuildContext context, Pack pack) {
    final theme = Theme.of(context).textTheme;
    Widget row(String label, String value, List<Widget> buttons) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(width: 56, child: Text(label)),
          SizedBox(
            width: 250,
            child: Text(value, key: ValueKey(label), style: theme.titleMedium),
          ),
          ...buttons,
        ],
      ),
    );
    Widget button(String label, VoidCallback onPressed) => OutlinedButton(
      style: touchable,
      onPressed: onPressed,
      child: Text(label),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Prometheus player', style: theme.headlineSmall),
        const SizedBox(height: 8),
        row('Battle', pack.name, [
          button('Open pack', () => unawaited(_choosePack())),
          button('Reference battle', () => unawaited(_openReference())),
        ]),
        row('Start', _testSetup?.id ?? 'From the beginning', [
          button('Test setup', () => unawaited(_chooseTestSetup())),
          if (_testSetup != null)
            button('Remove setup', () => setState(() => _testSetup = null)),
        ]),
        row('Seed', '$_seed', [
          button('Change seed', () => unawaited(_chooseSeed())),
        ]),
        row('Skin', _skins.skin!.name, [
          SkinPicker(skins: _skins, folder: _folder),
        ]),
        SkinMessages(skin: _skins.skin!, pack: pack),
        if (_refusal case final refusal?)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              refusal,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              style: touchable,
              autofocus: true,
              onPressed: () => unawaited(_play()),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start battle'),
            ),
            if (_hasSave)
              FilledButton.icon(
                style: touchable,
                onPressed: () => unawaited(_resume()),
                icon: const Icon(Icons.history),
                label: const Text('Continue saved battle'),
              ),
          ],
        ),
      ],
    );
  }
}

/// Plays one battle, which it then owns, and keeps it for later after every
/// action.
class _BattlePage extends StatefulWidget {
  const _BattlePage({
    required this.session,
    required this.pack,
    required this.script,
    required this.saves,
    required this.skins,
    required this.folder,
  });

  final BattleSession session;
  final Json pack;

  /// The test setup in use, or nothing.
  final String script;
  final SaveSlot saves;
  final SkinChoice skins;
  final String folder;

  @override
  State<_BattlePage> createState() => _BattlePageState();
}

class _BattlePageState extends State<_BattlePage> {
  late int _kept = widget.session.commands.length;
  bool _hasWarned = false;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_keep);
  }

  @override
  void dispose() {
    widget.session.dispose();
    super.dispose();
  }

  void _keep() {
    final session = widget.session;
    final commands = session.commands;
    if (commands.length == _kept) return;
    _kept = commands.length;
    // Starting again keeps the old battle until something is decided.
    if (commands.isEmpty) return;
    final script = BattleScript(
      id: widget.script,
      seed: session.seed,
      setup: session.setup,
      commands: commands,
    );
    try {
      widget.saves.write(SavedBattle(widget.pack, script).text);
    } catch (_) {
      if (_hasWarned) return;
      _hasWarned = true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This battle cannot be kept for later on this device.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: BattleView(
        session: widget.session,
        skins: widget.skins,
        folder: widget.folder,
        logName: widget.script.isEmpty ? null : widget.script,
        leaveLabel: 'Leave battle',
        onLeave: () => Navigator.pop(context),
      ),
    ),
  );
}
