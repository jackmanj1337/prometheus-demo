# Session log: Godot prototype

## To resume

1. Read this file and `git status`. Session 2 is on branch `agent/godot-session-2`.
2. Set `GODOT` to the Godot 4.6.3 console program.
3. Run `python prototypes/godot/check.py` from the repository root. It should end with `All checks passed.`
4. Run `python prototypes/godot/editor.py` to use the editor.

**Works:** the battle rules, the headless runner, pack validation, the editor, the battle preview, skins, the tests and the check command.
**Next:** review of the session 2 pull request. Then the player app (session 3) and the browser build (session 4).

## Session 3 (2026-12-12 to 13, US Pacific time)

| Time | Event |
| --- | --- |
| 23:00 | Started. The session 2 check passed |
| 23:08 | Stopped by a usage limit, with the shared pieces of the battle screen written |
| 01:30 | Restarted |

In progress: `battle/` (battle screen), then `player/` (player app), `player.py` and tests.

## Session 2 (2026-12-12, US Pacific time)

| Time | Event |
| --- | --- |
| 22:17 | Started. The session 1 check passed |
| 22:20 | Validation and its command written. A stray shell command then hung for two minutes |
| 22:30 | Editor and preview running. First screenshots |
| 22:34 | Interface tests written. 78 of 79 tests passed, then 79 of 79 |
| 22:37 | Planted-bug check, then two more tests |
| 22:41 | Finished: pull request opened |

Times between start and finish are close estimates. Active time: about 22 minutes, excluding the two-minute hang. Stops for usage limits: none. Model: claude-opus-5-5 in Claude Code.
Human help: the starting brief, and two requests for a progress note. No corrections or decisions.

### Results

Windows 11, Godot 4.6.3:

| Check | Result |
| --- | --- |
| `check.py` | Pass, in about 9 s, here and in a fresh clone |
| Tests | 81 of 81 |
| Broken packs, through `check_pack.py` | 14 of 14 |
| `tools/demo.py compare` | `18 of 18 logs match.` |

| ID | Result | Evidence |
| --- | --- | --- |
| E1 | Pass | Tests paint, place, move, edit text, a number and a tick box, and move the objective. They use mouse and keyboard events, then undo and redo each |
| E2 | Pass | A test edits, saves, fights, resets, returns and saves again. The two files are identical |
| E3 | Pass | A test saves, closes the editor, opens a new one and reopens the file |
| E4 | Pass | All 14 samples in the editor. The seven that open show the problem beside its field, save, and block play |
| A7, preview only | Pass | `FULL_win_from_start`, played by clicking, gives the expected log |
| L1, preview only | Pass | The same battle gives the same log in all three skins |

- The interface tests run without a visible window. Separately, about ten screenshots were taken of the real window at 1280 by 800 and looked at: the editor, problems, objectives, rules, a refused file, and the battle in all three skins.
- 14 bugs were planted one at a time in a clone. The tests caught 11. Two new tests cover two of the others: problems after Undo, and an enemy who can seize. Both bugs were planted again and caught. The third, a lost rejection list, is covered by script `R8` rather than by the tests.

### Failed attempts and defects

- A stray `cat` in a shell command waited for input until it was stopped. Nothing was wrong with Godot.
- A download and test run in Linux was refused by the tool's permission check, so it was not done.
- `Skin` clashes with a Godot class, so the editor did not load at first.
- Screenshots showed team rings hidden behind the sprites, a map that changed size when a problem appeared, and a tick box that was almost invisible. All three were fixed.
- Godot writes some control characters as invalid JSON. `io/json_text.gd` now corrects them.
- The session 1 movement search would have frozen on a very large terrain cost. It now skips unused costs.
- A JSON object with the same field twice silently lost one. Such a file is now refused as invalid.
- Commit `5dd490d` has the same title as the one before it, but holds the first version of the editor.

### Guesses

Nobody could be asked, so each of these is a reading the owner may want to confirm. Only the sample packs are certain.

