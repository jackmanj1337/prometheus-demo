import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'pad.dart';

/// Browsers can leave controllers out, above all on pages without HTTPS.
PadSource openPads() => (web.window.navigator as JSObject).has('getGamepads')
    ? const BrowserPads()
    : const NoPads();

/// Controllers through the browser's Gamepad API, which hides each one until a
/// button on it is pressed.
final class BrowserPads implements PadSource {
  const BrowserPads();

  @override
  Set<PadButton> read() {
    final held = <PadButton>{};
    for (final pad in web.window.navigator.getGamepads().toDart) {
      // Without the standard layout, button numbers mean nothing.
      if (pad == null || !pad.connected || pad.mapping != 'standard') continue;
      final buttons = pad.buttons.toDart;
      for (final (number, button) in _buttons) {
        if (number < buttons.length && buttons[number].pressed) {
          held.add(button);
        }
      }
      final axes = pad.axes.toDart;
      if (axes.length >= 2) {
        final direction = stickDirection(
          axes[0].toDartDouble,
          axes[1].toDartDouble,
        );
        if (direction != null) held.add(direction);
      }
    }
    return held;
  }

  @override
  void dispose() {}

  static const _buttons = [
    (0, PadButton.accept),
    (1, PadButton.cancel),
    (4, PadButton.previous),
    (5, PadButton.next),
    (9, PadButton.menu),
    (12, PadButton.up),
    (13, PadButton.down),
    (14, PadButton.left),
    (15, PadButton.right),
  ];
}
