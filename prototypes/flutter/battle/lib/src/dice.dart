import 'dart:convert';

import 'package:crypto/crypto.dart';

String _hash(String text) => sha256.convert(utf8.encode(text)).toString();

/// The specified repeatable dice. The same decision from the same history
/// always draws the same values.
final class Dice {
  Dice(int seed) : _history = _hash('prometheus-m0|$seed');

  String _history;
  String get history => _history;

  /// Opens the draws for [record] without changing the history.
  Draws drawsFor(String record) => Draws._(_history, record);

  void commit(String record) => _history = _hash('next|$_history|$record');
}

/// Supplies the next value from 0 to 99.
abstract interface class DrawSource {
  int next();
}

/// Numbered draws belonging to one committed action.
final class Draws implements DrawSource {
  Draws._(this._history, this._record);

  final String _history;
  final String _record;
  int _number = 0;

  @override
  int next() {
    final digest = _hash('draw|$_history|$_record|${_number++}');
    // Stays below 2^39, so this is also exact when compiled to JavaScript.
    return int.parse(digest.substring(0, 8), radix: 16) * 100 ~/ 0x100000000;
  }
}
