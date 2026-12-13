# Acceptance: C#/.NET and Avalonia

Checked on 2026-12-13 at the end of build session 4, against the frozen specification.

**Nothing fails. U2 is untested on real hardware, and U5 is untested on an iPhone.** No person has played either app yet. "Pass" below means that a program used the real interface and the result was right, or that the screenshots were looked at by the agent that built this.

How the evidence was made:

- **Window tests** use the real desktop screens without a monitor, with input simulated inside the program. They pass on Windows 11 and on Ubuntu 26.04 under WSL 2.
- **Browser tests** use the built page in real Microsoft Edge 159, both with a visible window and without one. Mouse, touch and keys are sent to the browser itself. The gamepad is made up inside the page.
- **Packaged apps** are the files from `build.py windows`, opened as real windows and used through Windows accessibility.

Run `python prototypes/avalonia/check.py --browser` to repeat the first two. Names in code style are tests.

| ID | Result | Evidence |
| --- | --- | --- |
| A1 | Pass | `A1_seize_is_offered_on_the_free_objective_and_wins`. Also played in Edge. |
| A2 | Pass | `A2_standing_there_does_not_win_and_blade_is_not_offered_seize`. Blade's menu is only Wait and Cancel move. |
| A3 | Pass | `A3_and_A4_are_shown_as_defeats`. Also played in Edge. |
| A4 | Pass | The same test: play goes on in turn 8, then ending the turn loses. Also played in Edge. |
| A5 | Pass | `A5_with_every_enemy_gone_the_battle_goes_on`. Also played in Edge. |
| A6 | Pass | `A6_an_idle_player_sees_the_lancer_move_and_attack_blade`. The packaged Windows player, used through its window, also saved a log equal to the expected one. |
| A7 | Pass | Headless runner: 18 of 18, with two runs identical byte for byte, on Windows and Linux. Desktop player and Edge: the 16 scripts that a person can play match. The rules inside the Edge page: 18 of 18. Editor preview: the full battle matches the runner. Other stacks were not looked at, so agreement with them rests on the shared expected logs. |
| A8 | Pass, with simulated input | `A8_and_U2_the_full_battle_by_one_device_alone_gives_the_expected_log` on the desktop, and `U4_and_A8_...` in Edge. Each opens a forecast and cancels the move before every attack. A person has not done it by hand. |
| E1 | Pass | `E1_paint_place_move_edit_and_objective_each_undo_and_redo` |
| E2 | Pass | `E2_a_battle_changes_nothing_that_is_saved` |
| E3 | Pass | `E3_save_close_and_reopen_keeps_the_meaning`. The system's own Open and Save dialogs are replaced by fixed answers in tests, so those are untested. |
| E4 | Pass | All 14 broken packs give the expected code and location through the real command. `E4_a_pack_that_cannot_open_keeps_the_one_already_open` and `E4_a_problem_is_shown_where_it_is_fixed_and_blocks_play_until_then` cover the editor. |
| U1 | Pass, not judged by a person | `U1_nothing_needed_is_cut_off` at both sizes on the desktop, and `U1_no_button_is_cut_off` at both sizes in Edge, also with a notch and upright. `U1_a_press_lands_where_it_should_on_a_scaled_display` plays a battle at a real 125% scale. Screenshots at both sizes were looked at. The smallest words are about 12 units high. |
| U2 | **Untested on hardware**, passes simulated | The full battle was finished by touch alone, gamepad alone, mouse alone and keyboard alone, on the desktop and in Edge. On the desktop it was also finished changing device at every action. Missing: a touch screen, a gamepad, and a person with a mouse. |
| U3 | Pass, with exceptions | Windows 11: the packaged editor and player open, and were used through their windows. Linux: the whole check passes from a new clone, and both packaged apps open their windows. Exceptions: Linux was only Ubuntu under WSL 2, and nobody has looked at those Linux windows. |
| U4 | Pass | The page opens the reference battle in Edge. 16 logs, downloaded after playing by touch at 844 by 390, match. So do all 18 from the rules in the page. The full battle matches at both sizes. Chrome, Firefox and Safari are untested. |
| U5 | **Untested on an iPhone** | See below. |
| L1 | Pass | `L1_changing_skin_during_a_battle_changes_looks_and_not_the_log`, and `L1_the_skin_can_change_during_a_battle` in Edge. The missing image is announced and shows a placeholder. |

## U5: what is ready and what is not known

Ready, and tested in Edge at iPhone size:

- The page keeps all its files on the first visit, then opens with the server stopped.
- A battle is kept after every action. `U5_a_battle_goes_on_offline_after_closing_the_browser` plays half the battle, closes the browser, stops the server, opens the page again, chooses **Continue battle**, wins, and saves the expected log.
- The page has an app name, icons and full-screen settings for the home screen, and keeps clear of a simulated notch and home bar.

Not known without an iPhone:

- Whether it runs in Safari at all, and how fast. Edge with its processor slowed four times started in about 3.5 seconds.
- Adding it to the home screen, opening it offline from there, and whether iOS keeps the saved battle. It needs an HTTPS address first. `serve.py` is only for the same computer.
- Saving a log from the home screen, which uses the iPhone's share sheet.
- A gamepad.

## Sizes, starting time and memory

Measured on 2026-12-13 on a desktop computer with an AMD Ryzen 7 9800X3D. Times are from opening the program until its window exists, with the files already in the system's cache. Each is the range of six starts.

| | Size | Start | Memory on the start screen |
| --- | --- | --- | --- |
| Editor, Windows | 22.2 MB | 1.1 to 1.3 s | 137 MB working set, 130 MB private |
| Player, Windows | 23.4 MB | 2.3 to 2.7 s | 137 MB working set, 125 MB private. About 155 MB working set in a battle. |
| Both, as a Windows zip | 35.1 MB | | |
| Editor, Linux in WSL 2 | 22.6 MB | 0.8 s | 175 MB resident |
| Player, Linux in WSL 2 | 24.3 MB | 0.7 s | 170 MB resident |
| Both, as a Linux tar.gz | 32.6 MB | | |
| Player, Edge | 4.7 MB download with Brotli, 6.4 MB with gzip, 17.0 MB unpacked | 0.7 s from the same computer, 3.5 s with the processor slowed four times | About 430 MB private in a battle, for the browser process that runs the page |

Each desktop app is one file and needs no .NET installed. These are MB of one million bytes for sizes, and of 1,048,576 for desktop memory.

## Unfinished

- Everything marked untested above.
- The map is not described to screen readers beyond its name, and Avalonia gives a web page nothing for screen readers at all.
- The editor cannot change a unit's ID, the map's size, or weapons, factions and terrain types. The specification does not ask for these.
- A very large map shrinks, because the board does not scroll.
- The Windows player starts about a second later than the editor. Starting SDL for gamepads is the likely reason, but this was not measured.
- Windows accessibility failed to read the editor's preview in one of twelve packaged runs after it was fixed. The computer was busy at the time, and it did not happen again.
- The packages are not signed and do not yet carry the full texts of the licences in [DEPENDENCIES.md](DEPENDENCIES.md).
