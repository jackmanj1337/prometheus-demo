import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:prometheus_battle/battle.dart';

import 'geometry.dart';
import 'skin.dart';

/// A unit as the board shows it.
final class BoardUnit {
  const BoardUnit({
    required this.sprite,
    required this.faction,
    required this.tile,
    this.health,
    this.isSpent = false,
  });

  final String sprite;
  final String faction;
  final Tile tile;

  /// Shown as a number on the tile when given.
  final int? health;

  /// Greyed out, because the unit has used its action.
  final bool isSpent;
}

/// Shows a map, its objectives and its units, and reports which tiles are
/// pressed. It knows nothing about editing or playing.
class Board extends StatefulWidget {
  const Board({
    required this.pack,
    required this.skin,
    required this.units,
    this.fills = const {},
    this.outlines = const {},
    this.onPress,
    this.onDrag,
    this.onRelease,
    this.onHover,
    super.key,
  });

  final Pack pack;
  final Skin skin;
  final List<BoardUnit> units;

  /// Colours laid over the ground, below the units.
  final Map<Tile, Color> fills;

  /// Borders drawn around tiles, below the units.
  final Map<Tile, Color> outlines;

  final ValueChanged<Tile>? onPress;

  /// Called for each new tile while the press is held.
  final ValueChanged<Tile>? onDrag;
  final VoidCallback? onRelease;
  final ValueChanged<Tile?>? onHover;

  @override
  State<Board> createState() => _BoardState();
}

class _BoardState extends State<Board> {
  int? _pointer;
  Tile? _last;

  void _release(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    widget.onRelease?.call();
  }

  @override
  Widget build(BuildContext context) {
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final geometry = BoardGeometry(
          widget.pack,
          widget.skin,
          constraints.biggest,
          pixelRatio,
        );
        return MouseRegion(
          onHover: (event) =>
              widget.onHover?.call(geometry.tileAt(event.localPosition)),
          onExit: (_) => widget.onHover?.call(null),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) {
              final tile = geometry.tileAt(event.localPosition);
              final isMain = event.buttons & kPrimaryButton != 0;
              if (_pointer != null || tile == null || !isMain) return;
              _pointer = event.pointer;
              _last = tile;
              widget.onPress?.call(tile);
            },
            onPointerMove: (event) {
              if (event.pointer != _pointer) return;
              for (final tile in geometry.tilesAlong(
                event.localPosition - event.localDelta,
                event.localPosition,
              )) {
                if (tile == _last) continue;
                _last = tile;
                widget.onDrag?.call(tile);
              }
            },
            onPointerUp: _release,
            onPointerCancel: _release,
            child: CustomPaint(
              size: Size.infinite,
              painter: _BoardPainter(widget, geometry),
            ),
          ),
        );
      },
    );
  }
}

const _black = Color(0xff000000);
const _white = Color(0xffffffff);
const _placeholder = Color(0xffff00ff);
const _objectiveBorder = Color(0xffffd400);

const _grey = ColorFilter.matrix([
  0.2, 0.4, 0.1, 0, 20, //
  0.2, 0.4, 0.1, 0, 20, //
  0.2, 0.4, 0.1, 0, 20, //
  0, 0, 0, 1, 0, //
]);

final class _BoardPainter extends CustomPainter {
  _BoardPainter(this.board, this.geometry);

  final Board board;
  final BoardGeometry geometry;

  Skin get _skin => board.skin;
  double get _scale => geometry.scale;

  @override
  bool shouldRepaint(_BoardPainter oldDelegate) => true;

