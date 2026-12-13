# Dart and Flutter prototype

| Path | Contents |
| --- | --- |
| `battle/` | The battle rules as a plain Dart package with no Flutter dependency. The editor and player app will share it. |
| `battle/bin/run_scripts.dart` | The headless runner. |
| `check.py` | Every check in one command, on Windows and Linux. |
| `SESSION_LOG.md` | Progress, evidence and guesses. |

Needs Dart 3.14.3, which comes with Flutter 3.50.3, and Python 3.10 or newer. Run these from the repository root.

**All checks:**

```
python prototypes/flutter/check.py --dart <path to dart, or dart.bat on Windows>
```

`--dart` can be left out if Dart is on `PATH` or the `DART` variable points to it. The command checks the frozen files, formatting and analysis, runs the tests, runs the headless runner twice, compares the first run with the expected logs and compares the two runs with each other.

**Headless runner alone**, after `dart pub get` in `battle/`:

```
dart run prototypes/flutter/battle/bin/run_scripts.dart <pack.json> <scripts.json> <output folder>
```

It exits with 0 when every script ran, 1 when something failed and 64 when the arguments are wrong. If one script fails, the others still run.

**Using the rules from an app:** create a `Battle` from a `Pack` and a seed, then call `apply` with a command. `reachableTiles`, `targetsFrom`, `canSeizeAt` and `forecast` answer what a menu needs without changing the battle. `apply` uses the same definitions. `battleLog` gives the saved log form.

**Packages:** `crypto` at run time, `test` and `lints` for development. All three come from the Dart team under the BSD 3-clause licence. No assets have been added.
