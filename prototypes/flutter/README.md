# Dart and Flutter prototype

| Path | Contents |
| --- | --- |
| `battle/` | The battle rules as a plain Dart package with no Flutter dependency. The editor and player app share it. |
| `battle/bin/run_scripts.dart` | The headless runner. |
| `battle/bin/check_pack.dart` | Checks one pack and prints its problems as JSON. |
| `board/` | Flutter package that loads skins and draws a map. `board/assets/art/` is an exact copy of `milestone-0/art/`, and a test keeps it so. |
| `play/` | Flutter package that plays one battle by mouse, touch, controller or keyboard. The player app and the editor's preview both show it. |
| `player/` | The desktop player app. |
| `editor/` | The desktop editor, with its battle preview. |
| `check.py` | Every check in one command, on Windows and Linux. |
| `SESSION_LOG.md` | Progress, evidence and guesses. |

Needs Flutter 3.50.3, which includes Dart 3.14.3, and Python 3.10 or newer. Building the Windows app also needs the Visual Studio C++ tools. Building on Linux needs the packages Flutter lists for Linux desktop. Run these from the repository root.

**All checks:**

```
python prototypes/flutter/check.py --dart <path to dart, or dart.bat on Windows>
```

`--dart` can be left out if Dart is on `PATH` or the `DART` variable points to it. Flutter must be beside Dart, as it is in the Flutter SDK. With only Dart, add `--rules-only`. The command checks the frozen files, formatting and analysis, runs the tests of all five packages, runs the headless runner twice, compares the first run with the expected logs and compares the two runs with each other. It also compares the logs that the player app's tests saved through its interface.

**Run the player app**, from `prototypes/flutter/player/`:

```
flutter build windows --release
build/windows/x64/runner/Release/prometheus_player.exe <pack.json>
```

On Linux, use `flutter build linux --release` and `build/linux/x64/release/bundle/prometheus_player`. Without a pack it opens its own copy of the reference battle. **Test setup** opens a file such as `milestone-0/action-scripts.json` and starts from one script's seed and starting state. The player still gives the commands.

| | Mouse or touch | Controller | Keyboard |
| --- | --- | --- | --- |
| Choose | Press a tile or button | Direction pad or left stick, then A | Arrows, then Enter |
| Go back, undo a move, skip results | The button, or right-click the map | B | Escape |
| Next or previous ready unit | | RB or LB | E or Q |
| Battle menu: end turn, save log, restart, skin, speed | **Menu** | Start | M |

Controllers are read through XInput on Windows and the kernel's joystick devices on Linux. Other controllers need a tool that makes them look like an Xbox one.

**Tour of the player's real window**, from the same folder. It plays the full battle at 1280 by 800 and at 844 by 390 and checks that nothing is cut off. The last part is optional and saves pictures.

```
flutter test integration_test -d windows --dart-define=PICTURES=build/pictures
```

**Run the editor**, from `prototypes/flutter/editor/`:

```
flutter build windows --release
build/windows/x64/runner/Release/prometheus_editor.exe <pack.json>
```

On Linux, use `flutter build linux --release` and `build/linux/x64/release/bundle/prometheus_editor`. The pack is optional. **Open** accepts a typed path too.

**Tour of the editor's real window**, from the same folder. It edits, saves, plays, changes skin and opens the broken packs. The last part is optional and saves pictures.

```
flutter test integration_test -d windows --dart-define=PICTURES=build/pictures
```

**Check one pack**, after `dart pub get` in `battle/`:

```
dart run prototypes/flutter/battle/bin/check_pack.dart <pack.json>
```

It prints `{"opens_for_editing": true, "problems": [{"code", "at"}]}`. It exits with 0 when the pack can be played, 1 when it has problems or is not valid JSON, 2 when the file cannot be read and 64 when the arguments are wrong.

**Headless runner alone**, after `dart pub get` in `battle/`:

```
dart run prototypes/flutter/battle/bin/run_scripts.dart <pack.json> <scripts.json> <output folder>
```

It exits with 0 when every script ran, 1 when something failed and 64 when the arguments are wrong. If one script fails, the others still run.

**Using the rules from an app:** create a `Battle` from a `Pack` and a seed, then call `apply` with a command. `reachableTiles`, `targetsFrom`, `canSeizeAt` and `forecast` answer what a menu needs without changing the battle. `apply` uses the same definitions. `battleLog` gives the saved log form.

**One definition of the format:** `battle/lib/src/format.dart` lists every field, type and choice. Validation checks against it and the editor builds its forms from it.

**Packages:** `crypto` and `ffi` at run time, `test` and `lints` for development, all from the Dart team. `flutter_lints` and `material_ui` come from the Flutter team. All are under the BSD 3-clause licence.

**Assets:** the art is the supplied CC0 set, credited in `board/assets/art/SOURCES.md`. The Windows app icon is the one from Flutter's project template, under Flutter's BSD 3-clause licence.
