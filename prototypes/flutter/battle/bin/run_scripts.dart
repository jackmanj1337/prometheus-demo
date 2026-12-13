import 'dart:convert';
import 'dart:io';

import 'package:prometheus_battle/battle.dart';

const _usage = 'Usage: run_scripts <pack.json> <scripts.json> <output folder>';

/// Writes one log per script. Exits with 0 only when every script ran.
void main(List<String> arguments) {
  if (arguments.length != 3) {
    stderr.writeln(_usage);
    exitCode = 64;
    return;
  }
  final [packPath, scriptsPath, outputPath] = arguments;
  final Pack pack;
  final List<Object?> scripts;
  try {
    pack = Pack.fromJson(jsonObject(_read(packPath)));
    scripts = _read(scriptsPath) as List<Object?>;
    Directory(outputPath).createSync(recursive: true);
  } catch (error) {
    stderr.writeln('Cannot start: $error');
    exitCode = 1;
    return;
  }

  var written = 0;
  const encoder = JsonEncoder.withIndent('  ');
  for (final (index, json) in scripts.indexed) {
    try {
      final script = BattleScript.fromJson(jsonObject(json));
      if (!RegExp(r'^\w[\w.-]*$').hasMatch(script.id)) {
        throw FormatException(
          'Script ID is not a safe file name: ${script.id}',
        );
      }
      final log = encoder.convert(runScript(pack, script));
      File('$outputPath/${script.id}.json').writeAsStringSync('$log\n');
      written++;
    } catch (error) {
      stderr.writeln('Script $index did not run: $error');
      exitCode = 1;
    }
  }
  stdout.writeln('$written of ${scripts.length} logs written to $outputPath');
}

Object? _read(String path) => jsonDecode(File(path).readAsStringSync());
