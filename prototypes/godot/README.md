# Godot prototype

Godot 4.6.3 with GDScript. It has the battle rules, pack validation, a desktop editor and a desktop player app. The browser build is still to come.

## Commands

You need Python 3.10 or newer and [Godot 4.6.3](https://godotengine.org/download/archive/4.6.3-stable/) (standard build). Nothing else to install. On Windows use the `_console.exe` program.

Tell the commands where Godot is with the `GODOT` environment variable or `--godot <path>`. From the repository root (`python3` on Linux):

| Command | Purpose |
| --- | --- |
| `python prototypes/godot/player.py [pack.json]` | The player app. `--seed`, `--skin`, `--logs` and `--size 844x390` are optional |
| `python prototypes/godot/editor.py [pack.json]` | The editor. Without a pack it opens the reference battle |
| `python prototypes/godot/check_pack.py <pack.json>` | One pack's problems as JSON, in the form of `broken-packs/expected.json`. Exits with 0 for a playable pack, 1 for problems, 2 if the check could not run |
| `python prototypes/godot/check.py` | Everything: shared files, tests, broken packs, two runs of the shared scripts, comparison with the expected logs |
| `python prototypes/godot/run.py <pack.json> <scripts.json> <output folder>` | The headless runner. Exits with 0 only when every script ran |

### Controls

| | Choose | Back | End turn | Next unit | Menu |
| --- | --- | --- | --- | --- | --- |
| Mouse | Click | Right-click | Button | | Button |
| Touch | Tap | Buttons | Button | | Button |
| Controller | A | B | X | LB, RB | Start |
| Keyboard | Enter | Esc | E | Tab | M |

Choosing an enemy shows where it could strike. A press or tap hurries the enemy's phase along. The menu has the log, the skin, the speed and Restart.

## Layout

| Folder | Contents |
| --- | --- |
| `sim/` | The simulation. No scenes, files or interface. Start with [battle.gd](sim/battle.gd) |
| `pack/` | [The pack format as data](pack/format.gd), and the validator that reads it |
| `battle/` | [The battle screen](battle/battle_screen.gd), which the player app and the editor's preview share |
| `player/` | The player app's first screen: pack, seed, skin and starting state |
| `editor/` | The editor window and its [working copy with undo and saving](editor/working_copy.gd) |
| `view/` | Skins, colours and sizes, and the map drawing that the editor and battle screens share |
| `io/` | JSON that keeps whole numbers whole, which Godot's own reader does not |
| `headless/` | Entry points for the runner, the pack check and the tests |
| `tests/` | One `test_*.gd` per subject. Any `test_*` method runs by itself. Set `TESTS=player` to run only files with that word in their name |

## How the parts fit

- **The battle screen** creates a `Battle` inside a [`Recorder`](sim/recorder.gd), which keeps the shared log form, and changes it only through `Recorder.act`.
  - [`Choice`](battle/choice.gd) holds what the player has picked: a unit, a tile, a target. It offers only what the simulation allows. Moving and acting commit together, so cancelling a move only changes the choice.
  - [`Playback`](battle/playback.gd) shows the events one at a time. The simulation finishes an enemy phase at once, so the map shows the playback's positions and health, never the battle's.
- **Input** goes through Godot's actions, listed in [controls.gd](battle/controls.gd). Keys and controllers act on whatever has the focus. `_place_focus` in the battle screen keeps it on the map or the first button.
- **A new pack field** goes into `pack/format.gd`. Validation and the editor's forms follow from it. Only the rule that uses it needs code.
- **The working copy** always holds a pack that can be reopened. It refuses any edit or file that breaks this. Problems that only block play are allowed and listed.
- **The shared files** open as examples. The editor never writes into `milestone-0/`.

Scripts load each other with `preload`, not `class_name`, so a fresh checkout runs without opening Godot's own editor first.

Progress, results and open questions are in [SESSION_LOG.md](SESSION_LOG.md).
