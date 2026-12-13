import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';

import '../test/support.dart';

const _pictures = String.fromEnvironment('PICTURES');

/// Walks through the real desktop app: edit, save, fix, play and change skin.
///
/// With `--dart-define=PICTURES=<folder>` it also saves what the window shows.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> picture(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    if (_pictures.isEmpty) return;
    final view = tester.binding.renderViews.single;
    final layer = view.debugLayer! as OffsetLayer;
    final image = await layer.toImage(Offset.zero & tester.view.physicalSize);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_pictures/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  }

  testWidgets('edit, save, play and return', (tester) async {
    final path = copyOf('reference-battle.json');
    await tester.startEditor(path);
    await picture(tester, '01-opened');

    await tester.click('wall');
    await tester.dragTiles([(1, 0), (3, 0)]);
    await tester.click('Select and move');
    await tester.dragTiles([(1, 6), (2, 7)]);
    await tester.type('Health', '24');
    await tester.click('Move objective');
    await tester.clickTile(7, 2);
    await picture(tester, '02-edited');
    for (var i = 0; i < 4; i++) {
      await tester.click('Undo');
    }
    expect(tester.isEnabled('Undo'), isFalse);
    await tester.click('Save as');
    await picture(tester, '03-save-dialog');
    await tester.click('Cancel');
    await tester.click('Save');
    expect(jsonEncode(readJson(path)), jsonEncode(referenceJson()));

    await tester.click('Play');
    await tester.type('Seed', '329');
    await tester.click('Reset battle');
    await tester.clickTile(0, 7);
    await tester.clickTile(2, 5);
    await tester.click('Wait');
    await tester.clickTile(1, 6);
    await picture(tester, '04-preview-reachable');
    await tester.clickTile(3, 4);
    await picture(tester, '05-preview-forecast');
    await tester.click('Attack Lancer');
    await tester.click('End turn');
    await picture(tester, '06-preview-turn-2');
    await tester.click('Return to editor');

    for (final (from, to) in [
      ('skin-default', 'skin-alternate'),
      ('skin-alternate', 'skin-missing-image'),
    ]) {
      await tester.click(from);
      await tester.click(to);
      await tester.waitForSkin();
      await picture(tester, '07-$to');
    }
  });

  testWidgets('every pack that opens shows its problem', (tester) async {
    final answers = readJson(milestonePath('broken-packs/expected.json'));
    for (final MapEntry(key: name, value: answer) in answers.entries) {
      if (readAt(answer, '/opens_for_editing') == false) continue;
      await tester.startEditor(copyOf('broken-packs/$name'));
      expect(tester.isEnabled('Play'), isFalse);
      final message = ProblemCode.values
          .firstWhere((c) => c.code == readAt(answer, '/problems/0/code'))
          .message;
      await tester.click(message);
      expect(find.text(message).hitTestable(), findsNWidgets(2));
      await picture(tester, '10-${name.replaceFirst('.json', '')}');
    }
  });
}
