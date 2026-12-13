import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';

import 'compact_dialog.dart';
import 'skin_choice.dart';
import 'skin_controls.dart';

enum MenuChoice { endTurn, saveLog, events, restart, speed, leave }

/// Offers what is not about one unit. Returns null when closed.
Future<MenuChoice?> showBattleMenu(
  BuildContext context, {
  required bool canEndTurn,
  required bool isFast,
  required String leaveLabel,
  required SkinChoice skins,
  required String folder,
}) {
  final items = [
    if (canEndTurn) (MenuChoice.endTurn, Icons.skip_next, 'End turn'),
    (MenuChoice.saveLog, Icons.save_alt, 'Save log'),
    (MenuChoice.events, Icons.list, 'Show events'),
    (MenuChoice.restart, Icons.replay, 'Restart'),
    (MenuChoice.speed, Icons.speed, isFast ? 'Speed: fast' : 'Speed: normal'),
    (MenuChoice.leave, Icons.logout, leaveLabel),
  ];
  return showDialog<MenuChoice>(
    context: context,
    builder: (context) => CompactDialog(
      title: 'Battle menu',
      actions: [
        TextButton(
          style: touchable,
          onPressed: () => Navigator.pop(context),
          child: const Text('Back to battle'),
        ),
      ],
      child: SingleChildScrollView(
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (index, (choice, icon, label)) in items.indexed)
              SizedBox(
                width: 210,
                child: FilledButton.tonalIcon(
                  style: touchable,
                  autofocus: index == 0,
                  onPressed: () => Navigator.pop(context, choice),
                  icon: Icon(icon),
                  label: Text(label),
                ),
              ),
            Material(
              type: MaterialType.transparency,
              child: ListenableBuilder(
                listenable: skins,
                builder: (_, _) => SkinPicker(skins: skins, folder: folder),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Whether to end the turn although [ready] units could still act.
Future<bool> askToEndTurn(BuildContext context, List<BattleUnit> ready) async {
  final names = ready.map((unit) => unit.definition.name).join(', ');
  final ends = await showDialog<bool>(
    context: context,
    builder: (context) => CompactDialog(
      title: 'End the turn?',
      actions: [
        TextButton(
          style: touchable,
          onPressed: () => Navigator.pop(context),
          child: const Text('Keep playing'),
        ),
        FilledButton(
          style: touchable,
          autofocus: true,
          onPressed: () => Navigator.pop(context, true),
          child: const Text('End anyway'),
        ),
      ],
      child: Text('Still able to act: $names.'),
    ),
  );
  return ends ?? false;
}
