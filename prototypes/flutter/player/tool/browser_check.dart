import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:prometheus_battle/battle.dart';

import 'app.dart';
import 'browser.dart';

/// Plays the built app in a real browser. `browser.py check` runs this twice:
/// `online`, then `offline` with the server stopped and the same [profile].
Future<void> main(List<String> arguments) async {
  final [phase, address, executable, profile, output, milestone, window] =
      arguments;
  final browser = await Browser.start(
    executable,
    profile,
    isShown: window == 'shown',
  );
  final check = _Check(browser, address, Directory(output), milestone);
  try {
    final version = await browser.send('Browser.getVersion');
    stdout.writeln('${version['product']}, ${version['userAgent']}');
    await browser.send('Browser.setDownloadBehavior', {
      'behavior': 'allow',
      'downloadPath': check.downloads.resolveSymbolicLinksSync(),
    });
    await switch (phase) {
      'online' => check.online(),
      'offline' => check.offline(),
      _ => check.measure(),
    };
    await browser.close();
  } catch (_) {
    await check.last?.picture('$output/pictures/failure.png');
    rethrow;
  } finally {
    browser.kill();
  }
  if (check.problems.isNotEmpty) {
    stdout.writeln('\nProblems:\n${check.problems.join('\n')}');
    exitCode = 1;
  }
}

final class _Check {
  _Check(this.browser, this.address, this.output, this.milestone)
    : downloads = Directory('${output.absolute.path}/downloads')
        ..createSync(recursive: true);

  final Browser browser;
  final String address;
  final Directory output;
  final Directory downloads;
  final String milestone;
  final List<String> problems = [];

  /// The newest tab, to photograph after a failure.
  App? last;

  late final Pack pack = Pack.fromJson(
    jsonObject(jsonDecode(_frozen('reference-battle.json'))),
  );
  late final List<BattleScript> scripts = [
    for (final json in jsonDecode(_frozen('action-scripts.json')) as List)
      BattleScript.fromJson(jsonObject(json)),
  ];
  late final BattleScript full = scripts.singleWhere(
    (script) => script.id == 'FULL_win_from_start',
  );

  String _frozen(String name) => File('$milestone/$name').readAsStringSync();

  Future<void> online() async {
    await _rulesAlone();
    await _everyKindOfInput();
    await _testSetups();
    await _skins();
    await _refusedPack();
    await _phone();
    await _leaveMidway();
  }

  /// Prints a JSON line for `browser.py measure`: the milliseconds until the
  /// first frame, with nothing stored and then from the store, and the
  /// browser's process numbers while a battle is open.
  Future<void> measure() async {
    final first = await _open(1280, 800);
    final fresh = await _firstFrame(first);
    await _waitUntilStored(first);
    await first.page.close();
    final again = await _open(1280, 800);
    final stored = await _firstFrame(again);
    await MouseHands(again).button('Start battle');
    await again.wait('End turn');
    await Future<void>.delayed(const Duration(seconds: 5));
    final answer = await browser.send('SystemInfo.getProcessInfo');
    stdout.writeln(
      jsonEncode({
        'fresh': fresh,
        'stored': stored,
        'pids': [
          for (final process in answer['processInfo']! as List)
            (process as Map)['id'],
        ],
      }),
    );
    await stdout.flush();
    // Waits for the memory to be read.
    stdin.readLineSync();
  }

  Future<num> _firstFrame(App app) async => await app.page.evaluate(
    "performance.getEntriesByName('first-frame')[0].startTime",
  ) as num;

  Future<void> _waitUntilStored(App app) =>
      waitFor('the app to be stored', seconds: 60, () async {
        final isReady = await app.page.evaluate(
          'navigator.serviceWorker.ready.then((worker) => !!worker.active)',
        );
        return isReady == true ? true : null;
      });

  Future<App> _open(
    int width,
    int height, {
    double pixelRatio = 1,
    bool isPhone = false,
  }) async => last = await App.open(
    browser,
    address,
    width: width,
    height: height,
    pixelRatio: pixelRatio,
    isPhone: isPhone,
    onProblem: (problem) {
      stdout.writeln('  PROBLEM: $problem');
      problems.add(problem);
    },
  );

  /// Every script in the rules as compiled to JavaScript, without the app.
  Future<void> _rulesAlone() async {
    final page = await browser.openPage();
    await page.evaluate(File('${output.path}/rules.js').readAsStringSync());
    final answer = await page.evaluate(
      'runScripts(${jsonEncode(_frozen('reference-battle.json'))},'
      ' ${jsonEncode(_frozen('action-scripts.json'))})',
    );
    final logs = jsonObject(jsonDecode(answer! as String));
    for (final MapEntry(key: id, value: log) in logs.entries) {
      _keep('rules', id, jsonEncode(log));
    }
    await page.close();
    stdout.writeln('${logs.length} scripts run by the rules alone');
  }