  @override
  void paint(Canvas canvas, Size size) {
    final pack = board.pack;
    final objectives = {
      for (final rules in pack.objectives.values)
        for (final rule in rules.victory)
          if (pack.contains(rule.tile)) rule.tile,
    };
    for (var row = 0; row < pack.rows; row++) {
      for (var column = 0; column < pack.columns; column++) {
        final tile = (column: column, row: row);
        _tileImage(canvas, _skin.terrain[pack.terrainAt(tile).id], tile);
      }
    }
    for (final tile in objectives) {
      _tileImage(canvas, _skin.objective, tile);
    }
    for (final MapEntry(key: tile, value: colour) in board.fills.entries) {
      final rect = geometry.rectOf(tile).deflate(_scale / 2);
      canvas.drawRect(rect, Paint()..color = colour);
    }
    // Borders go below the units, so that they never hide a team ring.
    for (final tile in objectives) {
      _outline(canvas, tile, _objectiveBorder, 0);
    }
    for (final MapEntry(key: tile, value: colour) in board.outlines.entries) {
      _outline(canvas, tile, colour, 1);
    }
    // Units lower on the map stand in front.
    final units = [
      for (final unit in board.units)
        if (pack.contains(unit.tile)) unit,
    ]..sort((a, b) => a.tile.row.compareTo(b.tile.row));
    for (final unit in units) {
      _unit(canvas, unit);
    }
    for (final unit in units) {
      if (unit.health case final health?) _health(canvas, unit.tile, health);
    }
  }

  void _tileImage(Canvas canvas, ui.Image? image, Tile tile) {
    final rect = geometry.rectOf(tile);
    if (image == null) return _missing(canvas, rect);
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      rect,
      Paint()..filterQuality = FilterQuality.none,
    );
  }

  void _unit(Canvas canvas, BoardUnit unit) {
    final tile = geometry.rectOf(unit.tile);
    final ring = Rect.fromCenter(
      center: tile.bottomCenter.translate(0, -2.5 * _scale),
      width: 15 * _scale,
      height: 5 * _scale,
    );
    canvas
      ..drawOval(ring, Paint()..color = _black)
      ..drawOval(
        ring.deflate(_scale * 0.6),
        Paint()..color = _skin.teamRings[unit.faction] ?? _placeholder,
      );

    final image = _skin.sprites[unit.sprite];
    if (image == null) return _missing(canvas, tile.deflate(2 * _scale));
    final UnitFrame(:width, :height, :groundLine, :frontRow) = _skin.unitFrame;
    final frame = Size(width.toDouble(), height.toDouble());
    canvas.drawImageRect(
      image,
      Offset(0, frontRow * frame.height) & frame,
      Offset(
            tile.center.dx - frame.width * _scale / 2,
            tile.bottom - groundLine * _scale,
          ) &
          frame * _scale,
      Paint()
        ..filterQuality = FilterQuality.none
        ..colorFilter = unit.isSpent ? _grey : null,
    );
  }

  /// An obvious stand-in for an image that is not there.
  void _missing(Canvas canvas, Rect rect) {
    canvas
      ..drawRect(rect, Paint()..color = _black)
      ..drawRect(rect.deflate(_scale), Paint()..color = _placeholder);
    _text(canvas, '?', rect.center, rect.height * 0.8);
  }

  void _outline(Canvas canvas, Tile tile, Color colour, double inset) {
    final rect = geometry.rectOf(tile).deflate((inset + 0.5) * _scale);
    Paint stroke(Color colour, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = colour;
    canvas
      ..drawRect(rect, stroke(_black, _scale * 1.4))
      ..drawRect(rect, stroke(colour, _scale * 0.9));
  }

  void _health(Canvas canvas, Tile tile, int health) {
    final corner = geometry.rectOf(tile).topRight;
    final centre = corner.translate(-3.5 * _scale, 3 * _scale);
    _text(canvas, '$health', centre, 6 * _scale);
  }

  void _text(Canvas canvas, String text, Offset centre, double size) {
    for (final paint in [
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = size / 4
        ..color = _black,
      Paint()..color = _white,
    ]) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: size,
            height: 1,
            fontWeight: FontWeight.bold,
            foreground: paint,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        centre - Offset(painter.width / 2, painter.height / 2),
      );
      painter.dispose();
    }
  }
}
