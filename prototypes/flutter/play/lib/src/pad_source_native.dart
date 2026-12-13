import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'pad.dart';

/// Reads controllers through the operating system, without a Flutter plugin.
/// Plugins with native code cannot be built on Windows without Developer Mode.
PadSource openPads() {
  if (Platform.isWindows) return XInputPads.open() ?? const NoPads();
  if (Platform.isLinux) return JoystickPads();
  return const NoPads();
}

/// XINPUT_STATE from the Windows SDK.
final class _XInputState extends Struct {
  @Uint32()
  external int packet;
  @Uint16()
  external int buttons;
  @Uint8()
  external int leftTrigger;
  @Uint8()
  external int rightTrigger;
  @Int16()
  external int leftX;
  @Int16()
  external int leftY;
  @Int16()
  external int rightX;
  @Int16()
  external int rightY;
}

/// Xbox-compatible controllers on Windows.
final class XInputPads implements PadSource {
  XInputPads._(this._getState);

  static XInputPads? open() {
    try {
      return XInputPads._(
        DynamicLibrary.open('xinput1_4.dll').lookupFunction<
          Uint32 Function(Uint32, Pointer<_XInputState>),
          int Function(int, Pointer<_XInputState>)
        >('XInputGetState'),
      );
    } on ArgumentError {
      return null;
    }
  }

  static const _slots = 4;

  /// Asking an empty slot is slow, so each is only tried now and then.
  static const _readsBetweenSearches = 120;

  final int Function(int slot, Pointer<_XInputState> state) _getState;
  final Pointer<_XInputState> _state = calloc<_XInputState>();
  final Set<int> _connected = {};
  int _reads = 0;

  @override
  Set<PadButton> read() {
    final search = _reads++ % _readsBetweenSearches == 0;
    final held = <PadButton>{};
    for (var slot = 0; slot < _slots; slot++) {
      if (!search && !_connected.contains(slot)) continue;
      if (_getState(slot, _state) != 0) {
        _connected.remove(slot);
        continue;
      }
      _connected.add(slot);
      final state = _state.ref;
      held.addAll(xInputButtons(state.buttons, state.leftX, state.leftY));
    }
    return held;
  }

  @override
  void dispose() => calloc.free(_state);
}

/// Reads XInput's button bits and left stick, whose y axis points up.
Set<PadButton> xInputButtons(int bits, int x, int y) => {
  for (final (bit, button) in const [
    (0x0001, PadButton.up),
    (0x0002, PadButton.down),
    (0x0004, PadButton.left),
    (0x0008, PadButton.right),
    (0x0010, PadButton.menu),
    (0x0100, PadButton.previous),
    (0x0200, PadButton.next),
    (0x1000, PadButton.accept),
    (0x2000, PadButton.cancel),
  ])
    if (bits & bit != 0) button,
  ?stickDirection(x / 32768, -y / 32768),
};

/// Controllers on Linux, through the kernel's joystick devices.
final class JoystickPads implements PadSource {
  static const _readsBetweenSearches = 120;

  final Map<String, (JoystickState, StreamSubscription<List<int>>)> _open = {};
  int _reads = 0;

  @override
  Set<PadButton> read() {
    if (_reads++ % _readsBetweenSearches == 0) _search();
    return {for (final (state, _) in _open.values) ...state.held};
  }

  void _search() {
    for (var slot = 0; slot < 4; slot++) {
      final path = '/dev/input/js$slot';
      if (_open.containsKey(path) ||
          FileSystemEntity.typeSync(path) == FileSystemEntityType.notFound) {
        continue;
      }
      final state = JoystickState();
      void close() => _open.remove(path);
      _open[path] = (
        state,
        File(path).openRead().listen(
          state.add,
          onDone: close,
          onError: (Object _) => close(),
          cancelOnError: true,
        ),
      );
    }
  }

  @override
  void dispose() {
    for (final (_, subscription) in _open.values) {
      unawaited(subscription.cancel());
    }
    _open.clear();
  }
}

/// Follows the kernel's 8-byte joystick events: a time, a value, a type and a
/// number. Numbers follow the kernel's driver for Xbox controllers.
final class JoystickState {
  final List<int> _bytes = [];
  final Set<int> _buttons = {};
  final Map<int, int> _axes = {};

  void add(List<int> bytes) {
    _bytes.addAll(bytes);
    while (_bytes.length >= 8) {
      final event = ByteData.sublistView(
        Uint8List.fromList(_bytes.sublist(0, 8)),
      );
      _bytes.removeRange(0, 8);
      final value = event.getInt16(4, Endian.host);
      final number = event.getUint8(7);
      // The top bit only marks the state sent when the device opens.
      switch (event.getUint8(6) & 0x7f) {
        case 1 when value == 0:
          _buttons.remove(number);
        case 1:
          _buttons.add(number);
        case 2:
          _axes[number] = value;
      }
    }
  }

  Set<PadButton> get held => {
    for (final (number, button) in const [
      (0, PadButton.accept),
      (1, PadButton.cancel),
      (4, PadButton.previous),
      (5, PadButton.next),
      (7, PadButton.menu),
    ])
      if (_buttons.contains(number)) button,
    // The left stick, then the direction pad.
    for (final (x, y) in const [(0, 1), (6, 7)])
      ?stickDirection((_axes[x] ?? 0) / 32768, (_axes[y] ?? 0) / 32768),
  };
}
