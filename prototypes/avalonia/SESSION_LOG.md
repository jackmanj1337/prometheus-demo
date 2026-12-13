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

## Session 2: validation and editor

| | |
| --- | --- |
| Started | 2026-12-12 22:25 (UTC-8) |
| Finished | 2026-12-12 22:49 (UTC-8) |
| Active time | About 24 minutes. No limits reached, so no stops or restarts. |
| Human help | None after the brief |

**State:** finished. Session 3 can build the player app on `Prometheus.Presentation`, which already has the board, skins and battle session.

**Resume:** read this file and `git status`, then run `python prototypes/avalonia/check.py` from the repository folder.

### Results

| Check | Result |
| --- | --- |
| `check.py`, Windows 11 | Passes in about 22 seconds. This is over the ten-second target for routine checks. |
| Rule, validation and runner tests | 116 of 116 pass |
| Editor tests, Windows 11 | 51 of 51 pass. They use the window through simulated pointer and keyboard input. |
| Broken packs, through the real command | 14 of 14 give the expected code and location |
| Shared logs | 18 of 18 match, and repeated runs are identical |
| E1 to E4 | Pass in the editor tests |
| Preview part of A7, and L1 for the preview | `FULL_win_from_start`, played by pointer and saved through the interface, equals the runner's log. It still does when the skin changes before every action. |
| Desktop app, Windows 11 at 125% scaling | Opened a broken pack, looked right in a screenshot, closed normally |
| Linux, Ubuntu under WSL 2 | Built on Windows. All 51 editor tests pass, and the app opens its window. Nobody looked at that window. |

Screenshots of the start, edits, each problem shown, the preview and all three skins were looked at.

### Not tested

- The real Open and Save dialogs. The tests replace them with fixed answers.
- A person using a real mouse, touch, a gamepad or a screen reader.
- The .NET SDK and `check.py` on Linux, Linux outside WSL, and macOS.
- Maps of other sizes by eye, and windows smaller than 1280 by 800.
- Everything that needs the player app or a browser: A8, the menu part of A2, U1 to U5.

### Not built

- A unit's ID cannot be changed in the editor. Factions, weapons, terrain types, map size and the pack's name cannot either.
- Defeat rules can be changed but not added or removed. Only a missing Seize rule can be added.

### Failed attempts

- One shell command to create every editor file was too long for Windows, as in session 1. The files were written separately.
- The first build of the editor tests failed on a missing `using` and an outdated way of saving images.

### Defects found

All are fixed.

- By a test: clicking a unit in the list stopped the editor with an error, because the list was rebuilt while it was reporting the click.
- By a test: after a skin was refused, the list still showed it as selected.
- By looking at screenshots: health bars covered the team rings. Health is now in the tile's top corner, and a test checks the ring's colour. The objective's border also covered most of a ring, so it is now drawn under the unit.
- In session 1's runner: it played packs with play-blocking problems. It now refuses them for a script without a `setup`, which settles the last guess in session 1's table.

### Guesses

No shared file settles these. "Could also mean" is the other reading.

