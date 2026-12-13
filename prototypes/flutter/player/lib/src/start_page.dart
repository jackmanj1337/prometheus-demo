import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_play/play.dart';

/// Chooses a pack, a seed and a skin, then starts the battle.
class StartPage extends StatefulWidget {
  const StartPage({this.openPath, super.key});

  final String? openPath;

  @override
  State<StartPage> createState() => _StartPageState();
}

class _StartPageState extends State<StartPage> {
  final _skins = SkinChoice();
  Pack? _pack;
  String _folder = Directory.current.path;
  int _seed = 1;

  /// A starting state for testing, from a file of action scripts.
  BattleScript? _testSetup;

  /// Why the last file was refused.
  String? _refusal;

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
    if (widget.openPath case final path?) await _openPack(path);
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

  Future<void> _openPack(String path) =>
      _try('${fileNameOf(path)} cannot be played', () {
        _use(readPackFile(path));
        _folder = folderOf(path);
      });

  void _use(Json json) {
    final check = checkPack(json);
    if (!check.isPlayable) {
      throw FormatException(
        check.problems.map((problem) => '$problem').join('\n'),
      );
    }
    if (Battle.refusalFor(check.pack!) case final refusal?) {
      throw FormatException(refusal);
    }
    _pack = check.pack;
    _testSetup = null;
  }

  Future<void> _choosePack() async {
    final path = await showFileDialog(
      context,
      title: 'Open a pack',
      folder: _folder,
    );
    if (path != null) await _openPack(path);
  }

  Future<void> _chooseTestSetup() async {
    final path = await showFileDialog(
      context,
      title: 'Open action scripts',
      folder: _folder,
    );
    if (path == null) return;
    await _try('${fileNameOf(path)} has no test setup to use', () async {
      final scripts = [
        for (final json in readJsonFile(path) as List<Object?>)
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

  Future<void> _play() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => _BattlePage(
        pack: _pack!,
        seed: _seed,
        testSetup: _testSetup,
        skins: _skins,
        folder: _folder,
      ),
    ),
  );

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
        FilledButton.icon(
          style: touchable,
          autofocus: true,
          onPressed: () => unawaited(_play()),
          icon: const Icon(Icons.play_arrow),
          label: const Text('Start battle'),
        ),
      ],
    );
  }
}

class _BattlePage extends StatefulWidget {
  const _BattlePage({
    required this.pack,
    required this.seed,
    required this.testSetup,
    required this.skins,
    required this.folder,
  });

  final Pack pack;
  final int seed;
  final BattleScript? testSetup;
  final SkinChoice skins;
  final String folder;

  @override
  State<_BattlePage> createState() => _BattlePageState();
}

class _BattlePageState extends State<_BattlePage> {
  late final _session = BattleSession(
    widget.pack,
    seed: widget.seed,
    setup: widget.testSetup?.setup ?? const BattleSetup(),
  );

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: BattleView(
        session: _session,
        skins: widget.skins,
        folder: widget.folder,
        logName: widget.testSetup?.id,
        leaveLabel: 'Leave battle',
        onLeave: () => Navigator.pop(context),
      ),
    ),
  );
}
