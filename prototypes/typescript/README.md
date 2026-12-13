# TypeScript prototype

The battle rules, a headless runner, pack validation and a desktop editor with a battle preview. There is no player app or browser build yet. Progress is in [SESSION_LOG.md](SESSION_LOG.md).

You need Node 26 and Python 3.10 or newer. Run everything from this folder, with the same commands on Windows and Linux.

| Command | Purpose |
| --- | --- |
| `npm ci` | Install the packages. Run this once. |
| `npm run editor` | Build and start the editor. Add `-- --pack <file>` to open a pack, or `-- --art <folder>` to use another art folder. |
| `npm run check` | Check the frozen files, types and tests, run every script twice, and compare the logs with the expected ones |
| `npm run test:interface` | Build the editor and test it with real clicks. Windows will open and close. Screenshots go to `out/screenshots/`. |
| `npm test` | Rule, pack and editing tests only |
| `node src/validator/main.ts <pack.json>` | Check one pack and print its problems as JSON. Exits with 0 for none, 1 for some, 2 if the file cannot be read. |
| `node src/runner/main.ts <pack.json> <scripts.json> <output folder>` | Headless runner. Exits with 0 when every script ran. |

If Python is not on your path, set `PYTHON` to its full path before `npm run check`. Electron downloads its own program, about 100 MB, the first time it runs.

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
| `src/play/` | What a person may do with a unit, for menus and highlights |
| `src/skin/` | Reads skin files |
| `src/interface/` | React panels and the PixiJS board. `store.ts` holds the editor's state and commands. |
| `src/desktop/` | Electron window, file dialogs and safe saving |
| `src/runner/`, `src/validator/` | The two headless commands |
| `tests/`, `scripts/` | Tests, and the `check` and `build` commands |

The first five have no access to files, a screen or a browser, and `npm run check` fails if they use one.

A battle is plain data that never changes. `commit(battle, action)` returns a new battle, the reason for any refusal, and the new events. Ending a phase also plays the AI phases that follow. `planExchange` gives the forecast, and the battle carries out that same list. A pack is never modified either, so undo keeps earlier packs, and a preview cannot change the one being edited.

Node runs the headless TypeScript directly. Only the editor needs a build.

## Packages

| Package | Licence | Use |
| --- | --- | --- |
| `@noble/hashes` | MIT | SHA-256 for the dice. The browser's own version only works asynchronously. |
| `react`, `react-dom` | MIT | Panels and buttons |
| `pixi.js` | MIT | Draws the board |
| `electron` | MIT | Desktop window |
| `vite`, `@vitejs/plugin-react` | MIT | Build the editor |
| `playwright-core` | Apache 2.0 | Drives the editor in tests. No browser is downloaded. |
| `typescript` | Apache 2.0 | Type checks only |
| `@types/node`, `@types/react`, `@types/react-dom` | MIT | Type checks only |
