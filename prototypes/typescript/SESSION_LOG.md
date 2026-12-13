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

| | |
| --- | --- |
| Tool and model | Claude Code, claude-opus-5-5 |
| Started | 2026-12-12 22:25 (UTC-8) |
| Finished | 2026-12-12 22:47 (UTC-8) |
| Active time | About 22 minutes. No usage limit was reached, so there were no stops or restarts. |
| Human help | None |

**State:** complete. The next session is the player app. `src/play/options.ts`, `BoardView.tsx` and `board.ts` are ready to share with it.

**To resume:** read this log and `git status`, then run `npm ci`, `npm run check` and `npm run test:interface` in `prototypes/typescript`.

### Results

| Check | Windows 11 | Linux (Ubuntu under WSL, fresh clone) |
| --- | --- | --- |
| `npm run check` | Passed in about 2 seconds | Passed |
| Rule, pack and editing tests | 69 of 69 | 68 of 68, before the last test was added |
| Expected logs | 18 of 18 | 18 of 18 |
| Interface tests | 9 of 9 | 9 of 9 |

The interface tests use real clicks and typing in the built editor.

| Acceptance | Result |
| --- | --- |
| E1 | Passed. Each edit was undone and redone with buttons, and all of them again with the keyboard, checking the saved file each time. |
| E2 | Passed. The files saved before launch and after return are identical. |
| E3 | Passed, including closing the program and starting it again. |
| E4 | Passed for all 14 files. The 7 that open were saved unchanged, then fixed in the editor, which allowed play again. |
| A7, preview | `FULL_win_from_start` was played by clicking. Its saved log matches the headless runner's, which matches the expected one. The other 17 scripts were not clicked through, because most need a `setup` the preview does not offer. They passed in the headless runner, which uses the same simulation. |
| L1, preview | The same battle gave the same log in all three skins. The missing image showed a placeholder and a message. |

Screenshots of each state were inspected, at 1280 by 800 and, for one large map, at 1000 by 640.

To test the tests, 25 bugs were planted in validation, editing and menus. The tests caught 21. One of the rest changes nothing in practice, and tests were added for the other three.

### Not tested

- The operating system's own file and question dialogs. The tests replace them with fixed answers.
- Native Linux outside WSL, and macOS.
- Touch, a gamepad and screen readers.
- An installed or packaged copy. The editor runs from this folder only.
- Files changed by another program while open in the editor. Saving writes over them without a warning.

### Failed attempts and defects

- One command that created most of the interface files was too long for Windows and did nothing. The files were written again separately.
- Three interface tests failed at first because of mistakes in the tests.
- Defects found in screenshots or while testing, all fixed:
  - Messages pushed the map down, so a click could land on the wrong tile. They now float.
  - Clear pixels in the wall and fort images showed the dark window behind. They now show white, as in the supplied preview image.
  - Team rings were too small, and the health bar covered them.
  - Units that had acted were see-through, and the objective border hid the health bar.
- The runner now refuses any pack that cannot open. In session 1 it checked only the version.

### Guesses

None of these is settled by the supplied broken packs or the specification.

