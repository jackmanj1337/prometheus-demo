# Acceptance: Godot prototype

State on 2026-12-13, at the end of session 4. The checks are defined in [the specification](../../milestone-0/specification.md).

- **Pass** means a repeatable check or a recorded look at the result supports it.
- Devices were simulated. Events entered through the same path as real ones, but no person played, and no real touch screen or controller was used.

| ID | Result | Evidence |
| --- | --- | --- |
| A1 | Pass | Script `A1_seize_wins`, played by choosing Seize in the app |
| A2 | Pass | With Blade on the objective, the menu offers only Wait here and Cancel move. Another test compares every menu in five states with what the rules accept |
| A3 | Pass | Script `A3_protected_unit_falls` |
| A4 | Pass | From turn 8 a unit acts and play continues. Ending the turn then loses |
| A5 | Pass | With no enemy left there is no result, and units can still act |
| A6 | Pass | At normal speed the Lancer is seen to walk to (1,5), then strike Blade |
| A7 | Pass, for this stack | 18 of 18 logs match from the headless runner and the exported player on Windows and Linux, and in Chrome and Edge. Two runs give the same bytes. In the editor's preview, which is the same battle screen, one whole battle was compared, in three skins. Other stacks were not looked at |
| A8 | Pass, simulated | `FULL_win_from_start`, with a forecast and a cancelled move before each attack, then Save log. **Untested:** a person doing it |
| E1 | Pass | Tests paint, place, move, edit and move the objective with mouse and keyboard events, then undo and redo each |
| E2 | Pass | Edit, save, fight, reset, return and save again: the two files are identical |
| E3 | Pass | Save, close, reopen in a new editor: same content |
| E4 | Pass | 14 of 14 codes and locations. The seven that open show the problem beside its field, can be saved, and block play |
| U1 | Pass, judged by the agent | Screenshots at both sizes, in the program and in Chrome. A test checks that nothing is cut off, text is at least 15 pixels and buttons at least 43. This covers the player app. The editor was looked at only at 1280 by 800, and its window cannot be smaller than 1024 by 640 |
| U2, mouse | Pass, simulated | A whole battle in the program and in Chrome and Edge |
| U2, touch | Pass, simulated | The same. **Untested:** a real touch screen |
| U2, controller | Pass, simulated | The same. In the browsers, a pretend controller in the page. **Untested:** a real controller |
| U2, switching | Pass, simulated | One battle that changes device at every step |
| U3, Windows | Pass | Windows 11. All checks, and both exported programs start |
| U3, Linux | Pass, in WSL only | Ubuntu 26.04 in WSL 2. All checks, and both exported programs start and draw. **Untested:** Linux on its own hardware, and a battle played in a Linux window |
| U4 | Pass | `python prototypes/godot/check_browser.py` in Chrome 158 and Edge 159 on Windows. See below |
| U5 | Untested on an iPhone | Finalists only. See below for what was prepared |
| L1 | Pass | The skin changes twice in the middle of `FULL_win_from_start`. The log still matches, and the missing image is named and play continues |

No check failed at the end of the session.

Where the evidence is: `check.py` covers A1 to A8, E1 to E4, U1, U2 and L1. `check_browser.py` covers U4. The exported programs were checked with `--write-logs` and `tools/demo.py compare`.

## U4: in the browser

Each was run in Chrome and in Edge, without a visible window:

- The browser ran all 18 scripts, and every log matches.
- `FULL_win_from_start` was played by mouse at 1280 by 800, by touch at 844 by 390 with three times the pixels, by keyboard at 844 by 390, and by a pretend controller. Each downloaded log matches.
- The 15 other scripts that contain only legal moves were played by mouse, and match.
- All 14 broken packs were picked with Open pack, and the app named the right problem.

Not supported in the browser: the editor, which only needs to run on the desktop, and adding a skin, because a browser cannot give the app a folder of images. The three supplied skins work. Letters that the built-in font lacks, such as Japanese, show as boxes there.

## U5: prepared for an iPhone

| Part | State |
| --- | --- |
| Opening offline | Works in Chrome and Edge: after one visit the browser was closed, the server stopped, and the battle finished by touch |
| Keeping a battle after closing | Works there too. Every action is kept, and Continue battle returns to it |
| Installing on the home screen | The icon, name and full-screen settings are present. **Untested** |
| Safari, on any device | **Untested.** Nothing here ran in it |
| Save log, Open pack and a controller on an iPhone | **Untested** |
| Upright phone | Fits at 390 by 844 in Chrome. Not required |

To try it, the files in `out/web/` need a web address with HTTPS. Plain HTTP to a computer on the same network will not install for offline use. An iPhone may keep a home screen app's files apart from Safari's, so open the installed app once while connected, and wait for "Ready to play offline" on the first screen.

## Packages

Measured on 2026-12-13 on one Windows 11 computer. Linux ran on it in WSL 2, drawing without a graphics card, so its figures are only a guide.

| | Download | Unpacked | First start | Usual start | Memory |
| --- | --- | --- | --- | --- | --- |
| Editor, Windows | 37.4 MB | 104.8 MB | 1.0 s | 0.7 s | 179 MB |
| Player, Windows | 37.4 MB | 104.8 MB | 0.9 s | 0.6 s | 156 MB |
| Editor, Linux | 28.2 MB | 71.3 MB | 1.1 s | 0.5 s | 242 MB |
| Player, Linux | 28.2 MB | 71.3 MB | 0.4 s | 0.4 s | 225 MB |
| Player, Chrome | 9.6 MB | 38.3 MB | 1.3 to 2.3 s | 0.7 to 0.8 s | 209 to 274 MB |

- **Start** on the desktop is from launch until three frames are drawn and the program has closed, so it slightly overstates. "Usual" is the middle of five. In Chrome it is from opening the address until the first screen, with the server on the same computer. The second visit needs no download. The ranges are from two runs of two visits.
- **Memory** is physical memory after five seconds on the first screen. For Chrome it is the private memory of the page's own process, not the whole browser.
- Nearly all of each package is the engine. The project and its art are about 0.2 MB.
- The browser download assumes the host compresses files, as `serve.py` does.
