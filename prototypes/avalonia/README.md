# C#/.NET and Avalonia prototype

So far this is the battle rules, pack validation, a headless runner and a desktop editor with a battle preview. There is no player app or browser build yet.

## Check everything

Needs Python 3.10 and the .NET 10 SDK. Set `DOTNET_ROOT` if the SDK is not on `PATH`. From the repository folder, on Windows or Linux:

    python prototypes/avalonia/check.py

It runs the rule and editor tests, gives every broken pack to the check command, plays every shared script twice, compares the logs with the expected ones and checks that both runs are identical. Output goes to `out/`, which Git ignores. It takes about 20 seconds, mostly in the editor tests.

The editor tests use the real window without a screen. To look at what they saw, set `PROMETHEUS_SCREENSHOTS` to a folder first.

## Open the editor

After a check, from this folder:

    dotnet src/Prometheus.Editor/bin/Release/net10.0/Prometheus.Editor.dll [pack.json]

Without a pack, it opens a new copy of the reference battle. **Play** starts the preview, and stays off while the pack has problems. The skins in `milestone-0/art` are listed at the top right, and **Load skin** opens any other skin file.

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
| `src/Prometheus.Presentation` | Skins, the board, and `BattleSession`, which holds one person's selection and move. For both apps. |
| `src/Prometheus.Editor` | The editor. `WorkingCopy` holds the pack, its history and its file, and `PackEdits` holds the edits. Neither uses the interface. |
| `tests/` | Rule, validation and runner tests, and editor tests that use the window by pointer and keyboard. They never read the expected logs. |
| [SESSION_LOG.md](SESSION_LOG.md) | What was done, tested and guessed in each session. |

An interface creates a `Battle`, sends each choice to `Submit`, and draws from `Units` and `Events`. Reachable tiles, targets and forecasts are queries that never change the battle.

## Packages

| Used by | Package | Licence |
| --- | --- | --- |
| Editor | Avalonia 12.2.1, with its Desktop, Themes.Fluent and Fonts.Inter packages | MIT |
| Editor, through Avalonia | SkiaSharp, HarfBuzzSharp, MicroCom, Tmds.DBus | MIT |
| Editor, through Avalonia | ANGLE for Windows | BSD 3-clause |
| Tests | xunit 2.9.3, xunit.v3 3.2.2 and xunit.runner.visualstudio 3.1.4 | Apache-2.0 |
| Tests | Avalonia.Headless.XUnit 12.2.1, Microsoft.NET.Test.Sdk 17.14.1 | MIT |

The Inter font itself uses the SIL Open Font License. The rules and runner use no packages.

Avalonia normally adds `Avalonia.BuildServices`, which sends build telemetry. `Directory.Build.targets` leaves it out.
