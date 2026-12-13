import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:prometheus_battle/battle.dart';

import 'browser.dart';

/// Something the app shows, from what it tells screen readers.
typedef Shown = ({String text, Rectangle<double> at, bool hasFocus});

/// The player app open in a tab.
final class App {
  App._(this.page, this.width, this.height);

  /// Opens [address] at a size and calls [onProblem] for every error and every
  /// request that leaves this computer.
  static Future<App> open(
    Browser browser,
    String address, {
    required int width,
    required int height,
    double pixelRatio = 1,
    bool isPhone = false,
    required void Function(String problem) onProblem,
  }) async {
    final page = await browser.openPage();
    final app = App._(page, width, height);
    page.events.listen((event) {
      final values = event.values;
      switch (event.method) {
        case 'Network.requestWillBeSent':
          final url = (values['request']! as Map)['url'] as String;
          if (!url.startsWith(address) &&
              !url.startsWith(RegExp('blob:|data:'))) {
            onProblem('asked another site for $url');
          }
        case 'Runtime.exceptionThrown':
          onProblem('error in the page: ${jsonEncode(values)}');
        case 'Runtime.consoleAPICalled' when values['type'] == 'error':
          onProblem('logged an error: ${jsonEncode(values['args'])}');
        case 'Page.fileChooserOpened':
          unawaited(app._choose(values['backendNodeId']));
      }
    });
    for (final domain in ['Network', 'Runtime', 'Page', 'DOM']) {
      await page.send('$domain.enable');
    }
    await page.send('Emulation.setDeviceMetricsOverride', {
      'width': width,
      'height': height,
      'deviceScaleFactor': pixelRatio,
      'mobile': isPhone,
    });
    await page.send('Emulation.setTouchEmulationEnabled', {'enabled': true});
    if (isPhone) {
      await page.send('Emulation.setUserAgentOverride', {
        'userAgent':
            'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) '
            'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 '
            'Mobile/15E148 Safari/604.1',
        'platform': 'iPhone',
      });
    }
    await page.send('Page.setInterceptFileChooserDialog', {'enabled': true});
    await page.send('Page.addScriptToEvaluateOnNewDocument', {
      'source': _script,
    });
    await page.send('Page.navigate', {'url': address});
    await app._start();
    return app;
  }

  final Page page;
  final int width;
  final int height;

  /// What the next file dialog returns, or nothing to cancel it.
  String? fileToChoose;

  Future<void> reload() async {
    await page.send('Page.reload');
    await _start();
  }

  /// Turns on the labels for screen readers, which tell this check where things
  /// are. They take no presses here, so every press goes through the same path
  /// as without them.
  Future<void> _start() async {
    await waitFor('the first frame', () async {
      final isReady = await page.evaluate('check.start()');
      return isReady == true ? true : null;
    });
  }

  Future<void> _choose(Object? input) => fileToChoose == null
      ? page.evaluate(
          "document.querySelector('input[type=file]')"
          ".dispatchEvent(new Event('cancel'))",
        )
      : page.send('DOM.setFileInputFiles', {
          'files': [fileToChoose],
          'backendNodeId': input,
        });

  Future<List<Shown>> shown() async {
    final found =
        jsonDecode(await page.evaluate('check.shown()') as String) as List;
    return [
      for (final [text, x, y, width, height, hasFocus]
          in found.cast<List<Object?>>())
        (
          text: text as String,
          at: Rectangle(
            (x as num).toDouble(),
            (y as num).toDouble(),
            (width as num).toDouble(),
            (height as num).toDouble(),
          ),
          hasFocus: hasFocus as bool,
        ),
    ];
  }

  /// The smallest thing that says exactly [text], if any.
  Future<Shown?> find(String text) async =>
      _smallest(await shown(), (shown) => shown.text == text);

  Future<Shown?> findTile(Tile tile) async => _smallest(
    await shown(),
    (shown) => shown.text.startsWith('${tile.recordText} '),
  );

  static Shown? _smallest(List<Shown> shown, bool Function(Shown) fits) {
    final found = shown.where(fits);
    if (found.isEmpty) return null;
    double area(Shown one) => one.at.width * one.at.height;
    return found.reduce((a, b) => area(b) <= area(a) ? b : a);
  }

  Future<Shown> wait(String text) =>
      waitFor('"$text" to be shown', () => find(text));

  /// Waits until one of [texts] is shown, and returns it.
  Future<String> waitForAny(List<String> texts) =>
      waitFor('any of $texts', () async {
        final now = {for (final one in await shown()) one.text};
        return texts.where(now.contains).firstOrNull;
      });

  Future<void> picture(String path) async {
    final answer = await page.send('Page.captureScreenshot');
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(base64Decode(answer['data']! as String));
  }

