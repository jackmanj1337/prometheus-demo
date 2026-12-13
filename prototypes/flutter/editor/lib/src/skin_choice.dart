import 'package:flutter/foundation.dart';
import 'package:prometheus_board/board.dart';

import 'files.dart';

/// The skin in use and the ones on offer, shared by editing and preview.
final class SkinChoice extends ChangeNotifier {
  Skin? _skin;
  final List<({String label, SkinFiles files, String path})> _options = [
    for (final name in SuppliedSkinFiles.names)
      (
        label: name.replaceFirst('.json', ''),
        files: const SuppliedSkinFiles(),
        path: name,
      ),
  ];
  int _current = 0;

  /// Null only until the first skin has loaded.
  Skin? get skin => _skin;
  List<String> get labels => [for (final option in _options) option.label];
  int get current => _current;

  /// Changes skin. If it cannot load, keeps the old one and throws.
  Future<void> choose(int index) async {
    final option = _options[index];
    final skin = await Skin.load(option.files, option.path);
    _skin = skin;
    _current = index;
    notifyListeners();
  }

  /// Adds a skin file from this computer and changes to it.
  Future<void> addFile(String path) async {
    final name = fileNameOf(path);
    _options.add((
      label: name,
      files: FolderSkinFiles(folderOf(path)),
      path: name,
    ));
    try {
      await choose(_options.length - 1);
    } catch (_) {
      _options.removeLast();
      rethrow;
    }
  }
}
