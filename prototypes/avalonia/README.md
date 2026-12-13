# C#/.NET and Avalonia prototype

So far this is the battle rules, pack validation, a headless runner, a desktop editor with a battle preview, and a desktop player app. There is no browser build yet.

## Check everything

Needs Python 3.10 and the .NET 10 SDK. Set `DOTNET_ROOT` if the SDK is not on `PATH`. From the repository folder, on Windows or Linux:

    python prototypes/avalonia/check.py

It runs the rule, editor and player tests, gives every broken pack to the check command, plays every shared script twice, compares the logs with the expected ones and checks that both runs are identical. It also compares the logs that the player app saved while the tests played 16 scripts through its window. Output goes to `out/`, which Git ignores.

It takes about a minute, nearly all in the window tests. For a quick check while changing rules, `dotnet test tests/Prometheus.Simulation.Tests -c Release` takes a few seconds.

The editor and player tests use the real windows without a screen. To look at what they saw, set `PROMETHEUS_SCREENSHOTS` to a folder first.

## Play a battle

After a check, from this folder:

    dotnet src/Prometheus.Player.Desktop/bin/Release/net10.0/Prometheus.Player.Desktop.dll [pack.json] [--seed 329] [--size 844x390] [--logs <folder>]

Choose a seed and press **Start battle**. **Start from** lists the prepared states in the shared scripts, which is the quick way to try A1 to A5. Logs are saved to `Prometheus logs` in your documents folder unless `--logs` names another, and the app says where.

| | Mouse or touch | Gamepad | Keyboard |
| --- | --- | --- | --- |
| Choose | Press it | Stick or D-pad, then A | Arrows, then Enter |
| Back, or cancel a move | Its button, or right click | B | Esc |
| Next unit or target | Press it | LB, RB | Tab |
| End turn | Its button | Y | E |
| Menu | Its button | Start, X, or A on an empty tile | M |
| While watching the enemy | Press the map for the next event | A for next, B to skip to the end | Enter, Esc |
| Scroll what happened | Drag or wheel | Right stick | Page Up, Page Down |

Buttons are named by position, as on an Xbox pad. Opening a pack uses the system's file dialog, so that one step needs a pointer or keyboard.

## Open the editor

After a check, from this folder:

    dotnet src/Prometheus.Editor/bin/Release/net10.0/Prometheus.Editor.dll [pack.json]

Without a pack, it opens a new copy of the reference battle. **Play** starts the preview, which is the player app's battle screen, and stays off while the pack has problems. The skins in `milestone-0/art` are listed at the top right, and **Load skin** opens any other skin file.

## Check one pack

    dotnet src/Prometheus.Runner/bin/Release/net10.0/Prometheus.Runner.dll check <pack.json>

It prints `{"opens_for_editing": ..., "problems": [{"code", "at"}]}`, as in `expected.json`. Exit code 0 means ready to play, 1 means it has problems, and 2 means the file could not be read. A file that is not valid JSON gives the code `invalid_json` with an empty location.

## Run scripts

After a check, from this folder:

    dotnet src/Prometheus.Runner/bin/Release/net10.0/Prometheus.Runner.dll <pack.json> <scripts.json> <output folder>

Exit code 0 means every script ran, 1 means something could not run, and 2 means the arguments were wrong.

## Where things are

| Place | Contents |
| --- | --- |
| `src/Prometheus.Simulation` | The rules. No interface code, so the editor and player app can both use it. Start at `Battle.cs`. |
| `src/Prometheus.Simulation/PackFile.cs` | Opens a pack or says why it cannot open. It reads field names and types from the `Pack` records, so a new field needs no second list. |
| `src/Prometheus.Simulation/PlayRules.cs` | Every problem that blocks play. |
| `src/Prometheus.Runner` | The headless runner and check command. |
| `src/Prometheus.Presentation` | The battle screen for both apps, skins and the supplied battle. `BattleSession` holds one person's selection and move, `BattleReplay` shows what happened one event at a time, and neither knows about windows. `CommandPage` turns keys and gamepads into the same few commands. |
| `src/Prometheus.Player` | The player app without anything that belongs to one platform. A host fills in `Platform`. |
| `src/Prometheus.Player.Desktop` | The Windows and Linux host: options, saved logs and gamepads through SDL. |
| `src/Prometheus.Editor` | The editor. `WorkingCopy` holds the pack, its history and its file, and `PackEdits` holds the edits. Neither uses the interface. |
| `tests/` | Rule, validation and runner tests, and editor and player tests that use the windows by simulated mouse, touch, gamepad and keyboard. They never read the expected logs. |
| [SESSION_LOG.md](SESSION_LOG.md) | What was done, tested and guessed in each session. |

An interface creates a `Battle`, sends each choice to `Submit`, and draws from `Units` and `Events`. Reachable tiles, targets and forecasts are queries that never change the battle.

## Packages

| Used by | Package | Licence |
| --- | --- | --- |
| Both apps | Avalonia 12.2.1, with its Desktop, Themes.Fluent and Fonts.Inter packages | MIT |
| Both apps, through Avalonia | SkiaSharp, HarfBuzzSharp, MicroCom, Tmds.DBus | MIT |
| Both apps, through Avalonia | ANGLE for Windows | BSD 3-clause |
| Player app, for gamepads | ppy.SDL3-CS 2026.1002.1, which includes SDL 3 | MIT, and zlib for SDL itself |
| Tests | xunit 2.9.3, xunit.v3 3.2.2 and xunit.runner.visualstudio 3.1.4 | Apache-2.0 |
| Tests | Avalonia.Headless.XUnit 12.2.1, Microsoft.NET.Test.Sdk 17.14.1 | MIT |

The Inter font itself uses the SIL Open Font License. The rules and runner use no packages.

Avalonia normally adds `Avalonia.BuildServices`, which sends build telemetry. `Directory.Build.targets` leaves it out.