| # | Unclear | Assumed | Could also mean |
| --- | --- | --- | --- |
| 1 | `format_version` missing, or the text `"1"` | `unknown_version`, since it is not 1 | `missing_field` or `wrong_type` |
| 2 | Which problem is first when a file has several | The order of the table: version, fields, grid, names, then duplicate IDs. Within an object, unknown fields, then missing or wrong ones in the reference battle's order. | Order of appearance in the file |
| 3 | Location of an undefined grid symbol | Its row, such as `/grid/4` | Row and column, such as `/grid/4/3` |
| 4 | Location when every row is empty, or there are no rows | `/grid/0`, and `/grid` | `/grid` for both |
| 5 | Which row is at fault when lengths differ | The first that differs from row 0 | The first that differs from the most common length |
| 6 | A tile or range with the wrong number of entries | `wrong_type` at the list | `missing_field` or `unknown_field` |
| 7 | A rule type that is not listed | `unknown_reference` at its `type`, and its other fields are not checked | `unknown_field` for those fields |
| 8 | An objectives entry for an alliance no faction has | `unknown_reference` at that entry | Ignore it |
| 9 | Whole numbers that make no sense, such as 0 or negative health | The file opens, because no code covers this. The editor will not let you type one. | `wrong_type` |
| 10 | `6.0` in a file | Accepted and saved as `6`. JavaScript cannot tell them apart. | `wrong_type` |
| 11 | Numbers beyond 2^53 − 1 | `wrong_type`. Accepting one would silently change it on saving. | Accept |
| 12 | Grid symbols outside the basic character range, such as emoji | Refused, because JavaScript counts each as two characters | Accept |
| 13 | The same key written twice in one object | The last one wins, as JavaScript reads it | Refuse the file |
| 14 | Code and location for a file that is not JSON | `invalid_json` at an empty location | Any message |
| 15 | A person's alliance with no objectives entry at all | `missing_objective` at `/objectives/<alliance>/victory`, though nothing is there yet | Point to `/objectives` |
| 16 | Which alliances `no_eligible_unit` covers | Only a person's. It appears once for each seize rule, and any unit in the alliance counts, even one the AI controls. | Every alliance with a seize rule |
| 17 | Units that share a tile off the map or on a wall | Both problems are reported | Only the first |
| 18 | A pack with no person's faction | It opens with no problem listed, and Play shows a message instead of starting | Refuse it, or add a code |
| 19 | Placing or dragging a unit onto another, or onto a wall | Allowed, and shown as a problem to fix | Prevent it |
| 20 | Removing a unit that a rule protects | Allowed, and shown as a problem to fix | Prevent it, or remove the rule too |
| 21 | Whether "edit properties" includes IDs | No. IDs are shown but fixed, so references cannot break. | Allow it and update every reference |
| 22 | Whether an edit may be launched before it is saved | Yes. The preview plays what is on screen. | Save first |
| 23 | What lies under clear pixels in terrain images | White, as in the supplied preview image | Plain terrain |

## Session 3: player app

| | |
| --- | --- |
| Tool and model | Claude Code, claude-opus-5-5 |
| Started | 2026-12-12 23:02 (UTC-8) |
| Stopped and restarted | Stopped about 23:06, restarted 2026-12-13 01:30. Files already written were kept. |
| Finished | 2026-12-13 01:57 (UTC-8) |
| Active time | About 31 minutes |
| Human help | None, apart from being told to continue |

**State:** complete. The next session is the browser build. The player app asks the desktop only for what `src/desktop/host.ts` lists, so a browser version needs its own copy of those calls.

**To resume:** read this log and `git status`, then run `npm ci`, `npm run check` and `npm run test:interface` in `prototypes/typescript`.

### Results

| Check | Windows 11 | Linux (Ubuntu under WSL, three fresh clones) |
| --- | --- | --- |
| `npm run check` | Passed | Passed |
| Rule, pack, editing and play tests | 86 of 86 | 86 of 86 |
| Expected logs | 18 of 18 | 18 of 18 |
| Interface tests | 22 of 22 | 22 of 22 |

All input below was simulated. The tests start the built app and send it mouse, touch and key events. The controller is a stand-in for the browser's list of gamepads.

| Acceptance | Result in the player app |
| --- | --- |
| A1 to A7 | Passed. All 18 scripts were played with mouse clicks, using "Start from" for their starting states. The saved logs match `expected/`. The six refused actions in `A2_ineligible_rejected` and `R8_rejections` are never offered, so `rejected` is empty in those two. |
| A2, menu | Passed. Blade on the objective is offered only Wait. The Captain is offered Seize. |
| A6 | Passed at normal speed, without skipping |
| A8 | Passed with mouse, touch and controller. Before each attack the forecast was opened and the move cancelled. |
| L1 | Passed. Both skins were chosen during a battle, with the same log. |
| U1 | Passed at both sizes. A test looks for anything cut off, and screenshots were inspected by eye. |
| U2 | Simulated only. Each device won the whole battle alone, and a fourth run changed device after every action. |

