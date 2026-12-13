# Godot prototype

Godot 4.6.3 with GDScript. Session 1 covers the battle rules without graphics. There is no editor, player app or pack validation yet.

## Commands

You need Python 3.10 or newer and [Godot 4.6.3](https://godotengine.org/download/archive/4.6.3-stable/) (standard build). Nothing else to install. On Windows use the `_console.exe` program.

Tell the commands where Godot is with the `GODOT` environment variable or `--godot <path>`. From the repository root (`python3` on Linux):

| Command | Purpose |
| --- | --- |
| `python prototypes/godot/check.py` | Everything: shared files, tests, two runs of the shared scripts, comparison with the expected logs |
| `python prototypes/godot/run.py <pack.json> <scripts.json> <output folder>` | The headless runner. Exits with 0 only when every script ran |

## Layout

| Folder | Contents |
| --- | --- |
| `sim/` | The simulation. No scenes, files or interface. Start with [battle.gd](sim/battle.gd) |
| `io/` | JSON that keeps whole numbers whole, which Godot's own reader does not |
| `headless/` | Entry points for the runner and the tests |
| `tests/` | One `test_*.gd` per subject. Any `test_*` method runs by itself |

The editor and player app should create a `Battle`, ask it `reachable`, `targets_from`, `can_seize_at` and `forecast`, and change it only through `act`. Moving and acting commit together, so cancelling a move is the app's business. To reset, create a new `Battle`.

Scripts load each other with `preload`, not `class_name`, so a fresh checkout runs without opening the editor first.

Progress, results and open questions are in [SESSION_LOG.md](SESSION_LOG.md).
