import 'package:material_ui/material_ui.dart';

import 'src/editor_page.dart';

/// Starts the editor, opening the pack named as the first argument if any.
void main(List<String> arguments) =>
    runApp(EditorApp(openPath: arguments.firstOrNull));
