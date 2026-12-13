import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';

import 'compact_dialog.dart';
import 'files.dart';

/// Asks which of the action scripts in [text] to start from. Only its seed and
/// starting state are used: the player still gives the commands.
///
/// Returns null when cancelled, and throws a [FormatException] when the file holds no scripts or
/// the chosen setup does not fit [pack].
Future<BattleScript?> chooseTestSetup(
  BuildContext context, {
  required String text,
  required Pack pack,
}) async {
  final scripts = _readScripts(text);
  final chosen = await showDialog<BattleScript>(
    context: context,
    builder: (context) => CompactDialog(
      title: 'Start from which script?',
      actions: [
        TextButton(
          style: touchable,
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
      child: SingleChildScrollView(
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (index, script) in scripts.indexed)
              OutlinedButton(
                style: touchable,
                autofocus: index == 0,
                onPressed: () => Navigator.pop(context, script),
                child: Text(script.id),
              ),
          ],
        ),
      ),
    ),
  );
  if (chosen == null) return null;
  Battle(pack, seed: chosen.seed, setup: chosen.setup);
  return chosen;
}

List<BattleScript> _readScripts(String text) {
  try {
    return [
      for (final json in parseJson(text) as List<Object?>)
        BattleScript.fromJson(jsonObject(json)),
    ];
  } on TypeError {
    throw const FormatException('It is not a list of action scripts');
  }
}
