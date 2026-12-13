/// Buttons the app uses, named by position on an Xbox controller.
enum PadButton {
  up,
  down,
  left,
  right,

  /// A, the lowest face button.
  accept,

  /// B, the right face button.
  cancel,
  menu,
  previous,
  next,
}

/// Reports what is held on any connected controller.
abstract interface class PadSource {
  /// The buttons held now, with sticks read as directions.
  Set<PadButton> read();

  void dispose();
}

/// Used where no controller can be read.
final class NoPads implements PadSource {
  const NoPads();

  @override
  Set<PadButton> read() => const {};

  @override
  void dispose() {}
}

/// Turns held buttons into presses, with repeats for held directions.
final class PadPresses {
  static const _firstRepeat = 22;
  static const _nextRepeat = 6;

  /// How many reads in a row each button has been held for.
  Map<PadButton, int> _held = {};

  /// The buttons that count as pressed at this read.
  List<PadButton> update(Set<PadButton> held) {
    _held = {for (final button in held) button: (_held[button] ?? 0) + 1};
    return [
      for (final MapEntry(key: button, value: reads) in _held.entries)
        if (reads == 1 ||
            button.index <= PadButton.right.index && _repeats(reads))
          button,
    ];
  }

  static bool _repeats(int reads) =>
      reads > _firstRepeat && (reads - _firstRepeat) % _nextRepeat == 0;
}

/// The direction a stick points, from axes between -1 and 1 with y downwards.
///
/// Only the stronger axis counts, so a stick never presses two directions.
PadButton? stickDirection(double x, double y) {
  if (x.abs() < 0.5 && y.abs() < 0.5) return null;
  return x.abs() > y.abs()
      ? (x > 0 ? PadButton.right : PadButton.left)
      : (y > 0 ? PadButton.down : PadButton.up);
}
