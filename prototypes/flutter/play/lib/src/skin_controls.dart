import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_board/board.dart';

import 'file_dialog.dart';
import 'skin_choice.dart';

/// Changes skin, including to a skin file on this computer.
class SkinPicker extends StatelessWidget {
  const SkinPicker({required this.skins, required this.folder, super.key});

  final SkinChoice skins;

  /// Where the file dialog starts.
  final String folder;

  static const _openFile = -1;

  Future<void> _choose(BuildContext context, int index) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (index != _openFile) return await skins.choose(index);
      final path = await showFileDialog(
        context,
        title: 'Open a skin file',
        folder: folder,
      );
      if (path != null) await skins.addFile(path);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('The skin was not changed. $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => DropdownButton<int>(
    key: const ValueKey('skin'),
    value: skins.current,
    underline: const SizedBox.shrink(),
    items: [
      for (final (index, label) in skins.labels.indexed)
        DropdownMenuItem(value: index, child: Text(label)),
      const DropdownMenuItem(value: _openFile, child: Text('Open skin file…')),
    ],
    onChanged: (index) => _choose(context, index!),
  );
}

/// Says which looks are missing. Play and editing carry on.
class SkinMessages extends StatelessWidget {
  const SkinMessages({required this.skin, required this.pack, super.key});

  final Skin skin;
  final Pack pack;

  @override
  Widget build(BuildContext context) {
    final messages = skin.messagesFor(pack);
    if (messages.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: const Color(0xffffe08a),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(
        '${messages.join('. ')}. A placeholder is shown instead.',
        style: const TextStyle(color: Color(0xff3d2e00)),
      ),
    );
  }
}