| Unclear | Assumed | Could also mean |
| --- | --- | --- |
| Which problem is "first" when a pack has several | The order of the specification's table: version, then format everywhere, then grid, then references, then duplicates. Within one object: unknown, missing, then wrongly typed fields. | The first in the file |
| A missing `format_version` | `missing_field` | `unknown_version`, as it is not 1 |
| `format_version` of `"1"` or `1.0` | `unknown_version` | `wrong_type` |
| Which row is uneven | The first one that differs from row 0, or that is empty. A grid with no rows points to `/grid`. | The row that differs from most others |
| An unknown symbol in the grid | Points to the row, such as `/grid/2` | Also give the column |
| A wrong choice, such as `"STR"` or an unknown rule type | `unknown_reference` at that field. A wrong kind of value, such as a number, is `wrong_type`. The other fields of a rule with an unknown type are not checked. | `wrong_type` for both |
| An objective for an alliance that no faction has | `unknown_reference` at `/objectives/<name>` | Ignore it |
| `range` without exactly two numbers | `wrong_type` at `range` | Accept one number |
| A number too large for 32 bits | `wrong_type` | Accept any size |
| The same field twice in one object | Not valid JSON, so refused | The last one wins |
| The code for a file that is not JSON | `invalid_json` with an empty location | Any message, with no code |
| `status` values | Any text. The glossary lists four, but the specification does not. | Only those four |
| The person's alliance has no entry in `objectives` at all | `missing_objective` at `/objectives/<alliance>/victory`, where the list would be | Another code or location |
| No faction controlled by a person | Opens, with `missing_objective` at `/factions`. The editor cannot fix it yet. | Refuse to open |
| Which alliances need somebody who can seize | Only the person's, once for each seize rule | Any alliance with a seize rule |
| Seize tiles and protected units of other alliances | Checked as well | Only the person's |
| Two units on the same tile off the map | Both are `unit_outside_map`, and the later one is also `overlapping_units` | Report only the first kind |
| Exit code of the check command | 1 when there is any problem, even if the pack opens | 0 whenever the pack opens |
| "Place units" in E1 | Add a new unit as a copy of the selected one, with a new ID | Only put existing units on the map |
| Whether the editor may create problems | Yes. A unit can be dropped on a wall or another unit, and the problem is shown. | Prevent it |
| What one undo step is | One brush stroke, one move, or one visit to a field | Every tile and keystroke |
| Numbers the editor accepts | 0 to 999, and at least 1 for HP and turns. Values outside this in a file are kept until edited. | No limits |
| Which seed the preview starts with | 1, then the last one used until the editor closes | A random one |
| Whether the preview ends the turn when all units have acted | No, a person always does | End it automatically |
| Opening the supplied battle | It opens as an unsaved copy, so Save asks where to put it | Save over the supplied file |

## Session 3: player app

| | |
| --- | --- |
| Started | 2026-12-12 23:02 (UTC-8) |
| Stopped by a usage limit | About 23:08, with the turn steps and replay written but not yet built or committed |
| Restarted | 2026-12-13 01:30, from `git status` and the files in the folder |
| Finished | 2026-12-13 01:54 |
| Active time | About 30 minutes, without the limit |
| Human help | None after the brief, apart from being told to continue after the limit |

**State:** finished. Session 4 can add a browser host beside `Prometheus.Player.Desktop` that fills in `Platform`. The supplied battle, skins and test starts are already embedded, and files are read as streams.

**Resume:** read this file and `git status`, then run `python prototypes/avalonia/check.py` from the repository folder.

### Results

| Check | Result |
| --- | --- |
| `check.py`, Windows 11 | Passes in about 60 seconds, up from 22. Nearly all of it is the window tests. This is well over the ten-second target. |
| Rule, validation and runner tests | 116 of 116 pass |
| Editor tests | 51 of 51 pass, now with the player's battle screen as the preview |
| Player tests, Windows 11 | 74 of 74 pass |
| Player tests, Ubuntu under WSL 2 | Built on Windows. 74 of 74 pass. |
| Shared logs and broken packs, headless | 18 of 18 and 14 of 14 |
| A1 to A6 | Pass through the player app's window |
| A7, player app | 16 of 18 scripts played by simulated touch at 844 by 390. The logs saved by the app match `expected/`. The other two, `A2_ineligible_rejected` and `R8_rejections`, need an illegal action, which the menus never offer. The headless runner covers those. |
| A8 | `FULL_win_from_start` played with a forecast opened and the move cancelled before every attack. The saved log matches. |
| U1 | At 1280 by 800 and 844 by 390, tests walk through each kind of screen and check that no word, button or tile is cut off. Screenshots at both sizes were also looked at. Buttons and tiles are at least 44 units, also at 125, 150, 200 and 300% scaling. |
| U2, simulated only | The full battle was finished by mouse alone, touch alone, gamepad alone and keyboard alone, and again changing device at every action |
| L1 | The full battle gives the same log when the skin changes before every action. The missing image is announced and shows a placeholder. |
| Menus | From every reachable tile at the start of all 18 scripts, the menu offers every legal action and no other |
| Real player window | On Windows 11 at 125% scaling it opened at 844 by 390, and its start screen looked right. On Ubuntu under WSL 2 it opened and kept running, but nobody looked at it. |

