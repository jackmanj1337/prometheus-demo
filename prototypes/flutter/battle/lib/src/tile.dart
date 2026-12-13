/// A map position counted from the top left.
typedef Tile = ({int column, int row});

Tile tileFromJson(Object? json) {
  if (json case [int column, int row]) return (column: column, row: row);
  throw FormatException('Expected a [column, row] tile, got $json');
}

extension TileMath on Tile {
  /// Grid distance: columns plus rows.
  int distanceTo(Tile other) =>
      (column - other.column).abs() + (row - other.row).abs();

  List<Tile> get neighbours => [
    (column: column, row: row - 1),
    (column: column - 1, row: row),
    (column: column + 1, row: row),
    (column: column, row: row + 1),
  ];

  /// The form used inside dice records, such as `4,4`.
  String get recordText => '$column,$row';

  List<int> toJson() => [column, row];
}
