# Session log: Dart and Flutter

**Resume with:** read this file and `git status`, then run `python prototypes/flutter/check.py --dart <path to dart>`.

**Next:** building has stopped. Session 5 is for maintenance tasks. Open points that need a person or hardware are in [ACCEPTANCE.md](ACCEPTANCE.md).

## Session 1: battle rules without graphics

| | |
| --- | --- |
| Start | 2026-12-13 06:17 UTC |
| Finish | 2026-12-13 06:25 UTC, at the pull request |
| Active time | About 8 minutes by the machine's clock |
| Stops and restarts | None |
| Human help | None after the brief |
| Tool and model | Claude Code, claude-opus-5-5 |
| Versions | Flutter 3.50.3, Dart 3.14.3 |

### What works

- The rules, dice, AI and objectives in `battle/`, with no Flutter dependency.
- The headless runner, and one command for every check.

### Evidence

| Check | Windows 11 | Ubuntu 26.04 under WSL |
| --- | --- | --- |
| `tools/demo.py compare` | 18 of 18 logs match | 18 of 18 logs match |
| Tests | 33 pass | 33 pass |
| Two separate runs | Identical bytes | Identical bytes |
| Formatting and analysis | No issues | No issues |

- The two systems also wrote byte-for-byte identical logs.
- The Linux run used a fresh clone of commit `a3b60e2` and a temporary Dart SDK, checked against its published checksum and removed afterwards.
- The first comparison already matched all 18. No rule was changed to fit an expected log. The session read the pack, scripts and dice vectors but never opened a file in `expected/`. Only `tools/demo.py` reads them.
- The whole check takes about 6 seconds on Windows.
- The runner was also given a script with an unknown action and one with an unsafe ID. It reported both, still wrote the good log and exited with 1.

### Failed attempts and defects

- One test failed on its first run because the test tried to edit a unit that was not in its battle. The test was wrong, not the rules.
- Some shell commands failed because the source was too long for one command or they ran from the wrong folder. Nothing was lost.
- No defect in the rules has been found so far.

### Not tested

- Linux outside WSL, macOS, and anything compiled to JavaScript or WebAssembly.
- A Flutter app using this package.
- Packs that break the format. The reader assumes a well-formed pack and may stop with an unhelpful message. It does not detect unknown fields.
- Battles with more than two factions or two alliances. The code allows them, but no test covers them.

### Guesses

None of these affects the 18 expected logs, so matching them does not confirm the guesses.

| Unclear | Assumed | Could also mean |
| --- | --- | --- |
| A command naming a unit that is fallen, removed or unknown | `not_your_unit` | A malformed script that stops the runner |
| An attack with no target, or on an ally or a fallen unit | `invalid_target` | A malformed script, when the target is missing |
| `target` given with `wait` or `seize` | Ignored, and logged as `null` | Rejected |
| An unknown `do`, or a setup naming an unknown unit | That script fails, the others run and the runner exits with 1 | Rejected with a code, or the whole run stops |
| A protected unit that setup removed | Defeat at the next objective check, not at the start | Immediate defeat, or the rule is ignored |
| Setup that already meets a defeat rule, such as turn 9 | Nothing happens until the next written check | Checked at the start |
| Several seize rules | Each tile must be seized once, on any turn and by any eligible unit of that alliance. Seizing the same tile again is `cannot_seize`. | All in one turn, or held at the same time |
| Two alliances meeting objectives at once | Every defeat is checked before any victory, then pack order decides | Each alliance checked in full before the next |
| Several defeat rules met at once | The first listed gives the reason | A fixed priority |
| An alliance with no victory rule | It never wins | It wins at once, since no rule is unmet |
| An enemy with no hostile left | Waits where it is | Moves, or skips its action |
| Several interactions matching one weapon pair | Their bonuses add up | The first or last one counts |
| A pack with no person-controlled faction | Refused, because without a turn limit it might never end | Plays itself |
| Setup health above the pack's value | Accepted as given | Limited to the pack's value |

## Session 2: editor, validation, saving and preview

| | |
| --- | --- |
| Start | 2026-12-13 20:14 UTC |
| Finish | 2026-12-13 20:38 UTC, at the pull request |
| Active time | About 24 minutes by the machine's clock |
| Stops and restarts | None |
| Human help | None after the brief |
| Tool and model | Claude Code, claude-opus-5-5 |
| Versions | Flutter 3.50.3, Dart 3.14.3 |

### What works

