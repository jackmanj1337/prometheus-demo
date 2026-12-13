import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'platform_files.dart';

/// A browser cannot read the images beside a chosen skin file.
const canOpenSkinFiles = false;

String startFolder() => '';

/// Asks for a JSON file with the browser's own dialog. Returns null when
/// cancelled. The browser chooses the title and the folder.
Future<PickedFile?> pickJsonFile(
  BuildContext context, {
  required String title,
  required String folder,
}) {
  // Browsers ignore a request that does not follow a touch, click or key, and
  // a controller's buttons do not count.
  final navigator = web.window.navigator;
  if ((navigator as JSObject).has('userActivation') &&
      !navigator.userActivation.isActive) {
    throw const FormatException(
      'The browser only opens files after a touch, a click or a key',
    );
  }
  final done = Completer<PickedFile?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.json,application/json'
    ..style.display = 'none';
  void finish() {
    input.remove();
    if (done.isCompleted) return;
    final file = input.files?.item(0);
    done.complete(
      file == null
          ? null
          : PickedFile(
              name: file.name,
              folder: '',
              readText: () async => (await file.text().toDart).toDart,
            ),
    );
  }

  input
    ..onchange = ((web.Event _) => finish()).toJS
    ..oncancel = ((web.Event _) => finish()).toJS;
  // Some browsers drop the event when the element is not on the page.
  web.document.body!.append(input);
  input.click();
  return done.future;
}

/// Hands [text] to the browser as a download and says so.
Future<String?> saveJsonFile(
  BuildContext context, {
  required String title,
  required String folder,
  required String name,
  required String text,
}) async {
  final url = web.URL.createObjectURL(
    web.Blob([text.toJS].toJS, web.BlobPropertyBag(type: 'application/json')),
  );
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body!.append(link);
  link
    ..click()
    ..remove();
  // Some browsers read the data a little later.
  Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
  return 'Sent to your downloads as $name';
}
