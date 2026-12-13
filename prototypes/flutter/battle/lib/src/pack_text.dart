import 'dart:convert';

import 'pack.dart';

/// Writes a pack as JSON text that reads well and compares well line by line.
///
/// Key order is kept. Whole numbers stay whole because nothing is converted.
String encodePack(Json pack) => '${_encode(pack, 0)}\n';

/// Anything nested deeper than this goes on one line, such as a unit.
const _openLevels = 2;

String _encode(Object? json, int depth) {
  final items = switch (json) {
    Map<Object?, Object?> map => [
      for (final MapEntry(:key, :value) in map.entries)
        '${jsonEncode(key)}: ${_encode(value, depth + 1)}',
    ],
    List<Object?> list => [for (final item in list) _encode(item, depth + 1)],
    _ => null,
  };
  if (items == null) return jsonEncode(json);
  final (open, close) = json is Map ? ('{', '}') : ('[', ']');
  if (depth >= _openLevels || items.isEmpty) {
    return '$open${items.join(', ')}$close';
  }
  final indent = '  ' * (depth + 1);
  return '$open\n$indent${items.join(',\n$indent')}\n${'  ' * depth}$close';
}
