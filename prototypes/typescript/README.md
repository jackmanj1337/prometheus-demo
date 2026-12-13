# TypeScript prototype

The battle rules and a headless runner. There is no editor, player app or full pack validation yet. Progress is in [SESSION_LOG.md](SESSION_LOG.md).

You need Node 26 and Python 3.10 or newer. Run everything from this folder, with the same commands on Windows and Linux.

| Command | Purpose |
| --- | --- |
| `npm ci` | Install the packages. Run this once. |
| `npm run check` | Check the frozen files, types and tests, run every script twice, and compare the logs with the expected ones |
| `npm test` | Tests only |
| `node src/runner/main.ts <pack.json> <scripts.json> <output folder>` | Headless runner. Exits with 0 when every script ran. |

If Python is not on your path, set `PYTHON` to its full path before `npm run check`.

## Layout

| Folder | Contents |
| --- | --- |
| `src/simulation/` | The rules. Import from `index.ts`. Its own `tsconfig.json` has no Node or browser types, so using files or a screen here fails the check. |
| `src/runner/` | Reads and writes files, and checks the shape of action scripts |
| `tests/`, `scripts/` | Tests, and the `check` command |

A battle is plain data that never changes. `commit(battle, action)` returns a new battle, the reason for any refusal, and the new events. Ending a phase also plays the AI phases that follow. `planExchange` gives the forecast, and the battle carries out that same list.

Node runs the TypeScript files directly, so there is no build step yet.

## Packages

| Package | Licence | Use |
| --- | --- | --- |
| `@noble/hashes` | MIT | SHA-256 for the dice. The browser's own version only works asynchronously. |
| `typescript` | Apache 2.0 | Type checks only |
| `@types/node` | MIT | Type checks only |
