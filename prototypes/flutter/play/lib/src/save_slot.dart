import 'dart:convert';

import 'package:prometheus_battle/battle.dart';

/// A place that keeps one text after the app closes.
abstract interface class SaveSlot {
  String? read();

  /// Replaces what is kept. Throws when there is no room or no permission.
  void write(String text);
}

/// Used where battles are not kept.
final class NoSaveSlot implements SaveSlot {
  const NoSaveSlot();

  @override
  String? read() => null;

  @override
  void write(String text) {}
}

/// A battle left midway: its pack and everything commanded so far.
///
/// The dice repeat, so giving the commands again rebuilds the exact battle.
final class SavedBattle {
  const SavedBattle(this.pack, this.script);

  /// Throws a [FormatException] when [text] is damaged or from another version.
  factory SavedBattle.fromText(String text) {
    try {
      final json = jsonObject(jsonDecode(text));
      if (json['save_version'] != _version) {
        throw const FormatException('It comes from another version');
      }
      return SavedBattle(
        jsonObject(json['pack']),
        BattleScript.fromJson(jsonObject(json['script'])),
      );
    } on TypeError {
      throw const FormatException('It is damaged');
    }
  }

  static const _version = 1;

  /// The whole pack, so that the save needs no other file.
  final Json pack;
  final BattleScript script;

  String get text => jsonEncode({
    'save_version': _version,
    'pack': pack,
    'script': script.toJson(),
  });
}