To test the tests, 22 bugs were planted in `src/play/`. The tests caught 16. Tests were added for the other six, and all 22 are now caught.

### Not tested

- **A real touch screen or controller.** Feel, button layout on other controllers, and comfort are unknown.
- A person playing `FULL_win_from_start` by hand, as A8 words it.
- Native Linux outside WSL, and macOS.
- Screen readers, and the system's own file windows.
- The upright phone layout. It has styles but nobody has looked at it.

### Failed attempts and defects

- The first command after installing lost access to Node, so one edit was missing after the restart. It was made again.
- One command that created most of the interface was too long for Windows and did nothing. The files were written separately.
- At first the touch and controller tests skipped the enemy phase with the mouse. They now use only their own device.
- Defects found in screenshots or tests, all fixed:
  - At 844 by 390 the menu was too tall, so Leave battle was cut off.
  - The objective hid a unit's team ring at that size. The health number now also has the team's colour.
  - Damage labels covered the target's health, and faded in too slowly to read at once.
  - A controller press while the app was loading highlighted the seed instead of Play. The app now appears once it has loaded.
- On two fresh Linux clones several interface tests failed at once. Both test files were probably downloading Electron together, but this could not be reproduced separately. The files now run one at a time, and three fresh clones passed.

### Known limits

- A controller cannot open or save files, because the system's own window does that. It can finish a battle.
- Leaving or restarting a battle does not ask first, and its log is lost unless saved.

### Guesses

| # | Unclear | Assumed | Could also mean |
| --- | --- | --- | --- |
| 1 | How a tester reaches the starting states of A1 to A5 in the player app | The start screen lists those in `action-scripts.json`, and can open another file | Separate packs, or the headless runner only |
| 2 | Whether choosing one sets the seed | Yes, to the script's seed, which can then be changed | Keep the seed already typed |
| 3 | Whether a phase ends by itself once every unit has acted | No. The player ends it, and is asked first if units can still act. | End it automatically |
| 4 | What "undo a move" restores | The unit returns and stays selected. Nothing is recorded. | Also deselect it |
| 5 | Whether the forecast includes follow-ups and the counter | Yes, with the order of strikes, and "No counter" when out of reach | First strike only |
| 6 | Which targets to mark before a unit moves | Every enemy it could attack from any tile it can reach | Only those in range now |
| 7 | Whether events may be skipped or sped up | Yes. The log is the same. | Always show them in full |
| 8 | What to save during playback | The whole log so far, including events not shown yet | Only what has been shown |
| 9 | What a pack that blocks play does in the player app | It opens, lists its problems, and Play is disabled | Refuse to open it |
| 10 | "By hand" in A8 | Simulated input through the real interface, as the brief asks | Only a person counts |
| 11 | Whether "touch alone" and "controller alone" include opening a pack and saving a log | No, only starting and finishing a battle | Every function of the app |
| 12 | Sizes 1280 by 800 and 844 by 390 | The area inside the window, without its frame | The whole window |

## Session 4: browser version, packages and acceptance

| | |
| --- | --- |
| Tool and model | Claude Code, claude-opus-5-5 |
| Started | 2026-12-13 09:49 (UTC-8) |
| Finished | 2026-12-13 10:32 (UTC-8) |
| Active time | About 43 minutes. No usage limit was reached, so there were no stops or restarts. |
| Human help | None |

**State:** complete. Building stops here, and session 5 is for maintenance tasks. [ACCEPTANCE.md](ACCEPTANCE.md) holds the results, measurements and unfinished work.

