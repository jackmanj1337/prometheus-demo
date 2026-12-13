import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_board/board.dart';

/// Reads the pack file at [path], which may still have problems that block
/// play. Throws a [FormatException] or a [FileSystemException] when it cannot
/// open. [reasonFor] gives the message to show.
Json readPackFile(String path) {
  final json = readJsonFile(path);
  final problem = findFormatProblem(json);
  if (problem != null) throw FormatException('$problem');
  return jsonObject(json);
}

Object? readJsonFile(String path) {
  try {
    return jsonDecode(File(path).readAsStringSync());
  } on FormatException catch (error) {
    throw FormatException('This file is not valid JSON: ${error.message}');
  }
}

/// What to tell a person about [error].
String reasonFor(Object error) => switch (error) {
  FormatException(:final message) ||
  FileSystemException(:final message) => message,
  _ => '$error',
};

/// Replaces [path] only after the new text is completely written, so a failed
/// save leaves the old file intact.
void writeFileSafely(String path, String text) {
  final partial = File('$path.partial');
  try {
    partial.writeAsStringSync(text, flush: true);
    partial.renameSync(path);
  } on FileSystemException {
    if (partial.existsSync()) partial.deleteSync();
    rethrow;
  }
}

String folderOf(String path) => File(path).absolute.parent.path;

String fileNameOf(String path) =>
    path.substring(path.lastIndexOf(RegExp(r'[/\\]')) + 1);

/// A skin file on this computer, with its images beside it.
final class FolderSkinFiles implements SkinFiles {
  const FolderSkinFiles(this.folder);
  final String folder;

  @override
  Future<Uint8List> read(String path) => File('$folder/$path').readAsBytes();
}
