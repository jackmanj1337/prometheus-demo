# Session log

## Session 1: rules and headless runner

| | |
| --- | --- |
| Tool and model | Claude Code, claude-opus-5-5 |
| Started | 2026-12-12 22:16 (UTC-8) |
| Finished | 2026-12-12 22:24 (UTC-8) |
| Active time | About 9 minutes. No usage limit was reached, so there were no stops or restarts. |
| Human help | None |

**State:** complete. The next session can start on the editor, player app or pack validation.

**To resume:** read this log and `git status`, then run `npm ci` and `npm run check` in `prototypes/typescript`.

### Results

`python tools/demo.py compare` reports `18 of 18 logs match.` This was true on the first run, before any expected log had been opened. None was opened later either.

| Check | Windows 11 | Linux (Ubuntu under WSL, fresh clone) |
| --- | --- | --- |
| Node | 26.15.0 | 26.15.0 |
| `npm run check` | Passed | Passed |
| Tests | 44 of 44 | 44 of 44 |
| Expected logs | 18 of 18 | 18 of 18 |
| Two separate runs | Same bytes | Same bytes |

To test the tests, 20 rule bugs were planted one at a time, such as `<=` for `<` or the wrong unit's terrain. The tests, which do not use the expected logs, caught all 20. This was a one-off check and is not part of `npm run check`.

### Not tested

- Native Linux outside WSL, and macOS.
- The simulation in a browser or Electron. It uses no Node features, but it has not been run there.
- Broken packs. The runner checks only `format_version`. Any other pack fault may give an unclear error or a wrong result.

### Failed attempts and defects

- The first attempt to create the source files was refused because the command was too long for Windows. The files were sent again in parts. No work was lost.
- Two new tests failed because of mistakes in the tests, not the rules: one wrong hit chance, and one tile beyond the unit's movement.
- The planted bugs exposed two gaps. The test for enemies blocking a path used a tile that was out of reach anyway, and no test covered a bow preferring a tile it can attack from. Both are fixed.
- No defect was found in the rules code.

### Guesses

No expected log failed under these readings. Most cannot arise in the reference battle or the scripts, so a match does not confirm them.

| # | Unclear | Assumed | Could also mean |
| --- | --- | --- | --- |
| 1 | Whether a faction with no living units still has a phase | It does, with `phase_start` and `phase_end` logged. `A5_no_automatic_rout` covers this and matches. | Skip the phase |
| 2 | What an enemy does when no hostile is left | Waits on its own tile | Ends the phase with no action |
| 3 | Reason for an unknown or fallen unit | `not_your_unit` | A script error |
| 4 | Reason for an unknown, fallen, allied or missing target | `invalid_target` | A script error |
| 5 | What a malformed script does, such as an unknown `do`, an unknown field or a missing `to` | The whole file is refused and the runner exits with 1. A missing `target` on an attack is `invalid_target`. | Reject that action, or treat a missing `to` as staying put |
| 6 | What happens when `setup` names an unknown unit | That script fails, the others still run, and the runner exits with 1 | Ignore the name |
| 7 | Whether `setup` may start a unit at 0 health | No, health must be at least 1 | The unit starts fallen |
| 8 | When losing a protected unit that `setup` removed counts | At the next normal objective check, because nothing is checked at battle start | Defeat at once, or never |
| 9 | Starting beyond the turn limit | Play begins and is lost after the next phase ends | Defeat at battle start |
| 10 | Several seize rules | Each tile must be seized once, in any order and on any turn. A tile already seized gives `cannot_seize`. | All in one turn, or held at the same time |
| 11 | Two alliances meeting objectives at once | All defeats are checked before any victory. Within each, alliances go in faction order, then rules in list order. | Check one alliance completely before the next |
| 12 | Several matching entries in `interactions` | Their bonuses are added | Use the first or last |
| 13 | More than one faction in an alliance | Units pass through all allied factions' units, but a person controls only the faction whose phase it is | Passing through, or control, works differently |
| 14 | A pack where no faction has a person | Refused with a message, because it might never end | Play it without input |
| 15 | Who acts first if an AI faction is listed first | Its phase plays before the first script action | The person's faction always starts |
| 16 | A unit placed on a wall or off the map by `setup` | It can stay or step onto open ground, and gets that tile's bonuses, or none off the map | Refuse the script |
| 17 | Seeds too large for JavaScript to hold exactly (beyond 2^53 − 1) | Refused. Rounding one would silently change the dice. Other stacks may accept them. | Keep the seed as text |

## Session 2: editor, validation and saving

Started 2026-12-12 22:25 (UTC-8). In progress.

- **Works:** validation, the desktop editor, the battle preview, saving, and tests for each.
- **Next:** check screenshots and Linux, finish the README and this log, then open the pull request.
- **To resume:** read this log and `git status`, then run `npm ci`, `npm run check` and `npm run test:interface` in `prototypes/typescript`.
