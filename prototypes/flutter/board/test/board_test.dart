import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prometheus_battle/battle.dart';
import 'package:prometheus_board/board.dart';

const _frozen = '../../../milestone-0';

final class _FrozenArt implements SkinFiles {
  const _FrozenArt([this.replaced = const {}]);
  final Map<String, String> replaced;

  @override
  Future<Uint8List> read(String path) async {
    final text = replaced[path];
    return text == null
        ? File('$_frozen/art/$path').readAsBytesSync()
        : utf8.encode(text);
  }
}

Pack _reference() => Pack.fromJson(
  jsonObject(
    jsonDecode(File('$_frozen/reference-battle.json').readAsStringSync()),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the supplied art is an exact copy of the approved files', () {
    Map<String, List<int>> files(String root) => {
      for (final file in Directory(
        root,
      ).listSync(recursive: true).whereType<File>())
        file.path.substring(root.length).replaceAll(r'\', '/'): file
            .readAsBytesSync(),
    };
    expect(files('assets/art'), files('$_frozen/art'));
  });

  group('skins', () {
    testWidgets('both supplied skins cover the reference battle', (
      tester,
    ) async {
      await tester.runAsync(() async {
        for (final name in SuppliedSkinFiles.names.take(2)) {
          final skin = await Skin.load(const _FrozenArt(), name);
          expect(skin.messagesFor(_reference()), isEmpty);
        }
      });
    });

    testWidgets('a missing image is reported and the rest load', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final skin = await Skin.load(
          const _FrozenArt(),
          'skin-missing-image.json',
        );
        expect(skin.sprites, hasLength(5));
        expect(skin.messagesFor(_reference()), [
          'Image not found: units/does_not_exist.png',
        ]);
      });
    });

    testWidgets('a damaged skin file is refused', (tester) async {
      await tester.runAsync(() async {
        for (final text in ['{', '[]', '{"format_version": 1}']) {
          await expectLater(
            Skin.load(_FrozenArt({'skin.json': text}), 'skin.json'),
            throwsFormatException,
          );
        }
      });
    });
  });

  testWidgets('tiles and presses line up, at whole pixel sizes', (
    tester,
  ) async {
    final pack = _reference();
    final skin = (await tester.runAsync(
      () => Skin.load(const _FrozenArt(), 'skin-default.json'),
    ))!;
    for (final ratio in [1.0, 1.25, 1.5, 2.0]) {
      final geometry = BoardGeometry(pack, skin, const Size(700, 620), ratio);
      final pixels = geometry.scale * ratio;
      expect(pixels, closeTo(pixels.roundToDouble(), 1e-9));
      for (final tile in [
        (column: 0, row: 0),
        (column: 7, row: 7),
        (column: 6, row: 1),
      ]) {
        expect(geometry.tileAt(geometry.rectOf(tile).center), tile);
      }
      final first = geometry.rectOf((column: 0, row: 0));
      expect(geometry.tileAt(first.topLeft.translate(-1, 1)), isNull);
    }

    final log = <String>[];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Board(
          pack: pack,
          skin: skin,
          units: const [],
          onPress: (tile) => log.add('press ${tile.recordText}'),
          onDrag: (tile) => log.add('drag ${tile.recordText}'),
          onRelease: () => log.add('release'),
        ),
      ),
    );
    final geometry = BoardGeometry(
      pack,
      skin,
      tester.getSize(find.byType(Board)),
      tester.view.devicePixelRatio,
    );
    Offset centre(int column, int row) =>
        geometry.rectOf((column: column, row: row)).center;
    final gesture = await tester.startGesture(centre(2, 3));
    await gesture.moveTo(centre(2, 3).translate(1, 1));
    await gesture.moveTo(centre(4, 3));
    await gesture.up();
    expect(log, ['press 2,3', 'drag 3,3', 'drag 4,3', 'release']);
  });
}