  /// A8 and U2, at both sizes.
  Future<void> _everyKindOfInput() async {
    for (final (width, height, ratio) in [(1280, 800, 1.0), (844, 390, 3.0)]) {
      for (final kind in ['mouse', 'touch', 'controller', 'mixed']) {
        final app = await _open(width, height, pixelRatio: ratio);
        final pad = PadHands(app);
        final hands = switch (kind) {
          'mouse' => [MouseHands(app)],
          'touch' => [TouchHands(app)],
          'controller' => [pad],
          _ => [MouseHands(app), pad, TouchHands(app)],
        };
        final name = '${width}x$height-$kind';
        await _look(app, '$name-1-start');
        await _chooseSeed(hands.first, full.seed);
        await hands.first.button('Start battle');
        await _play(app, full, hands, pad, pictures: name);
        await _look(app, '$name-9-victory');
        await _saveLog(
          app,
          hands.last,
          'reference_battle-seed-329',
          'FULL-$name',
        );
        await app.page.close();
        stdout.writeln('Full battle by $name');
      }
    }
  }

  /// A1 to A7: every script that needs no illegal command.
  Future<void> _testSetups() async {
    final app = await _open(1280, 800);
    final hands = MouseHands(app);
    app.fileToChoose = File('$milestone/action-scripts.json').absolute.path;
    Future<void> start(BattleScript script) async {
      await hands.button('Test setup');
      await hands.button(script.id);
      await hands.button('Start battle');
    }

    Future<void> leave() async {
      await hands.openMenu();
      await hands.button('Leave battle');
      await app.wait('Start battle');
    }

    for (final script in scripts) {
      if (_reject(script)) continue;
      await start(script);
      await _play(app, script, [hands], null);
      if (await app.find('Victory') == null &&
          await app.find('Defeat') == null) {
        await hands.openMenu();
      }
      await _saveLog(app, hands, script.id, script.id);
      await leave();
      stdout.writeln('${script.id} played');
    }

    // A2: Blade on the objective has no Seize.
    await start(
      scripts.singleWhere((script) => script.id == 'A2_ineligible_rejected'),
    );
    await hands.tile((column: 5, row: 1));
    await hands.tile((column: 6, row: 1));
    await app.wait('Wait');
    if (await app.find('Seize') != null) problems.add('Blade can seize');
    await _look(app, 'A2-blade-has-no-seize');
    await app.page.close();
  }

  bool _reject(BattleScript script) =>
      (runScript(pack, script)['rejected']! as List).isNotEmpty;

  /// L1.
  Future<void> _skins() async {
    final app = await _open(1280, 800);
    final hands = TouchHands(app);
    await _chooseSeed(hands, full.seed);
    var current = 'skin-default';
    for (final skin in ['skin-alternate', 'skin-missing-image']) {
      await hands.button(current);
      await hands.button(skin);
      current = skin;
      await hands.button('Start battle');
      await _play(app, full, [hands], null, pictures: skin);
      final message = (await app.shown()).where(
        (shown) => shown.text.contains('does_not_exist.png'),
      );
      if (message.isEmpty == (skin == 'skin-missing-image')) {
        problems.add('$skin: wrong message about missing images');
      }
      await _saveLog(app, hands, 'reference_battle-seed-329', 'FULL-$skin');
      await hands.button('Leave battle');
      await app.wait('Start battle');
      stdout.writeln('Full battle under $skin');
    }
    await app.page.close();
  }

  Future<void> _refusedPack() async {
    final app = await _open(844, 390);
    final hands = TouchHands(app);
    await hands.button('Open pack');
    await app.wait('Reference battle');
    app.fileToChoose = File('$milestone/broken-packs/unit_on_wall.json')
        .absolute
        .path;
    await hands.button('Open pack');
    await waitFor('the reason', () async {
      final shown = await app.shown();
      return shown.any((one) => one.text.contains('unit_on_wall at '))
          ? true
          : null;
    });
    await _look(app, 'refused-pack', mayScroll: true);
    app.fileToChoose = File('$milestone/reference-battle.json').absolute.path;
    await hands.button('Open pack');
    await waitFor('the reason to go', () async {
      final shown = await app.shown();
      return shown.any((one) => one.text.contains('unit_on_wall'))
          ? null
          : true;
    });
    await hands.button('Start battle');
    await app.wait('End turn');
    await app.page.close();
    stdout.writeln('A broken pack was refused and a good one opened');
  }

  /// The sizes left on an iPhone beside its notch, in both directions.
  Future<void> _phone() async {
    for (final (width, height) in [(390, 763), (750, 369)]) {
      final app = await _open(width, height, pixelRatio: 3, isPhone: true);
      final hands = TouchHands(app);
      final name = 'phone-${width}x$height';
      await _look(app, '$name-1-start', mayScroll: true);
      await hands.button('Start battle');
      await _play(
        app,
        BattleScript(
          id: name,
          seed: 1,
          commands: full.commands.take(4).toList(),
        ),
        [hands],
        null,
        pictures: name,
      );
      await app.page.close();
      stdout.writeln('Played at $name');
    }
  }

