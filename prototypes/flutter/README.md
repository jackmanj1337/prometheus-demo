# Dart and Flutter prototype

| Path | Contents |
| --- | --- |
| `battle/` | The battle rules as a plain Dart package with no Flutter dependency. The editor and player app will share it. |
| `battle/bin/run_scripts.dart` | The headless runner. |
| `battle/bin/check_pack.dart` | Checks one pack and prints its problems as JSON. |
| `board/` | Flutter package that loads skins and draws a map. The editor uses it and the player app will. `board/assets/art/` is an exact copy of `milestone-0/art/`, and a test keeps it so. |
| `editor/` | The desktop editor, with its battle preview. |
| `check.py` | Every check in one command, on Windows and Linux. |
| `SESSION_LOG.md` | Progress, evidence and guesses. |

Needs Flutter 3.50.3, which includes Dart 3.14.3, and Python 3.10 or newer. Building the Windows app also needs the Visual Studio C++ tools. Building on Linux needs the packages Flutter lists for Linux desktop. Run these from the repository root.

**All checks:**

```
python prototypes/flutter/check.py --dart <path to dart, or dart.bat on Windows>
```

`--dart` can be left out if Dart is on `PATH` or the `DART` variable points to it. Flutter must be beside Dart, as it is in the Flutter SDK. With only Dart, add `--rules-only`. The command checks the frozen files, formatting and analysis, runs the tests of all three packages, runs the headless runner twice, compares the first run with the expected logs and compares the two runs with each other.

**Run the editor**, from `prototypes/flutter/editor/`:

```
flutter build windows --release
build/windows/x64/runner/Release/prometheus_editor.exe <pack.json>
```

On Linux, use `flutter build linux --release` and `build/linux/x64/release/bundle/prometheus_editor`. The pack is optional. **Open** accepts a typed path too.

**Tour of the real window**, from the same folder. It edits, saves, plays, changes skin and opens the broken packs. The last part is optional and saves pictures.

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

**Packages:** `crypto` at run time, `test` and `lints` for development, all from the Dart team. `flutter_lints` and `material_ui` come from the Flutter team. All are under the BSD 3-clause licence.

**Assets:** the art is the supplied CC0 set, credited in `board/assets/art/SOURCES.md`. The Windows app icon is the one from Flutter's project template, under Flutter's BSD 3-clause licence.
