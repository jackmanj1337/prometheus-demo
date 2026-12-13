import 'dart:convert';
import 'dart:js_interop';

import 'package:prometheus_battle/battle.dart';

@JS('runScripts')
external set _runScripts(JSFunction value);

/// The headless runner for a web page. `browser.py check` compiles it and calls
/// `runScripts`, which returns every log by script ID.
void main() => _runScripts = (String pack, String scripts) {
  final read = Pack.fromJson(jsonObject(jsonDecode(pack)));
  return jsonEncode({
    for (final json in jsonDecode(scripts) as List)
      if (BattleScript.fromJson(jsonObject(json)) case final script)
        script.id: runScript(read, script),
  });
}.toJS;
