# Acceptance: Dart and Flutter

Checked on 2026-12-13 at the end of session 4. The list is in [the specification](../../milestone-0/specification.md#acceptance).

**No person, real touch screen, real controller or iPhone was involved.** Every run was automated. "Pass" means the automated evidence is complete. Where hardware or a person is still needed, the row says so.

| ID | Result | Evidence |
| --- | --- | --- |
| A1 | Pass | The script's setup is chosen in the player app and Seize wins. The saved log matches. |
| A2 | Pass | Standing there does not win, and the log matches. With Blade on the objective, the menu holds only Wait and Undo move. |
| A3 | Pass | The battle ends at the Captain's death, and the log matches. |
| A4 | Pass | Turn 8 can be played and ending it loses. The log matches. |
| A5 | Pass | With every enemy gone the battle goes on. The log matches. |
| A6 | Pass | The Lancer moves to 1,5 and attacks Blade. Each step is shown, and the log matches. |
| A7 | Pass for this prototype | Headless: 18 of 18 logs match, twice, on Windows and Linux, and as JavaScript in Chrome and Edge. Played through the interface: 16 of 18, in the editor's preview, the desktop player and the browser version. The other two need illegal commands, which the apps never offer. Comparing stacks is for the owner. |
| A8 | Pass by simulated input. **A person has not done it.** | Played from the start page, with the forecast opened and the move undone before each attack. The log matches on the desktop and in the browser. |
| E1 | Pass | Terrain, placing, moving, a property and the objective are each edited, undone and redone. |
| E2 | Pass | The file saved after editing, fighting, resetting and returning equals the one saved before. |
| E3 | Pass | Saved, closed and reopened with the same values, key order and non-Latin text. |
| E4 | Pass | All 14 files give their expected answer. The 7 that cannot open are refused. The other 7 show the problem at its field and on the map, save unchanged, and block play until fixed. |
| U1 | Pass by measurement and by inspecting pictures. **No person has tried it.** | At both sizes all text is inside the window and at least 12 pixels high, tiles are at least 40 pixels wide, and nothing needed is cut off. This covers the player app. The editor was checked at 1280 by 800 only. |
| U2, mouse | Pass | A whole battle by mouse alone, in real windows and browsers. |
| U2, touch | **Untested on hardware** | A whole battle by touch alone passes with simulated touches, including ones sent through Chrome and Edge. |
| U2, controller | **Untested on hardware** | A whole battle passes with a stand-in controller. Nothing has confirmed the button numbers on a real one. |
| U2, switching | Pass when simulated | All three take turns within one battle, with the same log. |
| U3, Windows | Pass | Both apps build, start and pass a tour of their real windows on Windows 11. |
| U3, Linux | Pass, with an exception | Both apps build, start and pass the same tours on Ubuntu 26.04 under WSL. **A Linux computer without Windows is untested**, and so are controllers there. |
| U4 | Pass | The reference battle opens in Chrome 158 and Edge 159. 18 of 18 logs match, as described in A7. The full battle gives the same log by mouse, touch, controller and all three in turn at both sizes. |
| U5 | **Untested. It needs an iPhone.** | Prepared only. See below. |
| L1 | Pass | The full battle gives the same log under the alternate and missing-image skins, on the desktop and in the browser. The missing image shows a placeholder and a message. |

Nothing on the list is known to fail.

## U5: what is prepared and what is not known

| | |
| --- | --- |
| Shown to work in Chrome and Edge | The app is stored on the first visit. With the server stopped and the browser closed and reopened, a battle left after 9 actions continues and ends with the expected log. |
| Shown once in WebKit | The same, in the desktop build of Safari's engine that Playwright supplies, posing as an iPhone. That is not Safari and not an iPhone. |
| Layout | Checked at the sizes left beside an iPhone's notch, upright and sideways. |
| Untested | Adding it to the home screen, the icon, touch, speed, memory, how long iOS keeps the save, where a saved log goes, opening a pack, and a gamepad. |
| Needed for the test | An address with HTTPS. Over plain HTTP from another computer, an iPhone neither stores the app nor offers gamepads. Nothing was published in this session. |

## Measurements

Windows 11 on the development computer, medians of five starts. Linux is the same computer under WSL, where drawing uses the processor, which adds memory.

| | Archive | Unpacked | Start | Private memory | With shared memory |
| --- | --- | --- | --- | --- | --- |
| Player, Windows | 12.6 MB | 29.7 MB | 340 ms | 199 MB | 115 MB |
| Editor, Windows | 12.8 MB | 30.0 MB | 381 ms | 204 MB | 120 MB |
| Player, Linux | 9.7 MB | 24.3 MB | 140 ms | 295 MB | 313 MB |
| Editor, Linux | 9.8 MB | 24.6 MB | 147 ms | 307 MB | 325 MB |
| Browser version, Chrome | None | 10.4 MB download, or 3.9 MB with gzip | 491 ms first, 299 ms once stored | 696 MB | 942 MB |

- Start is the time until the window shows its first frame, which can still be a loading sign. The files were already in the computer's cache.
- On Windows, private memory is what the app reserved and can exceed what is in use, which is the last column.
- The browser's memory is for all of Chrome with a battle open. Chrome with an empty page used 358 MB and 672 MB.
- The browser version was served from the same computer, so a real connection adds its download time. Most of the download is Flutter's drawing engine, at 7.3 MB or 2.9 MB with gzip.

## Repeat it

```
python prototypes/flutter/check.py --dart <path to dart>
python prototypes/flutter/browser.py build --dart <path to dart>
python prototypes/flutter/browser.py check --dart <path to dart>
python prototypes/flutter/package.py --measure --dart <path to dart>
```

The tours of the real windows are in the [README](README.md#tests).