- Pack validation with a headless command, `battle/bin/check_pack.dart`.
- The desktop editor: terrain painting, adding, moving and deleting units, every property in the pack, objectives, undo and redo, open, save, save as, and a question before unsaved work is lost.
- Problems are listed, shown at the field to fix and outlined on the map. Play stays off until they are gone.
- The preview: select, move, forecast, attack, wait, seize, cancel, end turn, choose a seed, reset, save the log and return.
- The three supplied skins, or a skin file from disk, in both the editor and the preview.

### Evidence

| Check | Windows 11 | Ubuntu 26.04 under WSL |
| --- | --- | --- |
| `tools/demo.py compare` | 18 of 18 logs match | 18 of 18 logs match |
| Rule and validation tests | 79 pass | 79 pass |
| Board and skin tests | 5 pass | 5 pass |
| Editor tests, without a window | 37 pass | 37 pass |
| Tour of the real window | 2 pass | Not run |

| ID | How it was checked |
| --- | --- |
| E1 | A test paints, places, moves, edits two properties and moves the objective through the interface, and undoes and redoes each. |
| E2 | A test edits, plays, resets and returns, then compares the saved file with the text from before. |
| E3 | Tests save, close, reopen and compare parsed values, including key order and non-Latin text. |
| E4 | Every file gives its expected answer. Through the interface, the 7 that cannot open are refused and leave the open pack alone. The other 7 show the problem, save unchanged, block play, and play after a fix made in the editor. |
| A7, preview only | Pressing through `A6_enemy_approach` and `FULL_win_from_start` gives the same log as the headless runner, also after a reset. The other scripts need a setup, which the preview cannot apply. |
| L1, partly | The skins change, and the missing image shows a placeholder and a message while play continues. The log does not depend on the skin because the simulation never receives one, but the full script was not replayed under each skin. |

- Pictures of the real window were inspected for editing, the preview, the save dialog, the alternate and missing-image skins, and four broken packs.
- The release build was also started with a pack as its argument, photographed, and closed through its window. It exited with 0.
- The Linux run used a fresh clone of commit `1acc80e` and a temporary Flutter SDK, checked against its published checksum and removed afterwards.
- The whole check takes about 41 seconds on Windows, over the ten-second target in the principles. `--rules-only` covers the rules alone.

### Failed attempts and defects

- The `file_selector` package could not be built. Flutter needs Windows Developer Mode for any plugin with native code, which is a system setting. The editor draws its own file dialog instead.
- Found by tests and fixed: a tile problem was shown twice, once under each number, and one dropdown overflowed.
- Found in pictures and fixed: borders hid team rings, health numbers covered them, and the "Saved" message covered the preview's log.
- Found while writing validation and fixed: a negative terrain cost would have made the route search run for ever. A battle now refuses to start.
- Git would have changed line endings in the copied skin files. `.gitattributes` now prevents that.
- Two shell commands failed or hung because of mistakes in them, and one was refused because it included a blocked pull request listing that was not needed. Nothing was lost.

### Not tested

- The editor's window on Linux. Building it needs system packages that were not installed. Only its tests ran there.
- Other window sizes than 1280 by 800, other display scales than 125%, touch and controllers. The editor targets a mouse and keyboard.
- Opening a skin file from disk through the interface. It uses the same loader as the supplied skins.
- Very large maps, and files changed by another program while open.
- A person using the editor. Every run was automated.

### Known limits

- The map's size cannot be changed. Terrain types, weapons, interactions and factions can be edited but not added or removed.
- Terrain symbols and weapon keys cannot be renamed. Renaming an alliance is refused when its objectives would be left without one, and the message only says that the name is not defined.
- The preview always starts from the pack. It has no setup for test states.
- The preview shows results as text and does not animate.

### Guesses

None of these affects the supplied broken packs or logs, so passing them does not confirm the guesses.

