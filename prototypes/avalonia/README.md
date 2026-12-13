# C#/.NET and Avalonia prototype

So far this is the battle rules and a headless runner. There is no editor, player app or pack validation yet.

## Check everything

Needs Python 3.10 and the .NET 10 SDK. Set `DOTNET_ROOT` if the SDK is not on `PATH`. From the repository folder, on Windows or Linux:

    python prototypes/avalonia/check.py

It runs the rule tests, plays every shared script twice, compares the logs with the expected ones and checks that both runs are identical. Output goes to `out/`, which Git ignores.

## Run scripts

After a check, from this folder:

    dotnet src/Prometheus.Runner/bin/Release/net10.0/Prometheus.Runner.dll <pack.json> <scripts.json> <output folder>

Exit code 0 means every script ran, 1 means something could not run, and 2 means the arguments were wrong.

## Where things are

| Place | Contents |
| --- | --- |
| `src/Prometheus.Simulation` | The rules. No interface code, so the editor and player app can both use it. Start at `Battle.cs`. |
| `src/Prometheus.Runner` | The headless runner. |
| `tests/` | Rule, dice, combat and runner tests. They never read the expected logs. |
| [SESSION_LOG.md](SESSION_LOG.md) | What was done, tested and guessed in each session. |

An interface creates a `Battle`, sends each choice to `Submit`, and draws from `Units` and `Events`. Reachable tiles, targets and forecasts are queries that never change the battle.

## Packages

Only the tests use packages: xunit 2.9.3 and xunit.runner.visualstudio 3.1.4 (Apache-2.0), and Microsoft.NET.Test.Sdk 17.14.1 (MIT).
