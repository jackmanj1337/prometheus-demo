import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_play/play.dart';

/// Plays the working copy as it is now, with the player app's own battle view.
/// Returning leaves the editor untouched.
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
  late BattleSession _session = BattleSession(widget.pack);

  /// The test setup in use, or nothing.
  String? _script;
  final _pads = openPads();

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  void _return() => Navigator.pop(context);

  Future<void> _chooseTestSetup() async {
    try {
      final file = await pickJsonFile(
        context,
        title: 'Open action scripts',
        folder: widget.folder,
      );
      if (file == null) return;
      final text = await file.readText();
      if (!mounted) return;
      final chosen = await chooseTestSetup(
        context,
        text: text,
        pack: widget.pack,
      );
      if (chosen == null || !mounted) return;
      final old = _session;
      setState(() {
        _session = BattleSession(
          widget.pack,
          seed: chosen.seed,
          setup: chosen.setup,
        );
        _script = chosen.id;
      });
      // The old battle view lets go of it only once this frame is built.
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    } catch (error) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('This file has no test setup to use'),
          content: Text(reasonFor(error)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(
        'Preview: ${widget.pack.name}${_script == null ? '' : ', $_script'}',
      ),
      actions: [
        TextButton.icon(
          onPressed: () => unawaited(_chooseTestSetup()),
          icon: const Icon(Icons.science_outlined),
          label: const Text('Test setup'),
        ),
        const SizedBox(width: 12),
        FilledButton.icon(
          onPressed: _return,
          icon: const Icon(Icons.edit),
          label: const Text('Return to editor'),
        ),
        const SizedBox(width: 12),
      ],
    ),
    body: ControlScope(
      pads: _pads,
      child: BattleView(
        key: ObjectKey(_session),
        session: _session,
        logName: _script,
        skins: widget.skins,
        folder: widget.folder,
        leaveLabel: 'Return to editor',
        onLeave: _return,
      ),
    ),
  );
}