| Unclear | Assumed | Could also mean |
| --- | --- | --- |
| Which problem is "first" when a pack has several | The order of the table: version, fields, grid, references, duplicates. Within fields, the format's own order. | The order in the file, or any one of them |
| `format_version` missing, `"1"` or `1.0` | `unknown_version` | `missing_field` or `wrong_type` |
| Where an undefined grid symbol is | Its row, such as `/grid/2` | A row and column |
| Where a wrong value inside a tile or range is | The whole pair, such as `/units/2/tile` | The single number |
| `/` or `~` inside a name in a location | Escaped as in JSON Pointer, `~1` and `~0` | Written as they are |
| A file that is not an object | `wrong_type` at an empty location | Refused as invalid JSON |
| An unknown rule `type` | `unknown_reference` at the `type` | `wrong_type` |
| Objectives for an alliance no faction has | `unknown_reference` at the alliance | Ignored |
| No objectives entry for the person's alliance | `missing_objective` at the place the empty list would be | `missing_field` |
| `no_eligible_unit` and `invalid_objective_tile` for AI alliances | Reported for every alliance that has a seize rule | Only the person's alliance |
| A unit off the map that shares its tile with another | Both problems are reported | Only the first |
| `status` with an unfamiliar word | Accepted, since it has no effect | `unknown_reference` |
| Values with no stated limits, such as 0 health or a hit of -5 | The pack opens and plays. The editor does not let an author type values below a sensible minimum. | A problem to report |
| A negative terrain cost, or no person-controlled faction | No code fits, so the checker reports nothing. The battle refuses to start and the editor says why. | A new code |
| Two equal keys in one JSON object | The last one counts, as Dart's reader does | Refused |
| What the checker's exit code means | 1 when there is any problem | 0 whenever the check itself ran |
| "Keep `status` and `pack_version` unchanged" | Shown but not editable | Only that saving must not change them |
| "Place units" in E1 | Add new units as well as position existing ones | Only position existing ones |
| What renaming a unit or faction should do | References to it follow, as one undo step | They stay and become a problem |
| Moving a unit onto a wall or another unit | Allowed, then reported, since a working copy may be invalid | Prevented |
| Which objective the map tool moves when there are several | The first one of the person's alliance. Others have "Pick on map". | A choice each time |
| Seed limits | Any whole number Dart can hold, including negative ones | Positive only |

## Session 3: player app

| | |
| --- | --- |
| Start | 2026-12-13 20:41 UTC |
| Finish | 2026-12-13 21:40 UTC, at the pull request |
| Active time | About 40 minutes by the machine's clock, plus about 20 waiting for Linux checks |
| Stops and restarts | None |
| Human help | None after the brief |
| Tool and model | Claude Code, claude-opus-5-5 |
| Versions | Flutter 3.50.3, Dart 3.14.3 |

### What works

- The player app: open a pack, choose a seed, skin and optional test setup, play, and save the log.
- Reachable tiles, attackable units, a forecast before every attack, undo of a move, menus that hold only legal actions, and results shown on the map and in words.
- Enemy actions play one at a time: the unit walks its route, then each strike is shown. They can be sped up or skipped.
- Mouse, touch, controller and keyboard, all through the same session, so they can be mixed at any time.
- The editor's preview is now the same battle view. Its old session and page were removed.

### Evidence

Input below is simulated. No real touch screen or controller was used.

| Check | Windows 11 | Ubuntu under WSL |
| --- | --- | --- |
| `tools/demo.py compare`, headless runner | 18 of 18 logs match | 18 of 18 logs match |
| `tools/demo.py compare`, logs saved in the player app | 16 of 16 match | 16 of 16 match |
| Rule and validation tests | 79 pass | 79 pass |
| Board and skin tests | 5 pass | 5 pass |
| Battle session and controller tests | 13 pass | 13 pass |
| Editor tests, without a window | 34 pass | 34 pass |
| Player tests, without a window | 35 pass | 35 pass |
| Tour of the editor's real window | 2 pass | Not run |
| Tour of the player's real window | 2 pass | Not run |

The editor has three fewer tests than before because the preview's session tests moved to `play/`.

| ID | How it was checked in the player app |
| --- | --- |
| A1, A3 to A6 | A test chooses the script's setup on the start page, plays it with the mouse and saves the log, which matches the frozen one. |
| A2 | The same for the Captain. With Blade on the objective, the menu holds only Wait and Undo move. |
| A7 | 16 of the 18 scripts are played and saved this way. The other two, `A2_ineligible_rejected` and `R8_rejections`, need illegal commands, which the app never offers. Tests check that instead. |
| A8 | `FULL_win_from_start` is played from the start page to the saved log. Before each attack the forecast is opened and the move undone. The log matches. |
| U2, simulated | A8 is repeated by mouse alone, touch alone, controller alone and all three in turn, at both sizes. All eight logs are identical. |
| L1 | A8 is repeated under the alternate and missing-image skins with the same log. The missing image shows a placeholder and a message. |
| U1 | The tour stops at 25 points at each size in the real app with its real fonts. It checks that all text is inside the window and at least 12 pixels high, that nothing needed has to be scrolled to, and that tiles are at least 40 pixels wide. The pictures were then inspected, with closer attention to the small size. |

- The Linux run used a fresh clone of commit `6c1ff8e` and a temporary Flutter SDK, checked against its published checksum and removed afterwards. Only the documents and `check.py` changed after it.
- Menus were also compared with the rules for every unit on every tile it can reach on turn 1.
- The tour sets the size inside the app at a display scale of 100%. The release build was also started and its window really resized to both sizes at 125%, but only its start page was photographed there.
- The whole check takes about 85 seconds on Windows, over the ten-second target. `--rules-only` covers the rules alone.

