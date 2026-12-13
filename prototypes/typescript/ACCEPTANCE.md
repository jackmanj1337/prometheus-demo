# Acceptance record

Checked on 2026-12-13, at the end of session 4. The checks are defined in [the specification](../../milestone-0/specification.md).

**Every item from A1 to L1 passes except that real touch screens, real controllers and a native Linux desktop are untested.** All input was simulated: the tests send real mouse, touch and key events to the running app, and the controller is a stand-in for the browser's list of gamepads. No person has played it for this record.

## Where it was tested

| Name below | What ran |
| --- | --- |
| Windows | Packaged editor and player, Windows 11, Electron 45.7.0 |
| Linux | Packaged editor and player, Ubuntu 26.04 under WSL 2, from a fresh clone |
| Browsers | Browser player in installed Chrome 158 and Edge 159 on Windows, with windows visible |

| Command | Result |
| --- | --- |
| `npm run check` | 89 of 89 tests and 18 of 18 logs, on Windows. An earlier commit also passed on Linux. |
| `TEST_IN=package`, interface tests | 24 of 24 on Windows and on Linux |
| `npm run web:test` | 18 of 18 in Chrome and in Edge |

## Results

Test names are in `tests/interface/player.test.ts` unless another file is named.

| ID | Result | Evidence |
| --- | --- | --- |
| A1 | Pass | "A1 to A7": the Captain is given Seize by clicking, and wins. Windows, Linux, browsers. |
| A2 | Pass | "A2": with Blade on the objective the menu holds only Wait, and standing there ends nothing. Windows, Linux, browsers. |
| A3 | Pass | "A1 to A7", script `A3_protected_unit_falls`. Windows, Linux, browsers. |
| A4 | Pass | "A1 to A7", script `A4_turn_limit`, from its turn 8 start. Windows, Linux, browsers. |
| A5 | Pass | "A1 to A7", script `A5_no_automatic_rout`. Windows, Linux, browsers. |
| A6 | Pass | "A6": at normal speed the Lancer is announced, moves to (1,5) and attacks Blade. Windows, Linux, browsers. |
| A7 | Pass, with a note | All 18 scripts match in the headless runner, twice with the same bytes, and in the browsers' own engines on the check page. All 18 were also played by clicking in the player app and in the editor preview ("A7" in `editor.test.ts`). **Note:** the menus never offer the refused actions in `A2_ineligible_rejected` and `R8_rejections`, so logs saved from the apps have an empty `rejected` list for those two. Agreement with other stacks is for the owner to compare. |
| A8 | Pass, simulated | "A7, A8, U2": a forecast is opened and the move undone before each attack, and the saved log matches. Windows, Linux, browsers. **No person has done this by hand.** |
| E1 | Pass | `editor.test.ts`, "E1". Windows, Linux. |
| E2 | Pass | `editor.test.ts`, "E2": the files saved before launch and after return are identical. Windows, Linux. |
| E3 | Pass | `editor.test.ts`, "E3", with the program closed in between. Windows, Linux. |
| E4 | Pass | `editor.test.ts`, "E4", and `tests/pack.test.ts`: all 14 files. Windows, Linux. |
| U1 | Pass | "U1" at both sizes looks for anything cut off or under 12 pixels. Screenshots from Edge and desktop were also inspected. Windows, Linux, browsers. |
| U2 | Pass, simulated | Whole battles with mouse, touch and controller alone, and one that changes device after every action. **Untested:** a real touch screen and a real controller. |
| U3 | Pass on Windows; Linux with an exception | Packages ran and passed on both. **Exception:** Linux was WSL only, so a native Linux desktop is untested. |
| U4 | Pass | `web.test.ts`, "A7, U4", and all of `player.test.ts` in Chrome and Edge |
| U5 | **Untested on a device** | Not required until finalists are chosen. See below. |
| L1 | Pass | "L1": both other skins are chosen during a battle, the colours change, and the log is the same. Windows, Linux, browsers. |

## Ready for an iPhone, as far as a computer can show

| Simulated, and passed | Untested |
| --- | --- |
| Chrome and Edge report no reason the app cannot be installed | Adding it to a real home screen |
| With the server stopped, the app reloads, and a battle is played to the end by touch | Offline play on an iPhone |
| A battle stopped halfway continues after the browser closes, and its final log matches | Whether iOS keeps it, and for how long |
| At an iPhone 14's size, both ways up, nothing is under its camera or home bar | Real screens, fingers and gamepads |
| Once only: Playwright's WebKit 27.2 on Windows matched all 18 logs on the check page, and won `FULL_win_from_start` by touch with the expected log | Safari itself. This WebKit shares its engine but is not Safari. |
| | Saving a log through the iPhone's share sheet. This code has never run. |

An iPhone needs the files on an `https` address. Nothing has been published.

## Size, startup and memory

Made by `npm run measure` on one computer. Startup is the middle of five runs, from starting the program to its first content. Files were already in the system's memory, so the first start after switching on will be slower. Memory was read once, five seconds after opening the map.

| | Folder | As `.tar.gz` | Startup | Memory of its own | Counting shared memory in every process |
| --- | --- | --- | --- | --- | --- |
| Editor, Windows | 325 MB | 146 MB | 0.39 s | 336 MB | 412 MB |
| Player, Windows | 325 MB | 146 MB | 0.39 s | 318 MB | 415 MB |
| Editor, Linux | 280 MB | 122 MB | 0.17 s | 263 MB | 595 MB |
| Player, Linux | 280 MB | 122 MB | 0.22 s | 267 MB | 603 MB |

Nearly all of this is Electron. The prototype's own part is 1.02 MB. "Of its own" is counted differently on each system (reserved memory on Windows, memory in use on Linux), so compare it only within a system.

**Browser player:** 0.32 MB to download when the server compresses files, or 0.98 MB as stored. That includes everything kept for offline play. `npm run web:serve` does not compress. Starting Chrome and the app together took 0.60 s, and Chrome then used 624 MB of its own, or 683 MB counting shared memory.

## Unfinished

- A controller cannot open or save files in the desktop apps, because the system's own window does that. Browsers open a file only after a click, tap or key.
- The tests replace the desktop's own file windows with fixed answers, so those windows are untested.
- Only one unfinished battle is kept. Acting in a new battle replaces it without asking.
- Leaving a finished battle without saving its log loses the log.
- Pressing Skip just as the display ends lands on End turn, which takes its place. It asks first while any unit can act.
- The packages are unsigned, so Windows may warn about them. There is no installer, and no macOS package.
- The editor has no browser version. The specification asks for one only of the player app.
- Screen readers are untested.
