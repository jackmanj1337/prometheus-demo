# Session log: Dart and Flutter

**Resume with:** read this file and `git status`, then run `python prototypes/flutter/check.py --dart <path to dart>`.

**Next:** finish session 2: the shared board and skins, then the editor, the preview and their tests.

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

In progress. Validation and `battle/bin/check_pack.dart` work.