### Failed attempts and defects

- Found in pictures and fixed: the map shrank to a tiny square behind "Enemy phase" and "Victory". The automatic checks had passed, so they now check the map's size too.
- Found by the controller test and fixed: moving up from Start battle jumped over the seed button. Flutter prefers whatever is straight above, so the app now moves one row at a time.
- Found in pictures and fixed: reachable tiles looked green, sprites hid most of some team rings, and the End turn button floated in the middle of the panel. Health numbers now sit on the team's colour.
- Found by the tour and fixed: after Wait, the Skip button flashed for a moment.
- Some tests were wrong and were corrected: one assumed Skip was still there, one reused loaded text between tests and hung, and one did not draw a frame before pressing. The last of these was committed failing in `180fce0` and fixed in `6c1ff8e`.
- The first Linux run filled its temporary disk. One editor test file did not load, yet Flutter exited with 0 and `check.py` reported success. Nothing was counted from that run. A second run with enough space passed, and `check.py` now also requires Flutter's "All tests passed". That change was tried on Windows only. Why Flutter exited with 0 was not found.
- Two shell commands failed because they were too long or ran in the wrong folder. Nothing was lost.

### Not tested

- **Real touch screens and real controllers.** Windows was asked for controllers and answered without error, but none was used in a test. The button numbers come from documentation.
- Controllers on Linux. Only the decoding of their events was tested.
- Either app's window on Linux. Only the tests ran there.
- A person playing a battle. Every run was automated.
- Typing with an on-screen keyboard. The seed has its own digit buttons, and a log can be saved under the suggested name.
- Maps much larger than 8 by 8. The map shrinks to fit and cannot be zoomed or moved, so tiles would become too small to touch.
- Opening a skin file from disk through the interface, and screen readers.

### Known limits

- Only controllers that Windows treats as Xbox controllers work there. Flutter plugins that support more need Windows Developer Mode, a system setting.
- Button names are not shown on screen. The README lists them.
- At 844 by 390 the pixel art is scaled by an uneven amount, because the next whole size down makes tiles 32 pixels wide.
- A unit moves from tile to tile without sliding and always faces forward.
- Leaving a battle does not ask first. Nothing is saved except the log.

### Guesses

| Unclear | Assumed | Could also mean |
| --- | --- | --- |
| How a tester reaches the starting states of A1 to A5 in the player app | The start page can load one script's seed and setup | Only automated tests apply setups |
| Whether a saved log from a test setup should say so | No. It has the shared form and is named after the script. | Record the setup in the log |
| "By hand" in A8 during an automated session | Simulated input through the real interface, with a person's run still to do | Only a person can meet it |
| "Undo a move before each attack" | Open the forecast, go back, undo the move, then move and attack again | Undo first, then open the forecast |
| Whether pressing a target attacks at once | It only opens the forecast. Attack must be confirmed. | A second press on the target attacks |
| Attackable targets before a tile is chosen | Every enemy in reach after some move is red. After the move, only those in range. | Only those in range after moving |
| Ending a turn | Only when the player says so, with a question if units can still act | End by itself when every unit has acted |
| Choosing a tile for a unit that stays put | Press its own tile | Offer actions at once on selection |
| 844 by 390 | Layout size at a scale of 1. A real phone has more pixels for the same layout. | Physical pixels |
| "Read without zooming" | Text of at least 12 pixels and tiles of at least 40 | A stricter size |
| A pack with problems that block play | The player app refuses it, lists the problems and keeps the previous pack | Open it and only block Start |
| Whether the player app may include a pack | Yes, an exact copy of the reference battle, so it starts without a file | Always ask for a file |
| "Switching during a battle" | At any moment, even halfway through one unit's action | Only between actions |
| "The turn" in U1 | Turn number, last turn and whose phase it is | The number alone |
| How long results stay | About one second each, with a fast setting and Skip | Wait for a press after each |

## Session 4: browser version, packages and acceptance

| | |
| --- | --- |
| Start | 2026-12-13 21:41 UTC |
| Finish | 2026-12-13 22:59 UTC, at the pull request |
| Active time | About 80 minutes by the machine's clock, much of it waiting for browser and Linux runs |
| Stops and restarts | None |
| Human help | None after the brief |
| Tool and model | Claude Code, claude-opus-5-5 |
| Versions | Flutter 3.50.3, Dart 3.14.3, Chrome 158, Edge 159 |

### What works