**To resume:** read this log and `git status`, then run `npm ci`, `npm run check`, `npm run test:interface` and `npm run web:test` in `prototypes/typescript`.

### What was added

- A browser player that can be installed and works offline, and a page that checks all 18 logs in any browser.
- An unfinished battle is kept after every action, in the browser and on the desktop.
- The editor preview offers the test starting states, so all 18 scripts could be played there. Before, only one had been.
- Packages for Windows and Linux, and a command that measures them.
- A list of every dependency, which `npm run check` keeps up to date. One package was added: `@electron/packager` (BSD-2-Clause).

### Results

| Check | Result |
| --- | --- |
| `npm run check` | 89 of 89 tests and 18 of 18 logs, on Windows and on Linux (Ubuntu under WSL, fresh clone) |
| Interface tests on the packaged apps | 24 of 24 on Windows and on Linux |
| Browser tests | 18 of 18 in Chrome 158 and in Edge 159 |

To test the tests, 7 bugs were planted in the code that keeps a battle. The tests caught 6. A test was added for the last, and it is now caught.

### Not tested

- Any phone, touch screen or controller.
- Safari, and saving a log through the iPhone's share sheet.
- Native Linux outside WSL, and macOS.
- A person playing by hand, as A8 words it.
- The system's own file windows, and screen readers.

### Failed attempts and defects

- The first browser test run hung for over six minutes. The tests tried to delete the browser's files before closing it. They now do so at the very end.
- One browser test failed because it pressed Play before its file had opened. The mistake was in the test.
- The first attempt at the Linux run stopped at once because of a path mistake.
- A one-off test with Playwright's WebKit failed several times. One cause was a defect in the app, below. The others were mistakes in timing in that test. It is not part of the test commands.
- `npm run web:test` first ran the desktop app by mistake, because no browser was named. It now uses Chrome unless told otherwise. The Chrome and Edge results above are from after this was fixed.
- Defects found in the app, all fixed:
  - Where a browser has no controller support, the app raised an error on every frame. It still played.
  - On a touch screen the first instruction said "Click" until the first tap.
  - Held upright, the panel grew as it filled, which moved the map under the player's finger.

### Guesses

| # | Unclear | Assumed | Could also mean |
| --- | --- | --- | --- |
| 1 | How a browser build can match the six refused actions, which its menus never offer | The check page runs the scripts themselves in the browser and compares the whole file. Logs saved by playing have an empty `rejected` list. | The menus should let a tester try refused actions |
| 2 | Whether A7's "editor preview" covers scripts that need a `setup` | Yes, so the preview now offers the same starting states as the player app | Only scripts without a `setup` |
| 3 | What "keep a save" means in U5, when Milestone 0 has no saves | One battle can be continued after closing the app. It is kept after every action. | Keep a saved log, or several saves chosen by the player |
| 4 | What to keep | The pack, start, seed and the person's orders. A future version with different rules might refuse to continue it, or reach another result. | The whole state of the battle |
| 5 | Whether a new battle may replace the kept one | Yes, at its first action, without asking | Ask first, or keep both |
| 6 | Whether the browser player must open other packs and save logs | Yes, the same as the desktop player | Only the reference battle |
| 7 | Whether "Real Chrome or Edge" allows simulated input | Yes. The installed browsers were used, with their windows visible, but driven by tests. | A person must try it |
| 8 | What to package | One folder for each app, without an installer, since the specification leaves installers out | One package holding both, or installers |
| 9 | Whether WSL counts as running natively on Linux (U3) | Only partly, so it is recorded as an exception | It counts, or it does not count at all |
| 10 | When startup ends | When the first content is on the screen. The player app shows nothing until it is ready. | When the window opens, or when the map is drawn |
| 11 | When an update reaches someone who plays offline | After the app is fully closed, so files never change during a battle | At once, or when the player agrees |