| Unclear | Assumed | Could also mean |
| --- | --- | --- |
| A pack without `format_version` | `unknown_version`, because it is not 1 | `missing_field` |
| `format_version` written `1.0` or `"1"` | `unknown_version` | `wrong_type` |
| Which problem is "first" when several stop a pack opening | Version, then fields, grid, names and duplicate IDs | File order |
| The location of an undefined grid symbol | The row, such as `/grid/2` | The row and column |
| Which row is uneven | The first that differs from row 0 | The odd one out |
| An unknown `type` in a rule, or a defeat rule among victory rules | `unknown_reference` at the `type` | `wrong_type` or `unknown_field` |
| An objectives entry for an alliance no faction has | `unknown_reference` at that entry | Allowed and ignored |
| A tile or range with the wrong number of values | `wrong_type` at the whole tile or range | A location inside it |
| The person's alliance has no entry in `objectives` at all | Opens, with `missing_objective` at the `victory` list it should have | `missing_field`, and does not open |
| `no_eligible_unit` for alliances without a person | Not checked | Checked for every alliance with a seize rule |
| Two units on one tile outside the map | Both `unit_outside_map` and `overlapping_units` | Only `unit_outside_map` |
| Limits on numbers, such as 0 HP or a negative cost | Any whole number opens. The editor only offers sensible ones. A negative cost counts as 0 in movement | Refused as `wrong_type` |
| No faction is controlled by a person | Opens with no code, but the editor blocks play and says why | A code the specification lacks |
| A script without a `setup`, run on a pack that blocks play | Refused. With a `setup`, it runs | Every script runs, or none |
| "Place units" | Add a new unit that copies an existing one | Only position the units already there |
| Renaming a protected unit's ID | The rule follows the new ID | The rule breaks, as `missing_protected_unit` |
| An edit that would make the pack impossible to open, such as a duplicate ID | Refused with a message | Allowed, and shown as a problem |
| Saving over the shared files | Refused, because they are frozen | Allowed |

### Not tested

- Linux. The session 1 code was tested there, but nothing from this session was.
- The native file windows for Open, Save, Skin and Save log. Tests give the editor a file name directly.
- A person using a real mouse and keyboard. Events were simulated.
- Window sizes other than 1280 by 800, high-resolution scaling, touch and controllers.
- An exported program. The editor runs through Godot and finds the art in `milestone-0/art`.

### Left out

- Changing the map's size, and adding weapons, terrain types, factions or interactions. Weapon and terrain values can be edited, but interactions cannot.
- Changing skin during a preview. Return to the editor to change it.

## Session 1 (2026-12-12, US Pacific time)

| Time | Event |
| --- | --- |
| 21:00 | Started |
| 21:02 | Simulation and runner written. First comparison: 18 of 18 |
| 21:05 | Tests and check command written. 38 of 41 tests passed, then 41 of 41 |
| 21:07 | Linux run and planted-bug check done |
| 21:09 | Finished: pull request opened |

Active time: about 9 minutes. Stops for usage limits: none. Model: claude-opus-5-5 in Claude Code.
Human help: the starting brief only. No corrections or decisions during the session.

### Results

| Check | Windows 11 | Ubuntu 26.04 in WSL 2, x86-64 |
| --- | --- | --- |
| `tools/demo.py setup` | Pass | Pass |
| Tests | 41 of 41 | 41 of 41 |
| `tools/demo.py compare` | `18 of 18 logs match.` | `18 of 18 logs match.` |
| Two runs, byte for byte | Same | Same |
| Time for `check.py` | 1.5 s | 1.2 s |

- The Windows and Linux logs are also byte-for-byte the same as each other.
- The Linux run used a clean clone holding the final code and tests.
- One test plays 40 seeds to the end twice, checking that the logs repeat, every choice is legal, no units overlap and the pack is unchanged.
- 17 bugs were planted one at a time and removed. The expected logs caught 10 and the tests 16. Together they caught all 17. The one the tests miss is a critical roll equal to its chance, which script `R1` catches.

### Failed attempts and defects

- Three new tests failed because their expected values were wrong. Each was worked out again from the specification. The simulation was not changed.
- The planted-bug check showed that no test covered a slowed unit's dodge, and that a missing turn limit made a test loop for ever. Both tests were fixed.
- No defect was found in the simulation after its first run.
- Godot 4.6.3 surprises, all handled:
  - Its JSON reader turns `6` into `6.0` and rounds large seeds. `io/json_text.gd` replaces it.
  - After a script error it carries on and still exits with 0. The entry points count errors and exit with 1.
  - `--path` changes the working folder, which breaks relative paths. `run.py` makes them absolute.

### Guesses

The specification does not settle these. None affects the reference battle or the 18 scripts. The owner may want to confirm them.

1. A protected unit that a `setup` removes has not fallen, so the battle is not lost.
2. A unit that is unknown, removed or fallen is refused with `not_your_unit`.
3. A computer unit with no living hostile waits where it is.
4. With several seize rules, each tile must be seized once, in any order and by any eligible unit of the alliance.
5. When several alliances have objectives, all defeats are checked before any victory, in faction order. An alliance with no victory rule cannot win.
6. Every matching weapon relationship is added together.
7. A pack with no faction controlled by a person is refused, because the battle could run for ever.
8. A script that is malformed, or a setup that names an unknown unit or field or a tile off the map, does not run. The others still do, and the runner exits with 1.

### Seen before or during the build

Two expected logs (`C2_critical` and `R8_rejections`) were read for their format before the rules were written. No code reads `expected/`. Only `tools/demo.py compare` does.

### Not tested

- Linux outside WSL, and any other processor or Godot version.
- Broken packs. Only the format version is checked so far. Other faults stop the run with script errors, not a code and location.
- Anything visual, the editor, the player app, input devices, and browser or mobile builds. None exists yet.
