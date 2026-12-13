# Godot prototype

Godot 4.6.3 with GDScript. It has the battle rules, pack validation and a desktop editor that can play the battle as a preview. The player app and the browser build are still to come.

## Commands

You need Python 3.10 or newer and [Godot 4.6.3](https://godotengine.org/download/archive/4.6.3-stable/) (standard build). Nothing else to install. On Windows use the `_console.exe` program.

Tell the commands where Godot is with the `GODOT` environment variable or `--godot <path>`. From the repository root (`python3` on Linux):

| Command | Purpose |
| --- | --- |
| `python prototypes/godot/editor.py [pack.json]` | The editor. Without a pack it opens the reference battle |
| `python prototypes/godot/check_pack.py <pack.json>` | One pack's problems as JSON, in the form of `broken-packs/expected.json`. Exits with 0 for a playable pack, 1 for problems, 2 if the check could not run |
| `python prototypes/godot/check.py` | Everything: shared files, tests, broken packs, two runs of the shared scripts, comparison with the expected logs |
| `python prototypes/godot/run.py <pack.json> <scripts.json> <output folder>` | The headless runner. Exits with 0 only when every script ran |

## Layout

| Folder | Contents |
| --- | --- |
| `sim/` | The simulation. No scenes, files or interface. Start with [battle.gd](sim/battle.gd) |
| `pack/` | [The pack format as data](pack/format.gd), and the validator that reads it |
| `editor/` | The editor window, its [working copy with undo and saving](editor/working_copy.gd), and the battle preview |
| `view/` | Skins and the map drawing that the editor and battle screens share |
| `io/` | JSON that keeps whole numbers whole, which Godot's own reader does not |
| `headless/` | Entry points for the runner, the pack check and the tests |
| `tests/` | One `test_*.gd` per subject. Any `test_*` method runs by itself |

## How the parts fit

- **Battle screens** create a `Battle` inside a [`Recorder`](sim/recorder.gd), which keeps the shared log form. They ask the battle `reachable`, `targets_from`, `can_seize_at` and `forecast`, and change it only through `Recorder.act`. Moving and acting commit together, so cancelling a move is the screen's business. To reset, create a new `Battle`.
- **A new pack field** goes into `pack/format.gd`. Validation and the editor's forms follow from it. Only the rule that uses it needs code.
- **The working copy** always holds a pack that can be reopened. It refuses any edit or file that breaks this. Problems that only block play are allowed and listed.
- **The shared files** open as examples. The editor never writes into `milestone-0/`.

Scripts load each other with `preload`, not `class_name`, so a fresh checkout runs without opening Godot's own editor first.

Progress, results and open questions are in [SESSION_LOG.md](SESSION_LOG.md).
