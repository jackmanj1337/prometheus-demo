import 'package:web/web.dart' as web;

import 'save_slot.dart';

SaveSlot openSaveSlot() => const BrowserSaveSlot();

/// Keeps the battle in this browser on this device.
final class BrowserSaveSlot implements SaveSlot {
  const BrowserSaveSlot();

  static const _key = 'prometheus-battle';

  @override
  String? read() {
    try {
      return web.window.localStorage.getItem(_key);
    } catch (_) {
      // Storage can be turned off in the browser's settings.
      return null;
    }
  }

  @override
  void write(String text) => web.window.localStorage.setItem(_key, text);
}
