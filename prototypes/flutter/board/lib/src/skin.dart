import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:prometheus_battle/battle.dart';

/// Where a skin file and its images come from.
abstract interface class SkinFiles {
  /// Reads a file by its path relative to the skin's folder. Throws when it is
  /// missing.
  Future<Uint8List> read(String path);
}

/// The skins supplied with the apps.
final class SuppliedSkinFiles implements SkinFiles {
  const SuppliedSkinFiles();

  static const names = [
    'skin-default.json',
    'skin-alternate.json',
    'skin-missing-image.json',
  ];

  @override
  Future<Uint8List> read(String path) async {
    final data = await rootBundle.load(
      'packages/prometheus_board/assets/art/$path',
    );
    return Uint8List.sublistView(data);
  }
}

/// How unit images are cut into frames, in image pixels.
final class UnitFrame {
  const UnitFrame({
    required this.width,
    required this.height,
    required this.groundLine,
    required this.frontRow,
  });

  final int width;
  final int height;

  /// The frame line that sits on the bottom edge of the unit's tile.
  final int groundLine;

  /// The row showing a unit that faces the viewer.
  final int frontRow;
}

/// Images and colours for the names a pack uses. It holds no rules.
final class Skin {
  Skin._({
    required this.name,
    required this.tileSize,
    required this.unitFrame,
    required this.terrain,
    required this.sprites,
    required this.objective,
    required this.teamRings,
    required this.unreadable,
  });

  final String name;

  /// The width and height of a tile in image pixels.
  final int tileSize;
  final UnitFrame unitFrame;

  /// Images by terrain ID and sprite name. Unreadable images are left out.
  final Map<String, ui.Image> terrain;
  final Map<String, ui.Image> sprites;
  final ui.Image? objective;

  /// Colours by faction ID.
  final Map<String, ui.Color> teamRings;

  /// The paths of images that could not be read.
  final List<String> unreadable;

  /// Loads a skin file and every image it names.
  ///
  /// A missing or damaged image is only noted. A skin file that cannot be
  /// understood throws a [FormatException].
  static Future<Skin> load(SkinFiles files, String path) async {
    final text = utf8.decode(await files.read(path));
    final unreadable = <String>[];

    Future<ui.Image?> image(String path) async {
      try {
        final codec = await ui.instantiateImageCodec(await files.read(path));
        return (await codec.getNextFrame()).image;
      } catch (_) {
        unreadable.add(path);
        return null;
      }
    }

    Future<Map<String, ui.Image>> images(Object? paths) async => {
      for (final MapEntry(:key, :value) in jsonObject(paths).entries)
        key: ?await image(value as String),
    };

    try {
      final json = jsonObject(jsonDecode(text));
      if (json['format_version'] != 1) {
        throw const FormatException('Only skin format 1 is supported');
      }
      final frame = jsonObject(json['unit_frame']);
      return Skin._(
        name: json['name'] as String,
        tileSize: json['tile_size'] as int,
        unitFrame: UnitFrame(
          width: frame['width'] as int,
          height: frame['height'] as int,
          groundLine: frame['ground_line'] as int,
          frontRow: (frame['rows'] as List).indexOf('down'),
        ),
        terrain: await images(json['terrain']),
        sprites: await images(json['sprites']),
        objective: await image(json['objective'] as String),
        teamRings: {
          for (final MapEntry(:key, :value) in jsonObject(
            json['team_rings'],
          ).entries)
            key: _colour(value as String),
        },
        unreadable: List.unmodifiable(unreadable),
      );
    } on TypeError {
      throw const FormatException('A field is missing or has the wrong type');
    }
  }

  static ui.Color _colour(String text) {
    final value = RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(text)
        ? int.parse(text.substring(1), radix: 16)
        : throw FormatException('Not a #rrggbb colour: $text');
    return ui.Color(0xff000000 | value);
  }

  /// What a player should be told about missing looks for [pack].
  List<String> messagesFor(Pack pack) => [
    for (final path in unreadable) 'Image not found: $path',
    if (unreadable.isEmpty) ...[
      for (final id in {for (final t in pack.terrain.values) t.id})
        if (!terrain.containsKey(id)) 'No image for terrain "$id"',
      for (final sprite in {for (final unit in pack.units) unit.sprite})
        if (!sprites.containsKey(sprite)) 'No image for sprite "$sprite"',
    ],
    for (final faction in pack.factions)
      if (!teamRings.containsKey(faction.id))
        'No team colour for "${faction.id}"',
  ];
}
