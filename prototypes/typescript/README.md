# TypeScript prototype

The battle rules, a headless runner, pack validation, a desktop editor, and a player app for the desktop and the browser.

| Read | For |
| --- | --- |
| [ACCEPTANCE.md](ACCEPTANCE.md) | What passes, what is untested, sizes and speeds |
| [SESSION_LOG.md](SESSION_LOG.md) | How it was built, defects found, and every guess about the specification |
| [DEPENDENCIES.md](DEPENDENCIES.md) | Every package, with its version and licence |

## Set up

1. Install [Node 26](https://nodejs.org) and Python 3.10 or newer. If Python is not on your path, set `PYTHON` to its full path.
2. In this folder, run `npm ci`.
3. Run `npm run check`. It should end with `Everything passed.`
4. Run `npm run player` or `npm run editor`. The first time, Electron downloads its own program, about 100 MB.

Commands are the same on Windows and Linux, and all run from this folder. Electron needs a desktop to open on. Most Linux desktops already have the libraries it uses.

## Commands

| Run | Purpose |
| --- | --- |
| `npm run editor` | Build and start the editor. Add `-- --pack <file>` to open a pack, or `-- --art <folder>` to use another art folder. |
| `npm run player` | Build and start the player app. Takes the same options, and `--size=844x390` for a phone-sized window. |
| `npm run web:build` | Build the browser player into `out/web` |
| `npm run web:serve` | Serve it at `http://localhost:8080/`, to this computer only. Add `-- --port <number>` to change the port. |
| `npm run package` | Make an editor and a player folder in `out/packages` that run without Node, for the system you are on |
| `node src/runner/main.ts <pack.json> <scripts.json> <output folder>` | Headless runner. Exits with 0 when every script ran. |
| `node src/validator/main.ts <pack.json>` | Check one pack and print its problems as JSON. Exits with 0 for none, 1 for some, 2 if the file cannot be read. |

| Test | What it covers |
| --- | --- |
| `npm run check` | Frozen files, types, the list of dependencies, rule tests, and every script run twice and compared with the expected logs. It takes a few seconds, so run it before each commit. |
| `npm test` | Only the tests of rules, packs, editing and play |
| `npm run test:interface` | Both desktop apps, with simulated mouse, touch, controller and keyboard. Windows open and close for over a minute. |
| `npm run web:test` | The browser player in an installed Chrome. Set `TEST_IN=msedge` for Edge, and `SHOW_BROWSER=1` to watch. |
| `npm run measure` | Size, startup and memory of whatever is in `out/packages` and `out/web` |

To test the packages instead of the development build, run `npm run package`, set `TEST_IN=package`, then run `node --test --test-concurrency=1 "tests/interface/*.test.ts"`. Screenshots from all of these go to `out/screenshots/`.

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

You can switch between these at any moment. Opening and saving files on the desktop uses the system's own window, which a controller cannot work.

A battle is kept after every action. If you leave it or close the app, Continue battle returns to it. Only the latest one is kept.

**For testers:** "Start from" offers each starting state in `action-scripts.json` and fills in its seed. "Open test starts" reads another file of the same form. Save log writes the shared log form.

### In a browser

Once the start screen says "Ready to play offline", the app starts without a connection. It can also be installed from the browser's own menu. Saving a log downloads a file.

To use it on a phone, put the files from `out/web` on any web server with an `https` address. They work in a subfolder. On an iPhone, open the address in Safari and choose Share, then Add to Home Screen. **No phone has been tested.** A new version is fetched in the background and used after the app has been fully closed.

`check.html`, beside the app, runs all 18 scripts in that browser and says how many logs match.

## Using the editor

- **Select and move:** click a unit to edit it, or drag it. Click a shared tile again to reach the next unit on it.
- **Paint:** drag across tiles. One stroke is one undo step. Escape cancels a stroke or drag.
- **Fields:** press Enter or click elsewhere to use a typed value.
- **Problems:** the list at the lower left shows everything that blocks play. Click one to go to the field that fixes it.
- **Shortcuts:** Ctrl+O, Ctrl+S, Ctrl+Shift+S, Ctrl+Z, and Ctrl+Y or Ctrl+Shift+Z.

Save writes over the file you opened. To try the files in `milestone-0/`, use Save as, because those are frozen.

To add a skin, put a `skin-<name>.json` file and its images in an art folder and pass that folder with `--art`.

**For testers:** "Start from" beside the seed offers the same starting states as the player app.

The editor cannot resize a map, change an ID, or add and remove terrain types, weapons, weapon relationships or factions.

## Finding your way round the code

| Folder | Contents |
| --- | --- |
| `src/simulation/` | The rules. Import from `index.ts`. |
| `src/pack/` | The pack format as data, and validation. The editor builds its fields from the same format. |
| `src/editing/` | Edits, undo and redo |
| `src/play/` | One battle in front of a person: cursor, menus, forecasts, playback of events, controller buttons, and keeping an unfinished battle |
| `src/skin/` | Reads skin files |
| `src/interface/` | React panels and the PixiJS board for both apps. `store.ts` and `playerStore.ts` hold each app's state. `BattleScreen.tsx` is the whole battle, which the editor preview also uses. |
| `src/desktop/` | Electron window, file dialogs and safe saving. `host.ts` lists everything the interface may ask for. |
| `src/browser/` | The browser's version of those calls, the offline worker, the rules check page, and icons |
| `src/runner/`, `src/validator/` | The two headless commands |
| `tests/` | Rule tests. `tests/interface/` drives the real apps: `driver.ts` starts one, and `hands.ts` plays with each device. |
| `scripts/` | The commands above |
| `out/` | Everything built. It is not committed and can be deleted. |

The first five have no access to files, a screen or a browser, and `npm run check` fails if they use one.

A battle is plain data that never changes. `commit(battle, action)` returns a new battle, the reason for any refusal, and the new events. Ending a phase also plays the AI phases that follow. `planExchange` gives the forecast, and the battle carries out that same list. A pack is never modified either, so undo keeps earlier packs, and a preview cannot change the one being edited.

Every device ends in the same few functions in `src/play/play.ts`, so none can do something another cannot. What the player sees after an order is made from the new log events, so it cannot differ from the saved log.

A kept battle is only its pack, seed, start and the person's orders. Continuing it plays them again.

Node runs the headless TypeScript directly. Only the apps need a build.

### Where to change something

| To change | Look in |
| --- | --- |
| A battle rule | `src/simulation/`: `combat.ts` for hits and damage, `map.ts` for movement, `enemy.ts` for the AI, `battle.ts` for phases and objectives |
| A pack field | `src/pack/format.ts` for its type and limits, `src/simulation/types.ts` for its use, and `src/interface/Inspector.tsx` if it needs its own editing |
| A check that blocks play | `playProblems` in `src/pack/validate.ts` |
| What an event says or how long it shows | `src/play/words.ts` and `src/play/playback.ts` |
| How the map is drawn | `src/interface/board.ts` |
| How the battle screen is laid out | `src/interface/BattleScreen.tsx` and `battle.css` |
| Buttons and keys | `src/play/controller.ts` for controllers, `src/interface/devices.ts` for keys |

## Packages

[DEPENDENCIES.md](DEPENDENCIES.md) lists every version and licence. After changing a package, run `npm run dependencies`, or `npm run check` will fail.

| Package | Use |
| --- | --- |
| `@noble/hashes` | SHA-256 for the dice. The browser's own version only works asynchronously. |
| `react`, `react-dom` | Panels and buttons |
| `pixi.js` | Draws the board |
| `electron` | Desktop window |
| `@electron/packager` | Makes the desktop packages |
| `vite`, `@vitejs/plugin-react` | Build the apps |
| `playwright-core` | Drives the apps in tests. It uses Electron and the browsers already installed. |
| `typescript`, `@types/*` | Type checks only |

The browser icons come from the shared art, which is CC0. `node scripts/icons.ts` draws them again. Credits are in [the art sources](../../milestone-0/art/SOURCES.md), which also travel with each app.
