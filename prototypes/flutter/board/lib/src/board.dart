import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:prometheus_battle/battle.dart';

import 'geometry.dart';
import 'skin.dart';

/// A unit as the board shows it.
final class BoardUnit {
  const BoardUnit({
    required this.name,
    required this.sprite,
    required this.faction,
    required this.tile,
    this.health,
    this.isSpent = false,
  });

  final String name;
  final String sprite;
  final String faction;
  final Tile tile;

  /// Shown as a number in the team's colour when given.
  final int? health;

  /// Greyed out, because the unit has used its action.
  final bool isSpent;
}

/// Short words over a tile, such as the result of a strike.
final class BoardLabel {
  const BoardLabel(this.tile, this.text, this.colour);

  final Tile tile;
  final String text;
  final Color colour;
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
    this.labels = const [],
    this.cursor,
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

  /// Words drawn over everything else.
  final List<BoardLabel> labels;

  /// The tile a controller or keyboard points at, if one is in use.
  final Tile? cursor;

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

  /// Describes each tile to screen readers, such as `1,6 plain, Blade, player,
  /// health 20`. Browser checks find tiles by the same words.
  @override
  SemanticsBuilderCallback get semanticsBuilder => (_) {
    final pack = board.pack;
    final units = {for (final unit in board.units) unit.tile: unit};
    return [
      for (var row = 0; row < pack.rows; row++)
        for (var column = 0; column < pack.columns; column++)
          _tileSemantics((
            column: column,
            row: row,
          ), units[(column: column, row: row)]),
    ];
  };

  CustomPainterSemantics _tileSemantics(Tile tile, BoardUnit? unit) {
    final onPress = board.onPress;
    return CustomPainterSemantics(
      key: ValueKey(tile),
      rect: geometry.rectOf(tile),
      properties: SemanticsProperties(
        label: [
          '${tile.column},${tile.row} ${board.pack.terrainAt(tile).id}',
          if (unit != null) ...[unit.name, unit.faction],
          if (unit?.health case final health?) 'health $health',
        ].join(', '),
        textDirection: TextDirection.ltr,
        button: true,
        onTap: onPress == null ? null : () => onPress(tile),
      ),
    );
  }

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
      if (unit.health case final health?) _health(canvas, unit, health);
    }
    if (board.cursor case final tile?) _cursor(canvas, tile);
    for (final label in board.labels) {
      _label(canvas, size, label);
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

  /// Four corners, which stay apart from the outlines of chosen tiles.
  void _cursor(Canvas canvas, Tile tile) {
    final rect = geometry.rectOf(tile).inflate(_scale / 2);
    final arm = rect.width / 3;
    final path = Path();
    for (final (corner, across, down) in [
      (rect.topLeft, arm, arm),
      (rect.topRight, -arm, arm),
      (rect.bottomLeft, arm, -arm),
      (rect.bottomRight, -arm, -arm),
    ]) {
      path
        ..moveTo(corner.dx + across, corner.dy)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(corner.dx, corner.dy + down);
    }
    for (final (colour, width) in [(_black, 2.4), (_white, 1.2)]) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.square
          ..strokeWidth = width * _scale
          ..color = colour,
      );
    }
  }

  void _label(Canvas canvas, Size size, BoardLabel label) {
    final tile = geometry.rectOf(label.tile);
    final above = tile.topCenter.translate(0, -4 * _scale);
    _text(
      canvas,
      label.text,
      above,
      max(16, 7 * _scale),
      colour: label.colour,
      within: Offset.zero & size,
    );
  }

  /// A number on the team's colour, which stays visible where a sprite hides
  /// most of its ring.
  void _health(Canvas canvas, BoardUnit unit, int health) {
    final corner = geometry.rectOf(unit.tile).topRight;
    final badge = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: corner.translate(-4 * _scale, 3 * _scale),
        width: max(2, '$health'.length) * 4.5 * _scale,
        height: 6.5 * _scale,
      ),
      Radius.circular(1.5 * _scale),
    );
    canvas
      ..drawRRect(badge, Paint()..color = _black)
      ..drawRRect(
        badge.deflate(_scale / 2),
        Paint()..color = _skin.teamRings[unit.faction] ?? _placeholder,
      );
    _text(canvas, '$health', badge.center, 5.5 * _scale);
  }

  /// Outlined text, moved as needed to stay inside [within].
  void _text(
    Canvas canvas,
    String text,
    Offset centre,
    double size, {
    Color colour = _white,
    Rect? within,
  }) {
    for (final paint in [
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = size / 4
        ..color = _black,
      Paint()..color = colour,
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
      var corner = centre - Offset(painter.width / 2, painter.height / 2);
      if (within != null) {
        final right = within.right - painter.width;
        final bottom = within.bottom - painter.height;
        corner = Offset(
          corner.dx.clamp(within.left, max(within.left, right)),
          corner.dy.clamp(within.top, max(within.top, bottom)),
        );
      }
      painter.paint(canvas, corner);
      painter.dispose();
    }
  }
}
