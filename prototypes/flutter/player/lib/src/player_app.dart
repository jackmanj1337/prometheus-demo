import 'package:material_ui/material_ui.dart';
import 'package:prometheus_play/play.dart';

import 'start_page.dart';

class PlayerApp extends StatelessWidget {
  const PlayerApp({
    this.openPath,
    this.pads = const NoPads(),
    this.saves = const NoSaveSlot(),
    super.key,
  });

  /// A pack to open at the start.
  final String? openPath;

  /// Where controller input comes from.
  final PadSource pads;

  /// Where a battle is kept for later.
  final SaveSlot saves;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Prometheus player',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: const Color(0xff2f6f8f),
      brightness: Brightness.dark,
      // The default focus tint is too faint to follow with a controller.
      focusColor: const Color(0x66ffffff),
      filledButtonTheme: const FilledButtonThemeData(style: _focusRing),
      outlinedButtonTheme: const OutlinedButtonThemeData(style: _focusRing),
      textButtonTheme: const TextButtonThemeData(style: _focusRing),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    ),
    builder: (_, child) => ControlScope(pads: pads, child: child!),
    home: StartPage(openPath: openPath, saves: saves),
  );
}

const _focusRing = ButtonStyle(
  side: WidgetStateProperty.fromMap({
    WidgetState.focused: BorderSide(color: Color(0xffffd400), width: 3),
  }),
);
