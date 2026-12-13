# Session log: Godot prototype

## To resume

1. Read this file and `git status`. Session 4 is on branch `agent/godot-session-4`.
2. Set `GODOT` to the Godot 4.6.3 console program.
3. Run `python prototypes/godot/check.py` from the repository root. It should end with `All checks passed.`
4. For the browser version: `python prototypes/godot/build.py web`, then `serve.py` or `check_browser.py` in the same folder.

**Works:** everything the acceptance list asks of this stack, apart from what needs real devices. See [ACCEPTANCE.md](ACCEPTANCE.md).
**Next:** review of the session 4 pull request. Building has stopped. Session 5 is for maintenance tasks.

**Unfinished:** tests with an iPhone, a touch screen, a controller, a Linux computer and a person. Nothing is known to be broken.

## Session 4 (2026-12-13, US Pacific time)

| Time | Event |
| --- | --- |
| 09:49 | Started. The session 3 check passed |
| 09:53 | All five packages built at the first try |
| 09:55 | The browser ran all 18 scripts, and every log matched |
| 10:00 | Every check passed in Chrome, including offline |
| 10:08 | Checks and packages passed in Linux |
| 10:15 | Edge passed. Planted-bug check, acceptance list and README |
| 10:27 | Edge passed again, on the final build |
| 10:30 | Finished: pull request opened |

Times between start and finish are close estimates. Active time: about 41 minutes. Stops for usage limits: none. Model: claude-opus-5-5 in Claude Code.
Human help: the starting brief only. No corrections or decisions.

### Added

- The browser version, its build and its server. It can be installed, and works offline after one visit.
- Packages of the editor and player for Windows and Linux, buildable on either.
- An unfinished battle is kept after every action, and can be continued after closing the app. U5 needs this.
- `check_browser.py`, which plays the built version in Chrome or Edge, and `measure.py`.
- The player app now fits a phone held upright.

### Results

| Check | Result |
| --- | --- |
| `check.py`, Windows 11 | Pass, in about 8 s. It took 18 s until the test files ran side by side |
| `check.py`, Ubuntu 26.04 in WSL 2 | Pass |
| Tests | 111 of 111 |
| `tools/demo.py compare` | 18 of 18, from the runner and from the exported players on both systems |
| `check_browser.py`, Chrome 158 and Edge 159 | All 11 checks pass in each |
| A new build replacing one kept offline | Chrome fetched it in the background and used it at the next start. Checked once, not repeatable by a command |
| Packages built on Linux | All built. The Linux player made there gives 18 of 18 |

- 11 bugs were planted one at a time in the new code. The checks caught 10. The other showed that a layout rule added that day did nothing, so it was removed.
- Sizes, startup times and memory are in [ACCEPTANCE.md](ACCEPTANCE.md).

### Failed attempts and defects

- The first screen was cut off on an upright phone. A test at that size did not show it properly at first, because the app's own smallest window was wider than the phone. Both were fixed.
- Two symbols, a warning sign and circled letters, came from the computer's fonts. A browser does not lend its fonts to Godot, so they became plain text.
- Two browser checks failed through mistakes of their own: one tapped the wrong row of a list, and one waited five seconds for every broken pack.
- After a finished battle, leaving through the menu said it could be continued. Fixed.
- A clone of this checkout inside Linux failed, because its Git folder has a Windows path. An archive of the commit was used instead.
- In a private window, Chrome downloads the engine twice on the first visit. In a normal one the second request only confirms the first.

### Guesses

| Unclear | Assumed | Could also mean |
| --- | --- | --- |
| "Check all 18 logs in the browser" | The browser build runs the 18 scripts itself, and also plays the 16 that are possible by hand | Only those played by hand, or only those run by itself |
| "Real Chrome or Edge" | The installed browsers, driven by a program and without a visible window | A person using them |
| Which "both screen sizes" a phone has | 844 by 390 page pixels, tested with one and with three device pixels for each | 844 by 390 device pixels |
| Whether U1 covers the editor at 844 by 390 | No. It is a desktop program, at least 1024 by 640 | Yes |
| Whether a kept battle belongs in Milestone 0 | Yes, because U5 asks for a save that survives closing. One battle only, without a list of saves | Left to the finalists |
| What "keep a save" means | The unfinished battle | The saved log, or an edited pack |
| A new battle while another is kept | Replaces it, and the first screen says so | Ask first, or keep both |
| A kept battle that has ended | Forgotten. Its log must be saved from the last screen | Kept until the player leaves |
| "Package" | A zip with one program that runs where it is unpacked. Not signed | An installer, which the specification excludes |
| "Startup time" | Until the first frames are drawn | Until the first battle can be played |
| "Browser download size" | What a first visit receives from a server that compresses | The size of the files |
| What a newcomer may be asked to install | Python, Godot, its export templates, and Playwright for the browser check alone | Nothing beyond Godot |

### Not tested

- An iPhone, Safari, or any real touch screen or controller.
- A person playing or editing, in any version.
- Linux outside WSL. The Linux programs were started and drawn there, but no battle was played in a window.
- Editing and saving in the exported editor. It was started, and its first screen looked at on Linux. The same code is tested from the project.
- The desktop file windows, and dropping a file onto the window or page.
- The message shown when the browser loses the graphics.
- Macs, ARM computers, Firefox, and an address on the internet.