### Not tested

- **A real touch screen, a real gamepad and a person with a mouse.** All input above was simulated inside the program.
- Gamepads were tested in two halves: the app with made-up button states, and SDL's own virtual gamepad through the code that reads SDL. No physical gamepad has been connected, and the whole chain has not been run together.
- The real Open dialog in the player app. Tests replace it with fixed answers. The folder that saved logs go to by default has not been used either. Tests save to a temporary folder.
- Battles in the real window. Only its start screen was seen. The battle screenshots come from the same window drawn without a screen.
- Maps of other sizes by eye. A much larger map would shrink, because the board does not scroll.
- Linux outside WSL, the SDK on Linux, macOS, and any browser.
- Screen readers in the player app.

### Failed attempts

- Twice, a shell command that created many files was too long for Windows, as in both earlier sessions. The files were then written one at a time.
- The first gamepad tests stalled, because timers do not run while a test only empties the job queue. The tests now run a real message loop for a moment.

### Defects found

All are fixed, and the first two now have tests.

- By looking at screenshots: with a gamepad, the Stay here button looked chosen while A was acting on the map.
- By looking at screenshots: the log did not always scroll to the latest event.
- By looking at screenshots: the damage number covered the health it had just changed.
- By looking at screenshots: blue tiles looked green on grass. The blue is now stronger.
- By looking at the real window: at 125% scaling, tiles at 844 by 390 would have been only 38 units wide. The board now allows half steps in scale when tiles would be too small for a finger.

### Suggested CI changes

Not made, as the brief asks. Add a job on Windows and Ubuntu that installs the .NET 10 SDK and runs `python prototypes/avalonia/check.py`. If a minute is too long for every commit, run only `dotnet test tests/Prometheus.Simulation.Tests -c Release` on pushes and the whole check on pull requests.

### Guesses

No shared file settles these. "Could also mean" is the other reading.

| Unclear | Assumed | Could also mean |
| --- | --- | --- |
| "By hand" in A8, with nobody present | Simulated input through the real window. A person should still do it once. | Only a person counts |
| What "undo a move" goes back to | The unit returns to its tile and stays selected. A second step back clears the selection. The button says Cancel move, the glossary's term. | Clear the selection at once |
| How a tester reaches the starting states of A1 to A5 | The start screen lists the prepared states in the shared scripts | Only play up to them, or only through tests |
| The two scripts with illegal actions, in the app | Cannot be played there, since only legal actions may be offered | The app needs a script mode |
| Whether ending a turn early should ask first | Yes, when a unit can still act. When none can, it ends at once. | Never ask |
| Whether the turn ends by itself after the last unit | No. The app says that every unit has acted. | End it automatically |
| Attackable targets before a move is chosen | Enemies attackable from any reachable tile are red. After the move, only those in range from there. | Only show targets after the move |
| How long to show enemy actions | About a second for each event, slower for long moves, with Next, Skip to end and a fast setting | Wait for a press after every event |
| Where logs are saved | Straight to a folder, without a dialog, because a gamepad cannot use one. The app shows the path. | Ask each time |
| Whether everything must work by gamepad | The battle, seed, skin, prepared starts and saving do. Opening another pack uses the system's dialog. | Every step, including choosing a file |
| "Read without zooming" | No word smaller than 12 units, except that map health is about 12 high at 844 by 390. Pressable things are at least 44. | A stated text size |
| Which skins the player app offers | The three supplied ones. The editor can load others. | Load any skin file |
| What the editor preview should reuse | All of the battle screen. The editor adds the seed box and its own skin list. | Only the board or forecast |

## Session 4: browser version and acceptance

| | |
| --- | --- |
| Started | 2026-12-13 09:49 (UTC-8) |
| Finished | Not yet |

**State:** the browser player builds with `build.py web` and opens in Edge. Next: browser tests, offline play, desktop packages, ACCEPTANCE.md, README.

**Resume:** read this file and `git status`, then run `python prototypes/avalonia/build.py web`.
