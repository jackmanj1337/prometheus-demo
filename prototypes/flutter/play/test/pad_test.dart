import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:prometheus_play/src/pad.dart';
import 'package:prometheus_play/src/pad_source_native.dart';

void main() {
  test('a press counts once, and only held directions repeat', () {
    final presses = PadPresses();
    var accepts = 0;
    var downs = 0;
    for (var read = 0; read < 60; read++) {
      final pressed = presses.update({PadButton.accept, PadButton.down});
      if (pressed.contains(PadButton.accept)) accepts++;
      if (pressed.contains(PadButton.down)) downs++;
    }
    expect(accepts, 1);
    expect(downs, 7);
    expect(presses.update({}), isEmpty);
    expect(presses.update({PadButton.accept}), [PadButton.accept]);
  });

  test('a stick gives one direction, and nothing near its centre', () {
    expect(stickDirection(0.3, -0.3), isNull);
    expect(stickDirection(0.6, -0.9), PadButton.up);
    expect(stickDirection(-0.9, 0.6), PadButton.left);
  });

  test('XInput bits and axes are read, with up as positive', () {
    expect(xInputButtons(0x1000 | 0x0010, 0, 0), {
      PadButton.accept,
      PadButton.menu,
    });
    expect(xInputButtons(0x0002, 0, 0), {PadButton.down});
    expect(xInputButtons(0, 0, 32767), {PadButton.up});
    expect(xInputButtons(0, -32768, 0), {PadButton.left});
  });

  test('Linux joystick events are followed, also when split', () {
    Uint8List event(int value, int type, int number) =>
        (ByteData(8)
              ..setInt16(4, value, Endian.host)
              ..setUint8(6, type)
              ..setUint8(7, number))
            .buffer
            .asUint8List();
    final state = JoystickState()
      ..add(event(0, 0x81, 0))
      ..add([...event(1, 1, 0), ...event(-32767, 2, 7)]);
    expect(state.held, {PadButton.accept, PadButton.up});
    final release = event(0, 1, 0);
    state
      ..add(release.sublist(0, 3))
      ..add(release.sublist(3))
      ..add(event(0, 2, 7));
    expect(state.held, isEmpty);
  });

  test('the system can be asked for controllers', () {
    final pads = openPads();
    if (Platform.isWindows) expect(pads, isA<XInputPads>());
    expect(pads.read, returnsNormally);
    pads.dispose();
  });
}
