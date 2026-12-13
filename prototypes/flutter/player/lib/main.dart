import 'package:material_ui/material_ui.dart';
import 'package:prometheus_play/play.dart';

import 'src/player_app.dart';

/// Starts the player app with the pack named as the first argument, or with
/// the reference battle.
void main(List<String> arguments) => runApp(
  PlayerApp(
    openPath: arguments.firstOrNull,
    pads: openPads(),
    saves: openSaveSlot(),
  ),
);