- The player app in a browser, with its own files, controllers and saved battle. It opens without a connection after the first visit.
- One command each to build, serve, check and measure it: `browser.py`.
- Packages of both apps for Windows and Linux: `package.py`.
- The editor's preview can start from a test setup, like the player app.
- Screen readers are told what is on each tile. The browser check finds tiles the same way.

[ACCEPTANCE.md](ACCEPTANCE.md) has the result and evidence for every item, and the measurements.

### Evidence

| Check | Windows 11 | Ubuntu 26.04 under WSL |
| --- | --- | --- |
| Headless runner | 18 of 18 logs match | 18 of 18 logs match |
| Logs saved in the desktop player app | 16 of 16 match | 16 of 16 match |
| Tests: rules, board, play, editor, player | 79, 5, 15, 51 and 40 pass | The same |
| Tours of both real windows | 4 pass | 4 pass |
| Rules as JavaScript, in Chrome and Edge | 18 of 18 logs match | Not run |
| Logs saved in the browser version, in Chrome and Edge | 16 of 16 match, and 11 more full battles are identical | Built, not run |

- The Chrome runs had no visible window, and the Edge run had one. Both are the installed browsers. The last run in each used the final code.
- In those runs, no request went to another site.
- The full battle was also played once in WebKit, posing as an iPhone, with the server stopped halfway. WebKit was a temporary download.
- A new version was seen to replace the old one the second time the app opened, and an incomplete one did not replace a working one. That was a separate trial, not part of `browser.py check`.
- The Linux runs used commit `3f22c8c`, a checked Flutter SDK and checked Ubuntu packages unpacked into a temporary folder. Nothing was installed, and the folder was removed. Only documents changed after that commit.

### Failed attempts and defects

- Found by the browser check and fixed: the message after saving a log covered **End turn** for a few seconds. It now appears over the map and lets presses through.
- Found by the browser check and fixed: the arrow on the seed's delete key is not in the Roboto font, so the browser asked Google for another font. It is now an icon.
- Found in WebKit and fixed: a browser without controller support logged an error for every read.
- Found while reading the code and fixed: browsers round very large seeds, which would change the dice. Every version now refuses seeds over 15 digits.
- The first Linux start times were about 75 ms because the timer counted a helper window of one pixel. It now waits for the real one.
- The first Linux build could not find one Ubuntu file that was installed but not in the temporary folder.
- The browser check itself pressed tiles while a page was still sliding in, and saved downloads to a wrong path at first. Two new editor tests had mistakes. All were corrected.

### Not tested

- An iPhone, Safari, a real touch screen and a real controller.
- A person playing or editing.
- Linux without Windows around it, and a Windows computer other than this one. The packages were started only where they were built.
- The browser version on a real web server, in Firefox, and compiled to WebAssembly. Flutter says it could be.
- The browser version in a browser on Linux.

### Known limits

- The saved battle exists in the browser version only, and there is one.
- In the browser, a pack with `6.0` instead of `6` opens, because JavaScript does not tell them apart. The desktop apps refuse it.
- Names in a writing system that Roboto lacks, such as Japanese, make the browser ask Google for a font. Offline they show boxes.
- The editor has no browser version.
- The packages are not signed, so Windows may warn before the first start.

### Suggested CI changes

Not made, because `.github/workflows/` is not to be changed. On each system in the existing matrix, install Flutter 3.50.3 and run `check.py`. On Linux, also run `browser.py build` and `browser.py check` with the Chrome that GitHub supplies. These have not been tried on GitHub.

### Guesses

| Unclear | Assumed | Could also mean |
| --- | --- | --- |
| "Opens the reference battle" in U4 | It is included and ready on the start page | Opened from a file, which also works |
| "Matches the expected logs" for the two scripts with illegal commands | The same rules run them in the browser without the app | The app must accept illegal commands |
| "Keep a save" in U5, while the scope leaves saves out | One battle kept automatically in the browser version | Several saves, saves on the desktop too, or only a saved log |
| What happens to the save when the battle ends | It stays, so that the log can still be saved | It is removed |
| Saving a log in a browser | A download under the suggested name | A choice of name and folder |
| "In editor preview" in A7 | Every script whose commands are legal, so the preview gained test setups | Only battles that start from the pack |
| Which browser versions to support | Recent ones, with one drawing engine for all | The smallest download for each |
| "Package", while the scope leaves installers out | An archive to unpack and start | An installer |
| Whether to include Microsoft's C++ runtime | Yes, beside the app, as Microsoft allows | Ask people to install it |
| Startup time | Until the window shows its first frame | Until a battle can be played |
| A seed that browsers cannot hold | Refused everywhere, so that every version accepts the same seeds | Refused in browsers only |
