# Dart and Flutter prototype

A battle editor, a player app and a headless runner over one set of rules. The player app also runs in a browser.

- [ACCEPTANCE.md](ACCEPTANCE.md): what passes, what is untested, and measurements
- [DEPENDENCIES.md](DEPENDENCIES.md): every package and its licence
- [SESSION_LOG.md](SESSION_LOG.md): progress, defects and guesses

## Set up

You need:

1. [Flutter 3.50.3](https://docs.flutter.dev/install/archive), which includes Dart 3.14.3.
2. Python 3.10 or newer.
3. On Windows, Visual Studio with "Desktop development with C++". On Linux, the packages Flutter lists for Linux desktop.
4. Chrome or Edge, for the browser version only.

Run everything below from the repository root. `<dart>` is the `dart` inside Flutter's `bin` folder, or `dart.bat` on Windows. Leave out `--dart` if it is on `PATH` or in the `DART` variable. Use `python3` on Linux.

Then run every check, which takes about two minutes:

```
python prototypes/flutter/check.py --dart <dart>
```

## Build and run

**Player app and editor, for Windows or Linux:**

```
python prototypes/flutter/package.py --dart <dart>
```

This writes a folder and an archive for each app to `prototypes/flutter/build/packages/`. Start `prometheus_player` or `prometheus_editor` inside it, with a pack file as an optional argument. Each system builds its own version. Linux computers also need GTK 3 and OpenGL ES, usually called `libgtk-3-0` and `libgles2`.

While changing code, run `flutter run -d windows` or `flutter run -d linux` in `player/` or `editor/`.

**Browser version of the player app:**

```
python prototypes/flutter/browser.py build --dart <dart>
python prototypes/flutter/browser.py serve
```

Then open `http://localhost:8080/`. The result is the folder `player/build/web/`, which any web server can offer at any address.

### On an iPhone

Untested on a real one. It needs an HTTPS address, because browsers do not store apps from plain HTTP.

1. Put `player/build/web/` on an HTTPS server and open it in Safari.
2. Choose **Share**, then **Add to Home Screen**.
3. Open it from the home screen once while connected and wait for the start page, then a few seconds more. After that it should open without a connection.

A new version downloads in the background and is used the next time the app opens.

## Play

| | Mouse or touch | Controller | Keyboard |
| --- | --- | --- | --- |
| Choose | Press a tile or button | Direction pad or left stick, then A | Arrows, then Enter |
| Go back, undo a move, skip results | The button, or right-click the map | B | Escape |
| Next or previous ready unit | | RB or LB | E or Q |
| Battle menu: end turn, save log, restart, skin, speed | **Menu** | Start | M |

**Test setup** opens a file such as `milestone-0/action-scripts.json` and starts from one script's seed and starting state. The player still gives the commands. The editor's preview has it too.

The browser version differs in four ways:

- It keeps the battle after every action. **Continue saved battle** returns to it, even after closing the browser. There is one save, and the first action of another battle replaces it.
- A saved log goes to the browser's downloads.
- Opening a file needs a touch, a click or a key, since browsers ignore controllers there.
- It offers only the supplied skins, because a browser cannot read the images beside a skin file.

Desktop controllers are read through XInput on Windows and the kernel's joystick devices on Linux. Other controllers need a tool that makes them look like an Xbox one.

## Find your way round

| Path | Contents |
| --- | --- |
| `battle/` | The rules as a plain Dart package without Flutter |
| `board/` | Loads skins and draws a map. `board/assets/art/` is an exact copy of `milestone-0/art/`. |
| `play/` | Plays one battle by any input. The player app and the editor's preview both show it. |
| `player/` | The player app: the start page, and what each system needs to start it. `web/` is the browser's part. |
| `player/tool/` | Drives the built app in a real browser |
| `editor/` | The editor and its preview |
| `check.py`, `browser.py`, `package.py` | The commands above |

Each package depends only on the ones above it, and `editor/` does not use `player/`.

| To change | Start at |
| --- | --- |
| A combat number or the order of strikes | `battle/lib/src/combat.dart` |
| Phases, actions and objectives | `battle/lib/src/battle.dart` |
| What enemies do | `battle/lib/src/ai.dart` |
| The pack format. Reading, validation and the editor's forms all use it. | `battle/lib/src/format.dart` |
| Problems that block play | `battle/lib/src/validation.dart` |
| What a player can do next | `play/lib/src/battle_session.dart` |
| The battle screen | `play/lib/src/battle_view.dart` |
| How results are shown, and how fast | `play/lib/src/playback.dart` |
| Files, controllers or saves on one system | `play/lib/src/`, in the files ending in `_native`, `_web` or `_none`. `play/lib/play.dart` chooses between them. |
| Offline loading | `player/web/service_worker.js` |

A screen never decides a rule. It asks a `Battle` what is possible through `reachableTiles`, `targetsFrom`, `canSeizeAt` and `forecast`, and commits through `apply`, which uses the same definitions.

## Tests

| Command | What it does |
| --- | --- |
| `check.py` | Checks the frozen files, formatting and analysis, runs every package's tests, and compares the logs from the headless runner and from the player app's tests. `--rules-only` needs Dart alone and takes a few seconds. |
| `browser.py check` | Plays the built browser version in Chrome or Edge by mouse, touch and a stand-in controller, stops the server, and continues offline. Compares all logs and saves pictures. About four minutes. `--browser` names another browser, and `--show` opens its window. |
| `flutter test integration_test -d windows` | Run in `player/` or `editor/`. Tours the app's real window. Use `-d linux` on Linux. Add `--dart-define=PICTURES=build/pictures` to save pictures. |
| `package.py --measure`, `browser.py measure` | Time the start and measure memory |

**Headless tools**, after `dart pub get` in `battle/`:

```
dart run prototypes/flutter/battle/bin/run_scripts.dart <pack.json> <scripts.json> <output folder>
dart run prototypes/flutter/battle/bin/check_pack.dart <pack.json>
```

The runner exits with 0 when every script ran, 1 when something failed and 64 when the arguments are wrong. If one script fails, the others still run.

The checker prints `{"opens_for_editing": true, "problems": [{"code", "at"}]}`. It exits with 0 when the pack can be played, 1 when it has problems or is not valid JSON, 2 when the file cannot be read and 64 when the arguments are wrong.