  static const _script = r'''
    window.check = {
      held: [],
      start() {
        if (!performance.getEntriesByName('first-frame').length) return false;
        const all = check.all(document);
        const button = all.find((e) => e.localName === 'flt-semantics-placeholder');
        if (button) {
          const { x, y, width, height } = button.getBoundingClientRect();
          button.dispatchEvent(new MouseEvent('click', {
            bubbles: true, clientX: x + width / 2, clientY: y + height / 2,
          }));
        }
        if (!document.getElementById('check-style')) {
          const style = document.createElement('style');
          style.id = 'check-style';
          style.textContent =
            'flt-semantics-host, flt-semantics-host * { pointer-events: none !important }';
          document.head.append(style);
        }
        return all.some((e) => e.localName === 'flt-semantics');
      },
      all(root) {
        return [...root.querySelectorAll('*')].flatMap((element) =>
          element.shadowRoot ? [element, ...check.all(element.shadowRoot)] : [element]);
      },
      shown() {
        const focus = document.activeElement;
        return JSON.stringify(check.all(document)
          .filter((e) => e.closest('flt-semantics') &&
            (e.hasAttribute('aria-label') || !e.querySelector('flt-semantics')))
          .map((e) => {
            const { x, y, width, height } = e.getBoundingClientRect();
            const text = e.getAttribute('aria-label') || e.value || e.textContent;
            return [text.trim(), x, y, width, height, e === focus || e.contains(focus) || focus.contains(e) && focus.localName === 'flt-semantics'];
          })
          .filter(([text, , , width]) => text && width));
      },
    };
    navigator.getGamepads = () => [{
      connected: true, mapping: 'standard', axes: [0, 0, 0, 0],
      buttons: Array.from({ length: 17 }, (_, i) =>
        ({ pressed: check.held.includes(i), touched: false, value: 0 })),
    }];
  ''';
}

/// One way to use the app, through the browser's own input.
abstract class Hands {
  const Hands(this.app);
  final App app;

  Future<void> tile(Tile tile);
  Future<void> button(String label);
  Future<void> back(String label) => button(label);
  Future<void> openMenu() => button('Menu');
  Future<void> openEndTurn() => button('End turn');
  Future<void> skip() => button('Skip');
}

abstract class PointerHands extends Hands {
  const PointerHands(super.app);

  Future<void> press(Point<double> at);

  /// Presses what [find] finds once it stands still. A page or dialog that is
  /// still arriving would make the press miss.
  Future<void> _pressStill(String what, Future<Shown?> Function() find) async {
    Rectangle<double>? last;
    final shown = await waitFor('$what to stand still', () async {
      final found = await find();
      final isStill = found != null && found.at == last;
      last = found?.at;
      return isStill ? found : null;
    });
    await press(
      Point(
        shown.at.left + shown.at.width / 2,
        shown.at.top + shown.at.height / 2,
      ),
    );
  }

  @override
  Future<void> tile(Tile tile) =>
      _pressStill('tile $tile', () => app.findTile(tile));

  @override
  Future<void> button(String label) =>
      _pressStill('"$label"', () => app.find(label));
}

final class MouseHands extends PointerHands {
  const MouseHands(super.app);

  @override
  Future<void> press(Point<double> at) async {
    for (final (type, buttons) in const [
      ('mouseMoved', 0),
      ('mousePressed', 1),
      ('mouseReleased', 0),
    ]) {
      await app.page.send('Input.dispatchMouseEvent', {
        'type': type,
        'x': at.x,
        'y': at.y,
        'button': type == 'mouseMoved' ? 'none' : 'left',
        'buttons': buttons,
        'clickCount': type == 'mouseMoved' ? 0 : 1,
      });
    }
  }
}

final class TouchHands extends PointerHands {
  const TouchHands(super.app);

  @override
  Future<void> press(Point<double> at) async {
    await app.page.send('Input.dispatchTouchEvent', {
      'type': 'touchStart',
      'touchPoints': [
        {'x': at.x, 'y': at.y},
      ],
    });
    await app.page.send('Input.dispatchTouchEvent', {
      'type': 'touchEnd',
      'touchPoints': <Object>[],
    });
  }
}

/// A stand-in controller. The app reads it as it would read a real one.
final class PadHands extends Hands {
  PadHands(super.app);

  static const accept = 0;
  static const cancel = 1;
  static const menu = 9;
  static const up = 12;
  static const down = 13;
  static const left = 14;
  static const right = 15;

  /// Where the app's cursor is. Other hands move it by pressing a tile.
  Tile? cursor;

  Future<void> press(int button) async {
    for (final held in ['[$button]', '[]']) {
      await app.page.evaluate('check.held = $held');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  @override
  Future<void> tile(Tile tile) async {
    final from = cursor!;
    final across = tile.column - from.column;
    final downwards = tile.row - from.row;
    for (var i = 0; i < across.abs(); i++) {
      await press(across > 0 ? right : left);
    }
    for (var i = 0; i < downwards.abs(); i++) {
      await press(downwards > 0 ? down : up);
    }
    await press(accept);
    cursor = tile;
  }

  /// Moves the focus with the direction pad until it is on [label].
  @override
  Future<void> button(String label) async {
    await app.wait(label);
    for (var moves = 0; moves < 40; moves++) {
      final target = (await app.find(label))!;
      if (target.hasFocus) return press(accept);
      final focus = await waitFor('the focus', () async {
        final found = (await app.shown()).where((shown) => shown.hasFocus);
        return found.isEmpty
            ? null
            : found.reduce((a, b) => b.at.width < a.at.width ? b : a);
      });
      double middle(double start, double size) => start + size / 2;
      final across =
          middle(target.at.left, target.at.width) -
          middle(focus.at.left, focus.at.width);
      final downwards =
          middle(target.at.top, target.at.height) -
          middle(focus.at.top, focus.at.height);
      await press(
        downwards.abs() > focus.at.height / 2
            ? (downwards > 0 ? down : up)
            : (across > 0 ? right : left),
      );
    }
    throw StateError('The focus never reached "$label"');
  }

  @override
  Future<void> back(String label) async {
    await app.wait(label);
    await press(cancel);
  }

  @override
  Future<void> openMenu() => press(menu);

  @override
  Future<void> openEndTurn() async {
    await openMenu();
    await app.wait('Back to battle');
    await button('End turn');
  }

  @override
  Future<void> skip() => press(cancel);
}
