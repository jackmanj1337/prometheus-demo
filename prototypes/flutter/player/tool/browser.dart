import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Chrome or Edge, driven through its own debugging protocol.
final class Browser {
  Browser._(this._process, this._socket) {
    _socket.listen(_receive, onDone: () => _isOpen = false);
  }

  /// Starts [executable] with its data in [profile]. With [isShown], its
  /// window can be watched.
  static Future<Browser> start(
    String executable,
    String profile, {
    required bool isShown,
  }) async {
    final port = File('$profile/DevToolsActivePort');
    if (port.existsSync()) port.deleteSync();
    final process = await Process.start(executable, [
      '--user-data-dir=$profile',
      '--remote-debugging-port=0',
      '--no-first-run',
      '--no-default-browser-check',
      '--disable-background-networking',
      '--disable-sync',
      // Otherwise a covered window stops drawing.
      '--disable-backgrounding-occluded-windows',
      '--disable-renderer-backgrounding',
      if (!isShown) '--headless=new',
      'about:blank',
    ]);
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    final [number, path] = await waitFor('the browser to start', () async {
      final lines = port.existsSync()
          ? port.readAsLinesSync()
          : const <String>[];
      return lines.length == 2 ? lines : null;
    });
    final socket = await WebSocket.connect('ws://127.0.0.1:$number$path');
    return Browser._(process, socket);
  }

  final Process _process;
  final WebSocket _socket;
  final Map<int, Completer<Map<String, Object?>>> _waiting = {};
  final _events = StreamController<BrowserEvent>.broadcast(sync: true);
  int _last = 0;
  bool _isOpen = true;

  Stream<BrowserEvent> get events => _events.stream;

  void _receive(Object? message) {
    final json = (jsonDecode(message! as String) as Map)
        .cast<String, Object?>();
    final answer = _waiting.remove(json['id']);
    if (answer == null) {
      _events.add((
        session: json['sessionId'] as String?,
        method: json['method'] as String? ?? '',
        values: (json['params'] as Map? ?? const {}).cast(),
      ));
    } else if (json['error'] case final error?) {
      answer.completeError(StateError('$error'));
    } else {
      answer.complete((json['result']! as Map).cast());
    }
  }

  Future<Map<String, Object?>> send(
    String method, [
    Map<String, Object?> values = const {},
    String? session,
  ]) {
    if (!_isOpen) throw StateError('The browser has closed');
    final answer = _waiting[++_last] = Completer();
    _socket.add(
      jsonEncode({
        'id': _last,
        'method': method,
        'params': values,
        'sessionId': ?session,
      }),
    );
    return answer.future.timeout(const Duration(seconds: 60));
  }

  Future<Page> openPage() async {
    final target = await send('Target.createTarget', {'url': 'about:blank'});
    final attached = await send('Target.attachToTarget', {
      'targetId': target['targetId'],
      'flatten': true,
    });
    return Page(
      this,
      target['targetId']! as String,
      attached['sessionId']! as String,
    );
  }

  /// Closes the browser the way a person would, so that it keeps its data.
  Future<void> close() async {
    await send('Browser.close');
    await _process.exitCode.timeout(const Duration(seconds: 30));
  }

  void kill() => _process.kill();
}

typedef BrowserEvent = ({
  String? session,
  String method,
  Map<String, Object?> values,
});

/// One tab.
final class Page {
  Page(this.browser, this._target, this._session);

  final Browser browser;
  final String _target;
  final String _session;

  Stream<BrowserEvent> get events =>
      browser.events.where((event) => event.session == _session);

  Future<Map<String, Object?>> send(
    String method, [
    Map<String, Object?> values = const {},
  ]) => browser.send(method, values, _session);

  Future<Object?> evaluate(String script) async {
    final answer = await send('Runtime.evaluate', {
      'expression': script,
      'returnByValue': true,
      'awaitPromise': true,
    });
    if (answer['exceptionDetails'] case final Map<Object?, Object?> error) {
      throw StateError('In the page: ${jsonEncode(error)}');
    }
    return (answer['result']! as Map)['value'];
  }

  Future<void> close() =>
      browser.send('Target.closeTarget', {'targetId': _target});
}

/// Asks [read] again until it gives something.
Future<T> waitFor<T extends Object>(
  String what,
  FutureOr<T?> Function() read, {
  int seconds = 30,
}) async {
  final watch = Stopwatch()..start();
  while (watch.elapsed.inSeconds < seconds) {
    if (await read() case final found?) return found;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  throw TimeoutException('Waited $seconds seconds for $what');
}
