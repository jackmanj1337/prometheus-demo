import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'compact_dialog.dart';
import 'files.dart';

/// Asks for a JSON file to open, or a place to save when [saveAs] gives a
/// name. Returns its path, or null when cancelled.
///
/// This is drawn by the app instead of the system because Flutter plugins can
/// only be built on Windows with Developer Mode turned on.
Future<String?> showFileDialog(
  BuildContext context, {
  required String title,
  required String folder,
  String? saveAs,
}) => showDialog<String>(
  context: context,
  builder: (_) => _FileDialog(title: title, folder: folder, saveAs: saveAs),
);

class _FileDialog extends StatefulWidget {
  const _FileDialog({required this.title, required this.folder, this.saveAs});

  final String title;
  final String folder;
  final String? saveAs;

  @override
  State<_FileDialog> createState() => _FileDialogState();
}

class _FileDialogState extends State<_FileDialog> {
  late final _folderText = TextEditingController();
  late final _nameText = TextEditingController(text: widget.saveAs);
  String _folder = '';
  List<String> _folders = const [];
  List<String> _files = const [];
  String? _error;

  /// A file that Save would replace, once the author has been asked.
  String? _replacing;

  bool get _isSaving => widget.saveAs != null;

  @override
  void initState() {
    super.initState();
    _show(widget.folder);
  }

  @override
  void dispose() {
    _folderText.dispose();
    _nameText.dispose();
    super.dispose();
  }

  void _show(String folder) {
    final directory = Directory(folder).absolute;
    final folders = <String>[];
    final files = <String>[];
    try {
      for (final entry in directory.listSync()) {
        if (entry is Directory) {
          folders.add(entry.path);
        } else if (entry.path.toLowerCase().endsWith('.json')) {
          files.add(entry.path);
        }
      }
    } on FileSystemException catch (error) {
      setState(() => _error = 'Cannot open this folder: ${error.message}');
      return;
    }
    int byName(String a, String b) =>
        fileNameOf(a).toLowerCase().compareTo(fileNameOf(b).toLowerCase());
    setState(() {
      _folder = directory.path;
      _folderText.text = directory.path;
      _folders = folders..sort(byName);
      _files = files..sort(byName);
      _error = null;
      _replacing = null;
    });
  }

  /// Follows a typed path to a folder or a file.
  void _go(String path) {
    if (File(path).existsSync() && !_isSaving) {
      Navigator.pop(context, File(path).absolute.path);
    } else {
      _show(path);
    }
  }

  void _pick(String path) {
    if (_isSaving) {
      setState(() {
        _nameText.text = fileNameOf(path);
        _replacing = null;
      });
    } else {
      Navigator.pop(context, path);
    }
  }

  void _save() {
    var name = _nameText.text.trim();
    if (name.isEmpty || name.contains(RegExp(r'[<>:"/\\|?*]'))) {
      setState(() => _error = 'Enter a file name without < > : " / \\ | ? *');
      return;
    }
    if (!name.toLowerCase().endsWith('.json')) name = '$name.json';
    final path = '$_folder${Platform.pathSeparator}$name';
    if (File(path).existsSync() && _replacing != path) {
      setState(() => _replacing = path);
      return;
    }
    Navigator.pop(context, path);
  }

  @override
  Widget build(BuildContext context) {
    final replacing = _replacing;
    return CompactDialog(
      title: widget.title,
      width: 660,
      actions: [
        TextButton(
          style: touchable,
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (_isSaving)
          FilledButton(
            style: touchable,
            autofocus: true,
            onPressed: _save,
            child: Text(replacing == null ? 'Save' : 'Replace'),
          ),
      ],
      child: SizedBox(
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Parent folder',
                  onPressed: () => _show(Directory(_folder).parent.path),
                  icon: const Icon(Icons.arrow_upward),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const ValueKey('folder'),
                    controller: _folderText,
                    onSubmitted: _go,
                    decoration: InputDecoration(
                      labelText: _isSaving ? 'Folder' : 'Folder or file',
                      helperText: 'Type or paste a path, then press Enter',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Material(
                type: MaterialType.transparency,
                child: ListView(
                  children: [
                    for (final (index, path) in [
                      ..._folders,
                      ..._files,
                    ].indexed)
                      ListTile(
                        dense: true,
                        // Gives a controller somewhere to start.
                        autofocus: index == 0 && !_isSaving,
                        leading: Icon(
                          index < _folders.length
                              ? Icons.folder
                              : Icons.description_outlined,
                        ),
                        title: Text(fileNameOf(path)),
                        onTap: () =>
                            index < _folders.length ? _show(path) : _pick(path),
                      ),
                    if (_folders.isEmpty && _files.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No folders or JSON files here.'),
                      ),
                  ],
                ),
              ),
            ),
            if (_isSaving)
              TextField(
                key: const ValueKey('file name'),
                controller: _nameText,
                onChanged: (_) => setState(() => _replacing = null),
                onSubmitted: (_) => _save(),
                decoration: const InputDecoration(labelText: 'File name'),
              ),
            if (_error ?? _replacingMessage(replacing) case final message?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String? _replacingMessage(String? path) =>
      path == null ? null : '${fileNameOf(path)} already exists. Replace it?';
}
