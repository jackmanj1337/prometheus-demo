# Godot prototype

Godot 4.6.3 with GDScript: the battle rules, a desktop editor, and a player app for the desktop and the browser. [ACCEPTANCE.md](ACCEPTANCE.md) says what was checked and what was not. [SESSION_LOG.md](SESSION_LOG.md) has the history, the open questions and the assumptions.

## Set up

1. Install Python 3.10 or newer.
2. Download [Godot 4.6.3](https://godotengine.org/download/archive/4.6.3-stable/), the standard build, and unpack it anywhere. On Windows use the `_console.exe` program.
3. Set the `GODOT` environment variable to that program, or add `--godot <path>` to each command.
4. To build packages, also install the export templates for 4.6.3: in Godot's editor, Editor > Manage Export Templates.
5. To check the browser version, install Chrome or Edge, and run `python -m pip install -r prototypes/godot/tests/browser/requirements.txt`. A virtual environment keeps it out of the way.

Then run `python prototypes/godot/check.py`. It should end with `All checks passed.`

## Commands

Run them from the repository root. Use `python3` on Linux.

| Command | Purpose |
| --- | --- |
| `python prototypes/godot/player.py [pack.json]` | The player app. `--seed`, `--start`, `--skin`, `--logs` and `--size 844x390` are optional |
| `python prototypes/godot/editor.py [pack.json]` | The editor. Without a pack it opens the reference battle |
| `python prototypes/godot/check.py` | Everything that needs no window: shared files, tests, broken packs, two runs of the shared scripts, comparison with the expected logs. About 8 seconds |
| `python prototypes/godot/run.py <pack.json> <scripts.json> <output folder>` | The headless runner. Exits with 0 only when every script ran |
| `python prototypes/godot/check_pack.py <pack.json>` | One pack's problems as JSON, in the form of `broken-packs/expected.json`. Exits with 0 for a playable pack, 1 for problems, 2 if the check could not run |
| `python prototypes/godot/build.py [web] [windows] [linux]` | Build packages into `out/`. Without a name, all of them. Either system can build all three |
| `python prototypes/godot/serve.py` | Serve the browser version at http://localhost:8060. Build `web` first |
| `python prototypes/godot/check_browser.py` | Play the built browser version in Chrome, or in Edge with `--browser msedge`. Takes about 5 minutes. `--only <word>` picks some checks. Pictures go to `out/browser/` |
| `python prototypes/godot/measure.py` | Size, startup time and memory of the desktop packages. Opens their windows |

To run some of the tests, set `TESTS` to part of a file's name, such as `TESTS=continuing`, and run `"$GODOT" --headless --path prototypes/godot --script res://headless/run_tests.gd`.

### Packages

- The zips are in `out/packages/`. Each holds one program and its licences, and needs no installation. Windows may warn that the programs are not signed.
- The player takes the same options as `player.py` after `--`, such as `prometheus-player -- --seed=329`.
- `prometheus-player --headless -- --write-logs=<full path>` plays the shared scripts and writes their logs, to check a package with `tools/demo.py compare`.
- The browser version takes `seed` and `start` from the address: `http://localhost:8060/?start=A4_turn_limit&seed=329`. A start fills in its own seed, so put `seed` after it.
- To put the browser version online, copy `out/web/` to any static host. It needs HTTPS to be installable and to work offline. No special headers are needed.

### Controls

| | Choose | Back | End turn | Next unit | Menu |
| --- | --- | --- | --- | --- | --- |
| Mouse | Click | Right-click | Button | | Button |
| Touch | Tap | Buttons | Button | | Button |
| Controller | A | B | X | LB, RB | Start |
| Keyboard | Enter | Esc | E | Tab | M |

Choosing an enemy shows where it could strike. A press or tap hurries the enemy's phase along. The menu has the log, the skin, the speed and Restart. An unfinished battle is kept after every action, and the first screen offers to continue it.

## Find your way around

| Folder | Contents |
| --- | --- |
| `sim/` | The simulation. No scenes, files or interface. Start with [battle.gd](sim/battle.gd) |
| `pack/` | [The pack format as data](pack/format.gd), and the validator that reads it |
| `battle/` | [The battle screen](battle/battle_screen.gd), which the player app and the editor's preview share |
| `player/` | The player app's first screen, [the kept battle](player/suspended.gd), and the report that browser tests read |
| `editor/` | The editor window and its [working copy with undo and saving](editor/working_copy.gd) |
| `view/` | Skins, colours and sizes, and the map drawing that the editor and battle screens share |
| `io/` | JSON that keeps whole numbers whole, where the shared files are, and [what differs in a browser](io/browser.gd) |
| `web/` | The page around the browser version, what makes it installable, and the [service worker](web/service-worker.js) that keeps it for offline use |
| `headless/` | Entry points for the runner, the pack check, the tests and the packages' icons and licences |
| `tests/` | One `test_*.gd` per subject. Any `test_*` method runs by itself. `player_case.gd` and `hands.gd` play the real app with simulated devices |
| `out/` | Everything built or captured. Git ignores it |

### Where to change things

| To change | Start at |
| --- | --- |
| A combat number or rule | `sim/combat.gd`, then `tests/test_combat.gd` |
| How enemies choose | `sim/ai.gd` |
| What a legal action is | `problem_with` in `sim/battle.gd`. The menus follow by themselves |
| A field in the pack | `pack/format.gd`. Validation and the editor's forms follow. Only the rule that uses it needs code |
| What a pack problem is called or means | `pack/validator.gd` |
| What the player can press, and when | `_show_choices` in `battle/battle_screen.gd` |
| Keys and buttons | `battle/controls.gd` |
| How fast events are shown | `SECONDS` in `battle/playback.gd` |
| Colours and text size | `view/look.gd` |

### How the parts fit

- **The battle screen** creates a `Battle` inside a [`Recorder`](sim/recorder.gd), which keeps the shared log form, and changes it only through `Recorder.act`.
  - [`Choice`](battle/choice.gd) holds what the player has picked: a unit, a tile, a target. It offers only what the simulation allows. Moving and acting commit together, so cancelling a move only changes the choice.
  - [`Playback`](battle/playback.gd) shows the events one at a time. The simulation finishes an enemy phase at once, so the map shows the playback's positions and health, never the battle's.
- **Input** goes through Godot's actions, listed in `battle/controls.gd`. Keys and controllers act on whatever has the focus. `_place_focus` in the battle screen keeps it on the map or the first button.
- **The kept battle** is the pack, the start, the seed and the actions. Playing the actions again gives the same battle. One that no longer plays to the same point is not offered.
- **The working copy** always holds a pack that can be reopened. It refuses any edit or file that breaks this. Problems that only block play are allowed and listed.
- **The shared files** open as examples. The editor never writes into `milestone-0/`.
- **Building** copies the project and the shared files to `out/stage/` and exports from there, because Godot can only pack files inside a project. One project makes both programs: the `player` feature in `export_presets.cfg` selects the other main scene.

Scripts load each other with `preload`, not `class_name`, so a fresh checkout runs without opening Godot's own editor first.

## Dependencies

| What | Version | Licence | Used for |
| --- | --- | --- | --- |
| [Godot Engine](https://godotengine.org/license/) and its export templates | 4.6.3 | MIT. Its built-in parts and font have their own open licences, all listed in the `LICENCES.txt` of each package | Everything |
| [Python](https://docs.python.org/3/license.html) | 3.10 or newer, tested with 3.14 | PSF-2.0 | Commands. Only the standard library |
| [Playwright for Python](https://github.com/microsoft/playwright-python) | 1.66.0 | Apache-2.0 | `check_browser.py` only. Not in any package |
| [greenlet](https://github.com/python-greenlet/greenlet), needed by Playwright | 3.5.6 | MIT and PSF-2.0 | The same |
| Chrome or Edge | Tested with 158 and 159 | Proprietary, already installed | `check_browser.py` only |
| [MiniWorld Sprites](../../milestone-0/art/SOURCES.md) | As supplied | CC0 1.0 | Art. The icon is drawn from it when building |

There are no add-ons, no paid services, and nothing is sent over the network except to load the page.
