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
  late final _session = BattleSession(widget.pack);
  final _pads = openPads();

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  void _return() => Navigator.pop(context);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text('Preview: ${widget.pack.name}'),
      actions: [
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
        session: _session,
        skins: widget.skins,
        folder: widget.folder,
        leaveLabel: 'Return to editor',
        onLeave: _return,
      ),
    ),
  );
}
