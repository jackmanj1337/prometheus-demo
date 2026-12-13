import 'dart:io';

import 'package:flutter/widgets.dart';

import 'file_dialog.dart';
import 'files.dart';
import 'platform_files.dart';

/// Whether a skin file can bring the images beside it.
const canOpenSkinFiles = true;

/// Where file dialogs start.
String startFolder() => Directory.current.path;

/// Asks for a JSON file. Returns null when cancelled.
Future<PickedFile?> pickJsonFile(
  BuildContext context, {
  required String title,
  required String folder,
}) async {
  final path = await showFileDialog(context, title: title, folder: folder);
  if (path == null) return null;
  return PickedFile(
    name: fileNameOf(path),
    folder: folderOf(path),
    readText: () async => File(path).readAsStringSync(),
  );
}

/// Asks where to save [text] and says what happened, or returns null when
/// cancelled.
Future<String?> saveJsonFile(
  BuildContext context, {
  required String title,
  required String folder,
  required String name,
  required String text,
}) async {
  final path = await showFileDialog(
    context,
    title: title,
    folder: folder,
    saveAs: name,
  );
  if (path == null) return null;
  try {
    writeFileSafely(path, text);
    return 'Saved to $path';
  } on FileSystemException catch (error) {
    return 'Not saved: ${error.message}';
  }
}
