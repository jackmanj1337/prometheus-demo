# Session log: C#/.NET and Avalonia

## Session 1: battle rules without graphics

| | |
| --- | --- |
| Started | 2026-12-12 22:17 (UTC-8) |
| Finished | 2026-12-12 22:27 (UTC-8) |
| Active time | About 10 minutes. No limits reached, so no stops or restarts. |
| Human help | None after the brief |

**State:** finished. The next session can start on pack validation or the interface.

**Resume:** read this file and `git status`, then run `python prototypes/avalonia/check.py` from the repository folder.

### Results

| Check | Result |
| --- | --- |
| `tools/demo.py setup` | Every frozen file matches |
| Rule tests, Windows 11 | 49 of 49 pass |
| `tools/demo.py compare`, Windows 11 | `18 of 18 logs match.` No failures, including on the first run |
| Repeated runs | Two separate runs wrote identical bytes for all 18 files |
| Linux runner | Built on Windows, run in Ubuntu 26.04 under WSL 2: 18 of 18 match, bytes identical to Windows |
| Deliberate faults | Ten rules were broken one at a time. The rule tests caught nine, and a new test now catches the tenth |

### Not tested

- `check.py` and the rule tests on Linux. That Ubuntu has no .NET SDK, so only the runner was tried there.
- Linux outside WSL, macOS, and any browser build.
- Broken packs. Loading already refuses unknown, missing, repeated and wrongly typed fields, but not with the specified codes and locations. Validation also needs to reject `"STR"` for `"str"`, which the loader accepts.
- Acceptance items that need an app: the menu part of A2, the preview and play parts of A7, and A8, E1 to E4, U1 to U5 and L1.

### Failed attempts

- The first attempt to create every source file in one shell command was too long for Windows. The files were written separately.
- The first test build failed because a test property shared its name with the `Pack` type. It was renamed.

### Defects found

- In the product: none by the tests or comparison.
- In the tests: nothing but the `R1` log comparison would have noticed a critical roll equal to the chance counting as a critical. Test added.

### Guesses

No expected log settles these, unless stated. "Could also mean" is the other reading.

| Unclear | Assumed | Could also mean |
| --- | --- | --- |
| A protected unit taken out by `setup`, or set to 0 health | Removed counts as fallen, so the battle is lost at the next objective check. Set to 0 health, it still stands until the first strike at it, even a miss. | Only a defeat during play counts, or 0 health removes a unit at the start |
| Whether objectives are checked at the start, or after Wait | No. The specification lists only exchanges, Seize and phase ends. | A state that is already lost ends at once |
| Several victory tiles | Each Seize is remembered for the whole battle and belongs to the alliance. | All must be held at once |
| An alliance with an empty victory list | It can never win. | "All rules met" is true of an empty list |
| Two objectives decided by the same check | All alliances' defeats come before any victory. Alliances go in faction order, then rules in listed order. | Check each alliance fully in turn, or use the order in `objectives` |
| An AI unit with no hostiles left | It waits where it is. `A5` has no living enemy, so it does not show this. | No action at all |
| A phase for a faction with no living units | It still starts and ends. `A5` agrees. | Skip it |
| More than two factions | Hostility and passing through depend on alliance. `not_your_unit` depends on the faction whose phase it is. | Allied factions act together |
| A pack with no `person` faction | Refused, since AI phases might never end. | Play until the turn limit |
| An AI faction listed first | It plays before the first scripted action. | The person always starts |
| Several relationships for one weapon pair | They add up. | The first or last one applies |
| Two units on one tile through `setup` | Both may stay. Others cannot stop there, and an enemy there blocks passing. | Refuse the setup |
| A unit placed off the map or on a wall by `setup` | It can stay or walk onto the map. Off the map there is no terrain bonus. | Refuse the setup |
| An unknown or fallen unit in an action | `not_your_unit` | An error in the script |
| A `target` given with Wait or Seize | Ignored. The log has `null` and the dice record has `-`. | Reject it, or include it in the record |
| An action with no `unit` or no `to`, or an unknown `do` | A mistake in the file: exit code 1, not a rejection. A bad `do` stops the whole file. | Reject that action and continue |
| `setup` naming an unknown unit | That script fails, the others still run, and the exit code is 1. | Ignore it |
| Script IDs as file names | Only letters, digits, `_` and `-`, and no repeats. | Accept any ID |
| The size of a seed | Any whole number that fits in 64 bits, including negatives. | 32 bits, or no limit |
| Negative values in a pack | Allowed where the arithmetic works. Half of a negative skill rounds down. | Refuse them |
| Playing a pack that has play-blocking problems | The runner does not check yet, because validation is a later session. | The runner must refuse such a pack when there is no `setup` |
