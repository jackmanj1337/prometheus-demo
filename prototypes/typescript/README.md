# TypeScript prototype

The battle rules, a headless runner, pack validation, a desktop editor and a desktop player app. There is no browser build yet. Progress is in [SESSION_LOG.md](SESSION_LOG.md).

You need Node 26 and Python 3.10 or newer. Run everything from this folder, with the same commands on Windows and Linux.

| Command | Purpose |
| --- | --- |
| `npm ci` | Install the packages. Run this once. |
| `npm run editor` | Build and start the editor. Add `-- --pack <file>` to open a pack, or `-- --art <folder>` to use another art folder. |
| `npm run player` | Build and start the player app. Takes the same options, and `--size=844x390` for a phone-sized window. |
| `npm run check` | Check the frozen files, types and tests, run every script twice, and compare the logs with the expected ones |
| `npm run test:interface` | Build both apps and test them with simulated mouse, touch, controller and keyboard input. Windows will open and close. Screenshots go to `out/screenshots/`. |
| `npm test` | Rule, pack, editing and play tests only |
| `node src/validator/main.ts <pack.json>` | Check one pack and print its problems as JSON. Exits with 0 for none, 1 for some, 2 if the file cannot be read. |
| `node src/runner/main.ts <pack.json> <scripts.json> <output folder>` | Headless runner. Exits with 0 when every script ran. |

If Python is not on your path, set `PYTHON` to its full path before `npm run check`. Electron downloads its own program, about 100 MB, the first time it runs.

## Playing

The app opens on the reference battle. Choose a seed and skin, or open another pack, then press Play.

1. Choose one of your units, then a blue tile. Choose its own tile to stay put.
2. Choose Attack, Seize or Wait. Only legal actions appear. Attack opens a forecast before anything is decided.
3. Until you confirm, Back or Cancel move returns the unit to where it was.
4. End the turn, and watch the enemies act. Skip jumps to the end.

| | Mouse or touch | Controller | Keyboard |
| --- | --- | --- | --- |
| Choose | Click or tap | A | Enter |
| Move the cursor or highlight | | D-pad or left stick | Arrows |
| Back, or skip | The button at the lower right | B | Escape |
| Next unit or target | | Y, RB or LB | N |
| Menu: end turn, speed, skin, seed, save log | Menu button | Menu button | M |

You can switch between these at any moment. Opening and saving files uses the system's own window, which a controller cannot work.

**For testers:** "Start from" offers each starting state in `action-scripts.json` and fills in its seed. "Open test starts" reads another file of the same form. Save log writes the shared log form.

## Using the editor

- **Select and move:** click a unit to edit it, or drag it. Click a shared tile again to reach the next unit on it.
- **Paint:** drag across tiles. One stroke is one undo step. Escape cancels a stroke or drag.
- **Fields:** press Enter or click elsewhere to use a typed value.
- **Problems:** the list at the lower left shows everything that blocks play. Click one to go to the field that fixes it.
- **Shortcuts:** Ctrl+O, Ctrl+S, Ctrl+Shift+S, Ctrl+Z, and Ctrl+Y or Ctrl+Shift+Z.

Save writes over the file you opened. To try the files in `milestone-0/`, use Save as, because those are frozen.

To add a skin, put a `skin-<name>.json` file and its images in an art folder and pass that folder with `--art`.

The editor cannot resize a map, change an ID, or add and remove terrain types, weapons, weapon relationships or factions.

## Layout

| Folder | Contents |
| --- | --- |
| `src/simulation/` | The rules. Import from `index.ts`. |
| `src/pack/` | The pack format as data, and validation. The editor builds its fields from the same format. |
| `src/editing/` | Edits, undo and redo |
| `src/play/` | One battle in front of a person: cursor, menus, forecasts, playback of events, and controller buttons |
| `src/skin/` | Reads skin files |
| `src/interface/` | React panels and the PixiJS board for both apps. `store.ts` and `playerStore.ts` hold each app's state. `BattleScreen.tsx` is the whole battle, which the editor preview also uses. |
| `src/desktop/` | Electron window, file dialogs and safe saving |
| `src/runner/`, `src/validator/` | The two headless commands |
| `tests/`, `scripts/` | Tests, and the `check` and `build` commands |

The first five have no access to files, a screen or a browser, and `npm run check` fails if they use one.

A battle is plain data that never changes. `commit(battle, action)` returns a new battle, the reason for any refusal, and the new events. Ending a phase also plays the AI phases that follow. `planExchange` gives the forecast, and the battle carries out that same list. A pack is never modified either, so undo keeps earlier packs, and a preview cannot change the one being edited.

Every device ends in the same few functions in `src/play/play.ts`, so none can do something another cannot. What the player sees after an order is made from the new log events, so it cannot differ from the saved log.

Node runs the headless TypeScript directly. Only the two apps need a build.

## Packages

| Package | Licence | Use |
| --- | --- | --- |
| `@noble/hashes` | MIT | SHA-256 for the dice. The browser's own version only works asynchronously. |
| `react`, `react-dom` | MIT | Panels and buttons |
| `pixi.js` | MIT | Draws the board |
| `electron` | MIT | Desktop window |
| `vite`, `@vitejs/plugin-react` | MIT | Build the two apps |
| `playwright-core` | Apache 2.0 | Drives the apps in tests. No browser is downloaded. |
| `typescript` | Apache 2.0 | Type checks only |
| `@types/node`, `@types/react`, `@types/react-dom` | MIT | Type checks only |
