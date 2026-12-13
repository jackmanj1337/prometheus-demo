import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_board/board.dart';

import 'working_copy.dart';

/// Opens the pack at [path]. Throws a [FormatException] or a
/// [FileSystemException] with a message for the author.
WorkingCopy openPack(String path) {
  final Object? json;
  try {
    json = jsonDecode(File(path).readAsStringSync());
  } on FormatException catch (error) {
    throw FormatException('This file is not valid JSON: ${error.message}');
  }
  final problem = findFormatProblem(json);
  if (problem != null) throw FormatException('$problem');
  return WorkingCopy(jsonObject(json));
}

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
