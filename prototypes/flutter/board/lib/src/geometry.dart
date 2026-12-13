import 'dart:math';
import 'dart:ui';

import 'package:prometheus_battle/battle.dart';

import 'skin.dart';

/// Where each tile is drawn inside a board of a given size.
///
/// A margin leaves room for sprites that overlap the edge of the map.
final class BoardGeometry {
  factory BoardGeometry(Pack pack, Skin skin, Size size, double pixelRatio) {
    final UnitFrame(:width, :height, :groundLine) = skin.unitFrame;
    final tile = skin.tileSize;
    final side = max(0, (width - tile) / 2);
    final top = max(0, groundLine - tile);
    final bottom = max(0, height - groundLine);
    final across = pack.columns * tile + 2 * side;
    final down = pack.rows * tile + top + bottom;

    final fit = min(size.width / across, size.height / down) * pixelRatio;
    final scale = _scaleFor(fit, tile) / pixelRatio;
    double snap(double value) => (value * pixelRatio).round() / pixelRatio;
    return BoardGeometry._(
      pack,
      scale,
      tile * scale,
      Offset(
        snap((size.width - across * scale) / 2 + side * scale),
        snap((size.height - down * scale) / 2 + top * scale),
      ),
    );
  }

  const BoardGeometry._(this._pack, this.scale, this._tile, this._origin);

  /// Screen pixels for each image pixel, at most [fit].
  ///
  /// A whole number keeps pixel art even. When that would waste much of a
  /// small screen, tiles still cover whole pixels but their art may not, since
  /// readable numbers and tiles large enough to touch matter more.
  static double _scaleFor(double fit, int tile) {
    final even = fit.floorToDouble();
    if (even >= fit * 0.85) return even;
    return fit >= 1 ? (fit * tile).floorToDouble() / tile : fit;
  }

  final Pack _pack;

  /// Logical pixels for each image pixel, the same for tiles and units.
  final double scale;
  final double _tile;
  final Offset _origin;

  Rect rectOf(Tile tile) =>
      _origin + Offset(tile.column * _tile, tile.row * _tile) &
      Size.square(_tile);

  /// The map tile under [point], or null outside the map.
  Tile? tileAt(Offset point) {
    final local = (point - _origin) / _tile;
    final tile = (column: local.dx.floor(), row: local.dy.floor());
    return _pack.contains(tile) ? tile : null;
  }

  /// The map tiles on a straight line, so that a fast drag skips none.
  Iterable<Tile> tilesAlong(Offset start, Offset end) sync* {
    final steps = max(1, ((end - start).distance / _tile * 4).ceil());
    for (var step = 1; step <= steps; step++) {
      final tile = tileAt(Offset.lerp(start, end, step / steps)!);
      if (tile != null) yield tile;
    }
  }
}