  /// Leaves a battle for [offline] to finish.
  Future<void> _leaveMidway() async {
    final app = await _open(844, 390, pixelRatio: 3);
    final hands = TouchHands(app);
    await _chooseSeed(hands, full.seed);
    await hands.button('Start battle');
    await _play(app, _part(full.commands.take(_leftAfter)), [hands], null);
    await _waitUntilStored(app);
    stdout.writeln('Left a battle after $_leftAfter actions');
  }

  static const _leftAfter = 9;

  BattleScript _part(Iterable<Command> commands) =>
      BattleScript(id: full.id, seed: full.seed, commands: commands.toList());

  /// U5 as far as a computer can show it: no server, a new browser process, the
  /// same battle.
  Future<void> offline() async {
    final app = await _open(844, 390, pixelRatio: 3);
    final hands = TouchHands(app);
    await _look(app, 'offline-1-start');
    await hands.button('Continue saved battle');
    await _play(app, full, [hands], null, from: _leftAfter);
    await _look(app, 'offline-9-victory');
    await _saveLog(app, hands, 'reference_battle-seed-329', 'FULL-offline');
    await hands.button('Leave battle');
    await app.reload();
    await hands.button('skin-default');
    await hands.button('skin-alternate');
    await hands.button('Continue saved battle');
    await app.wait('Victory');
    await _look(app, 'offline-alternate');
    stdout.writeln('Finished the battle without a server');
  }

  Future<void> _chooseSeed(Hands hands, int seed) async {
    await hands.button('Change seed');
    for (final digit in '$seed'.split('')) {
      await hands.button(digit);
    }
    await hands.button('Use seed');
    await hands.app.wait('Change seed');
  }

  /// Plays [script] from action number [from], as A8 asks: before each attack
  /// it opens the forecast and takes the move back.
  Future<void> _play(
    App app,
    BattleScript script,
    List<Hands> allHands,
    PadHands? pad, {
    String? pictures,
    int from = 0,
  }) async {
    // Says where units are and who else could act.
    final battle = Battle(pack, seed: script.seed, setup: script.setup);
    script.commands.take(from).forEach(battle.apply);
    await app.wait('End turn');
    pad?.cursor = _firstReady(battle);
    var number = 1;
    Future<void> look(String what) async {
      if (pictures == null || number > 7) return;
      await _look(app, '$pictures-${++number}-$what');
    }

    for (final (index, command) in script.commands.skip(from).indexed) {
      final hands = allHands[index % allHands.length];
      Future<void> tile(Tile tile) async {
        await hands.tile(tile);
        pad?.cursor = tile;
      }

      switch (command) {
        case EndPhase():
          await hands.openEndTurn();
          if (_firstReady(battle) != null) await hands.button('End anyway');
        case UnitCommand(:final unit, :final to, :final kind, :final target):
          await tile(battle.livingUnit(unit)!.tile);
          await app.wait('Cancel');
          await look('reachable');
          await tile(to);
          await app.wait('Undo move');
          if (kind == ActionKind.attack) {
            final attack =
                'Attack ${battle.livingUnit(target)!.definition.name}';
            await look('actions');
            await hands.button(attack);
            await app.wait('Back');
            await look('forecast');
            await hands.back('Back');
            await hands.back('Undo move');
            await app.wait('Cancel');
            await tile(to);
            await hands.button(attack);
          }
          await hands.button(switch (kind) {
            ActionKind.attack => 'Attack',
            ActionKind.wait => 'Wait',
            ActionKind.seize => 'Seize',
          });
      }
      battle.apply(command);
      if (command is EndPhase ||
          command is UnitCommand && command.kind != ActionKind.wait) {
        await app.wait('Skip');
        if (index < 6) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          await look(command is EndPhase ? 'phase' : 'strike');
        }
        // The results may end on their own in the meantime.
        if (await app.find('Skip') != null) await hands.skip();
      }
      await app.waitForAny(['End turn', 'Victory', 'Defeat']);
    }
  }

  static Tile? _firstReady(Battle battle) {
    for (final unit in battle.units) {
      if (unit.isAlive &&
          !unit.hasActed &&
          unit.definition.faction == battle.currentFaction.id) {
        return unit.tile;
      }
    }
    return null;
  }

  /// Saves through the app and takes the file out of the browser's downloads.
  Future<void> _saveLog(App app, Hands hands, String file, String name) async {
    await hands.button('Save log');
    final download = File('${downloads.path}/$file.json');
    await waitFor('$file.json to be downloaded', () {
      return download.existsSync() && download.lengthSync() > 0 ? true : null;
    });
    _keep('app', name, download.readAsStringSync());
    download.deleteSync();
  }

  void _keep(String folder, String name, String log) =>
      File('${output.path}/$folder/$name.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(log);

  /// Saves a picture and checks that nothing shown is cut off (U1).
  Future<void> _look(App app, String name, {bool mayScroll = false}) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await app.picture('${output.path}/pictures/$name.png');
    if (mayScroll) return;
    for (final (:text, :at, hasFocus: _) in await app.shown()) {
      if (at.left < -1 ||
          at.top < -1 ||
          at.right > app.width + 1 ||
          at.bottom > app.height + 1) {
        problems.add('$name: "$text" is cut off at $at');
      }
    }
  }
}
