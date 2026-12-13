# C#/.NET and Avalonia prototype

A tactics battle, its editor and a headless runner over one set of rules. The player app runs on Windows, on Linux and in a browser. The editor runs on Windows and Linux.

[ACCEPTANCE.md](ACCEPTANCE.md) says what passes and what is untested. [DEPENDENCIES.md](DEPENDENCIES.md) lists every package and licence. [SESSION_LOG.md](SESSION_LOG.md) has the history and everything that had to be guessed.

## Set up

1. Install Python 3.10 or newer, and the [.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0). Neither needs administrator rights if you unpack the SDK into a folder of your own.
2. If `dotnet` is not on your `PATH`, set `DOTNET_ROOT` to the SDK's folder.
3. For the browser version only, run `dotnet workload install wasm-tools`.

Packages download themselves at the first build. On Linux, use `python3` where this page says `python`. Run every command from the repository folder.

## Build and run

| Command | Result |
| --- | --- |
| `python prototypes/avalonia/check.py` | Tests everything except the browser, in one or two minutes |
| `python prototypes/avalonia/check.py --browser` | Also builds the browser version and plays it in Chrome or Edge, about four minutes more |
| `python prototypes/avalonia/build.py web` | The browser player, in `out/web` |
| `python prototypes/avalonia/serve.py` | Serves it at <http://localhost:8080/> |
| `python prototypes/avalonia/build.py windows` | The editor and player for Windows, in `out/windows` |
| `python prototypes/avalonia/build.py linux` | The same for Linux, in `out/linux`. Either can be built on both systems. |

While working on one app, start it directly from this folder:

    dotnet run --project src/Prometheus.Editor -- [pack.json]
    dotnet run --project src/Prometheus.Player.Desktop -- [pack.json] [--seed 329] [--size 844x390] [--logs <folder>]

Git ignores `out/`, so it is safe to delete.

## Play a battle

Choose a seed and press **Start battle**. **Start from** lists the prepared states in the shared scripts, which is the quick way to try A1 to A5.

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

**Save log** is in the menu. The desktop app saves to `Prometheus logs` in your documents folder unless `--logs` names another. The browser downloads it.

The browser version also keeps the battle after every action. **Continue battle** on the start screen goes on from there, even offline.

## Put it on an iPhone

This is untested. `serve.py` only serves the same computer, and an iPhone needs an HTTPS address to keep the app offline.

1. Copy everything in `out/web` to any HTTPS file host. It works from a subfolder.
2. Open the address in Safari, wait for the start screen, then choose Share and Add to Home Screen.
3. Open it once from the home screen while online. It should then work offline.

A new version replaces the old one after every page using it has closed.

## Use the editor

Without a pack, it opens a new copy of the reference battle. **Play** starts the preview, which is the player app's battle screen, and stays off while the pack has problems. The skins in `milestone-0/art` are listed at the top right, and **Load skin** opens any other skin file.

## Check a pack or run scripts

From this folder, after a check:

    dotnet src/Prometheus.Runner/bin/Release/net10.0/Prometheus.Runner.dll check <pack.json>
    dotnet src/Prometheus.Runner/bin/Release/net10.0/Prometheus.Runner.dll <pack.json> <scripts.json> <output folder>

The first prints `{"opens_for_editing": ..., "problems": [{"code", "at"}]}`, as in `expected.json`. Exit code 0 means ready to play, 1 means it has problems, and 2 means the file could not be read. A file that is not valid JSON gives the code `invalid_json` with an empty location.

The second exits with 0 when every script ran, 1 when something could not run, and 2 when the arguments were wrong.

## Where things are

| Place | Contents |
| --- | --- |
| `src/Prometheus.Simulation` | The rules, with no interface code and no packages. Start at `Battle.cs`. |
| `.../Combat.cs`, `Map.cs`, `Dice.cs` | One exchange, movement, and the dice |
| `.../PackFile.cs` | Opens a pack or says why it cannot open. It reads field names and types from the `Pack` records, so a new field needs no second list. |
| `.../PlayRules.cs` | Every problem that blocks play |
| `src/Prometheus.Runner` | The headless runner and check command |
| `src/Prometheus.Presentation` | The battle screen for both apps, skins and the supplied battle. `BattleSession` holds one person's selection and move, `BattleReplay` shows what happened one event at a time, and neither knows about windows. `CommandPage` turns keys and gamepads into the same few commands. |
| `src/Prometheus.Player` | The player app without anything that belongs to one platform. A host fills in `Platform`. |
| `src/Prometheus.Player.Desktop` | The Windows and Linux host: options, saved logs, and gamepads through SDL |
| `src/Prometheus.Player.Browser` | The browser host. `Page.cs` and `wwwroot/platform.js` are the two halves of everything it needs from the browser. `wwwroot/service-worker.js` keeps the files for offline play. |
| `src/Prometheus.Editor` | The editor. `WorkingCopy` holds the pack, its history and its file, and `PackEdits` holds the edits. Neither uses the interface. |
| `tests/` | Described below |
| `check.py`, `build.py`, `serve.py` | The commands above. `dotnet_tools.py` finds the SDK for them. |

An interface creates a `Battle`, sends each choice to `Submit`, and draws from `Units` and `Events`. Reachable tiles, targets and forecasts are queries that never change the battle. That is why the editor, both players and the runner give the same log.

**To change a rule,** start in `Prometheus.Simulation` and its tests. A new pack field goes in the records in `Pack.cs`. A new rule type also needs its check in `PlayRules.cs`, its words in `Person.cs` and its form in the editor's `RulesForm.cs`.

## Tests

| Project | What it covers |
| --- | --- |
| `Prometheus.Simulation.Tests` | Rules, validation and the runner. A few seconds, so run it often: `dotnet test tests/Prometheus.Simulation.Tests -c Release`. |
| `Prometheus.Editor.Tests`, `Prometheus.Player.Tests` | The real windows, without a screen, by simulated mouse, touch, gamepad and keyboard |
| `Prometheus.Browser.Tests` | The built page in a real Chrome or Edge. It is not in the solution, because it needs `build.py web` first. |

No test reads the expected logs. The apps save their logs, and `check.py` compares those.

| Variable | Use |
| --- | --- |
| `PROMETHEUS_SCREENSHOTS` | A folder for pictures of what the tests saw |
| `PROMETHEUS_BROWSER` | The program file of Chrome or Edge, if it is not found |
| `PROMETHEUS_BROWSER_VISIBLE` | Set to 1 to watch the browser tests |
| `PROMETHEUS_PYTHON` | The Python that runs `serve.py` when the browser tests are started without `check.py` |

A page drawn by Avalonia is one picture with no elements in it, so the browser tests ask `Inspector.cs` where the buttons are. It can only look, apart from running scripts with the rules in the page.
