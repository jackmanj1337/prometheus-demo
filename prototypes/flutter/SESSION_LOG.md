# Session log: Dart and Flutter

**Resume with:** read this file and `git status`, then run `python prototypes/flutter/check.py --dart <path to dart>`.

**Next:** finish session 3. The shared `play/` package and the player app's pages are written. The player's own tests, screenshots at both sizes, README and pull request remain.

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