### Left out

- The editor in the browser, and adding a skin there.
- Sound, and walking animation for units.

## Session 3 (2026-12-12 to 13, US Pacific time)

| Time | Event |
| --- | --- |
| 23:00 | Started. The session 2 check passed |
| 23:08 | Stopped by a usage limit, with the shared pieces of the battle screen written |
| 01:30 | Restarted. The player app ran at the first try. First screenshots |
| 01:45 | 108 of 108 tests passed |
| 01:50 | Planted-bug check, then one test corrected |
| 01:55 | Finished: pull request opened |

Times between start and finish are close estimates. Active time: about 33 minutes. Stops for usage limits: one. Model: claude-opus-5-5 in Claude Code.
Human help: the starting brief, and one message to continue. No corrections or decisions.

### Results

Windows 11, Godot 4.6.3:

| Check | Result |
| --- | --- |
| `check.py` | Pass, in about 14 s. This is over the 10 s target: the interface tests take most of it |
| Tests | 108 of 108 |
| Broken packs, through `check_pack.py` | 14 of 14 |
| `tools/demo.py compare` | `18 of 18 logs match.` |

Player app. "By hand" means simulated events, sent through the same path as real ones:

| ID | Result | Evidence |
| --- | --- | --- |
| A1 to A6 | Pass | Each script is played by hand from its own starting state. Other tests check the menus, the turn 8 loss, and that the Lancer is seen to walk and strike |
| A7 | Pass | 16 of the 18 scripts played by hand give the expected log. The other two test refused moves, which the app never offers. The runner covers all 18 |
| A8 | Pass | `FULL_win_from_start`, with a forecast and an undone move before each attack, then Save log. Run by mouse, touch and controller at both sizes, and by keyboard at 1280 by 800 |
| L1 | Pass | The skin changes twice in the middle of that battle. The log still matches, and the missing image is named |
| E4 | Pass | All 14 samples say what is wrong. Those that do not open leave the open pack alone. The others block play |
| U1 | Pass, judged by the agent | Screenshots of the real window at both sizes were looked at in every state. A test also checks that all text and buttons lie inside the window, text is at least 15 pixels and buttons at least 43 |
| U2 | Simulated only | Whole battles by mouse, touch and controller alone, and one that changes device at every step. No real touch screen or controller was used |

- One test compares the menu for every unit and tile in five starting states with what the rules accept.
- 19 bugs were planted one at a time in a copy. The player tests caught 18. The other showed that the test for sliding a finger off a tile proved nothing. It was corrected and now catches the bug.
- The editor's preview is now the same battle screen. The plain session 2 preview was removed.

### Failed attempts and defects

- Two commands were too long for the shell and did not run. The files were then written one by one. The usage limit came during the first, so nothing was lost but time.
- Pressing a button replaced that button while Godot was still handling the press. Battles played by touch then went wrong. Presses are now handled just after the event.
- On the number pad, left on a controller jumped to the text box instead of the next number. The neighbours are now set by the program.
- Screenshots showed health numbers hidden under the cursor, reachable tiles that looked grey, and walls marked as dangerous. All were fixed.
- The editor tests had always failed when run alone: the filter word was read as a pack to open. The filter is now the `TESTS` variable.
- Without a display, Godot rests 7 ms after each frame, so the tests first took 76 s. The test runner now shortens that.

### Guesses

| Unclear | Assumed | Could also mean |
| --- | --- | --- |
| "Undo a move" | Taking back a move before acting, called Cancel move as in the glossary. A committed action is final | Undoing committed actions |
| How a tester reaches the starting states in A1 to A5 | The first screen lists the shared scripts that have a `setup`. Choosing one also fills in its seed, but plays no actions | Only through the runner, or a developer option |
| A pack with problems, played from a starting state | Still blocked in the player app, as E4 says | Allowed, because `setup` skips those checks. The runner does allow it |
| Attackable targets before a move | Everyone the unit could attack after some legal move. After the move, only those in range from there | Only those in range from where it stands |
| Ending the phase automatically | Never. The app suggests it once everyone has acted | Ending it when the last unit acts |
| Ending the turn while units can still act | Asks first | Ends at once |
| "Saves the log" | Save log writes a new file in the app's own folder and shows where. Save log as… asks for a place | Always ask |
| Which skin returns to the first screen | The one last used in the battle | The one chosen before |
| A8 says "by hand" and the brief says simulated input | Simulated input is the evidence here, and a person should still try it | Simulated input settles it |
| "Read without zooming" at 844 by 390 | The window is 844 by 390 pixels, shown one to one | A phone of that size, with a notch and three times the pixels |
| "Desktop app" | Started through Godot by `player.py`, as the specification allows development builds | An exported program |

### Not tested

- Real touch screens and controllers, and a person playing. Button names follow an Xbox controller. Other controllers show different letters.
- The drop-down lists for starting state and skin by touch or controller. The default values need neither.
- The native file windows for Open pack, Other skin and Save log as…, which a controller cannot use. Dropping a file onto the window is also untested.
- Linux. Nothing from sessions 2 or 3 was run there.
- High-resolution scaling, a phone held upright, and maps much larger than 8 by 8. A large map shrinks to fit, with no zoom.
- An exported program, and any browser.

### Left out

- Sound, and walking animation for units. They slide.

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
