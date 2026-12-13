import 'dart:convert';
import 'dart:io';

import 'package:prometheus_battle/battle.dart';

const _usage = 'Usage: check_pack <pack.json>';

/// Prints a pack's problems as JSON.
///
/// Exits with 0 when the pack can be played, 1 when it has problems or is not
/// valid JSON, 2 when the file cannot be read and 64 for wrong arguments.
void main(List<String> arguments) {
  if (arguments.length != 1) {
    stderr.writeln(_usage);
    exitCode = 64;
    return;
  }
  final Json report;
  try {
    final check = checkPack(
      jsonDecode(File(arguments.single).readAsStringSync()),
    );
    report = check.toJson();
    if (!check.isPlayable) exitCode = 1;
  } on FormatException catch (error) {
    _print({
      'opens_for_editing': false,
      'problems': const <Object?>[],
      'error': 'Not valid JSON: ${error.message}',
    });
    exitCode = 1;
    return;
  } on FileSystemException catch (error) {
    stderr.writeln('Cannot read the pack: ${error.message}');
    exitCode = 2;
    return;
  }
  _print(report);
}

void _print(Json report) =>
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
