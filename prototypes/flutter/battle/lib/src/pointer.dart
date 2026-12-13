import 'pack.dart';

/// Locations inside pack JSON, such as `/units/3/tile`, counting from 0.
///
/// These are JSON Pointers: `~` is written `~0` and `/` is written `~1`.
String pointerTo(String parent, Object key) =>
    '$parent/${'$key'.replaceAll('~', '~0').replaceAll('/', '~1')}';

List<String> pointerParts(String pointer) => [
  for (final part in pointer.split('/').skip(1))
    part.replaceAll('~1', '/').replaceAll('~0', '~'),
];

/// The value at [pointer], or null when nothing is there.
Object? readAt(Object? json, String pointer) {
  var value = json;
  for (final part in pointerParts(pointer)) {
    final index = int.tryParse(part);
    value = switch (value) {
      Map<Object?, Object?> map => map[part],
      List<Object?> list
          when index != null && index >= 0 && index < list.length =>
        list[index],
      _ => null,
    };
  }
  return value;
}

/// A copy of [json] with [value] at [pointer]. Nothing in [json] changes, and
/// untouched parts are shared. The place to write in must already exist.
Json writeAt(Json json, String pointer, Object? value) =>
    jsonObject(_write(json, pointerParts(pointer), value));

Object? _write(Object? json, List<String> parts, Object? value) {
  if (parts.isEmpty) return value;
  final [part, ...rest] = parts;
  if (json is List) {
    final index = int.parse(part);
    return <Object?>[...json]..[index] = _write(json[index], rest, value);
  }
  final map = jsonObject(json);
  return <String, Object?>{...map, part: _write(map[part], rest, value)};
}
