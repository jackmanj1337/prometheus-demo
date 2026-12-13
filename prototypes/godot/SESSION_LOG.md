# Session log: Godot prototype

## To resume

1. Read this file and `git status`. Session 1 is on branch `agent/godot-session-1`.
2. Set `GODOT` to the Godot 4.6.3 console program.
3. Run `python prototypes/godot/check.py` from the repository root. It should end with `All checks passed.`

**Works:** the battle rules, the headless runner, the tests and the check command.
**Next:** review of the session 1 pull request. Then pack validation, the player app and the editor, in the order the owner sets.

## Session 1 (2026-12-12, US Pacific time)

| Time | Event |
| --- | --- |
| 21:00 | Started |
| 21:02 | Simulation and runner written. First comparison: 18 of 18 |
| 21:05 | Tests and check command written. 38 of 41 tests passed, then 41 of 41 |
| 21:07 | Linux run and planted-bug check done |
| 21:10 | Finished (approximate) |

Active time: about 10 minutes. Stops for usage limits: none. Model: claude-opus-5-5 in Claude Code.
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
- The Linux run used a clean clone of the second commit. Two tests were strengthened after it, and those changes ran on Windows only.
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
