import assert from "node:assert/strict";
import {
  commit,
  findUnit,
  startBattle,
  type Action,
  type Battle,
  type Pack,
  type Script,
  type Tile,
} from "../../src/simulation/index.ts";
import type { AppUnderTest } from "./driver.ts";

/** One simulated way to use the app. Each uses nothing but its own device. */
export interface Hands {
  readonly tile: (tile: Tile) => Promise<void>;
  readonly button: (name: string) => Promise<void>;
  readonly back: () => Promise<void>;
  /** Skips what is being shown. */
  readonly skip: () => Promise<void>;
}

const dialogOf = ({ page }: AppUnderTest) => page.getByRole("dialog");

/** A button in the open dialog, or else in the panel. */
async function buttonBox(app: AppUnderTest, name: string) {
  const dialog = dialogOf(app);
  const area = (await dialog.count()) > 0 ? dialog : app.page.locator("body");
  const box = (await area.getByRole("button", { name, exact: true }).boundingBox())!;
  return { x: box.x + box.width / 2, y: box.y + box.height / 2 };
}

const stepBack = ({ page }: AppUnderTest) =>
  page.locator(".side footer button").innerText();

export function mouse(app: AppUnderTest): Hands {
  const click = ({ x, y }: { x: number; y: number }) => app.page.mouse.click(x, y);
  const button = async (name: string) => click(await buttonBox(app, name));
  return {
    tile: async (tile) => click(await app.point(tile)),
    button,
    back: async () => button(await stepBack(app)),
    skip: () => button("Skip"),
  };
}

/** Real touch events from the browser's own input system, but not a real screen. */
export async function touch(app: AppUnderTest): Promise<Hands> {
  const session = await app.page.context().newCDPSession(app.page);
  await session.send("Emulation.setTouchEmulationEnabled", { enabled: true });
  const tap = async (point: { x: number; y: number }) => {
    await session.send("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: [point] });
    await session.send("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] });
  };
  const button = async (name: string) => tap(await buttonBox(app, name));
  return {
    tile: async (tile) => tap(await app.point(tile)),
    button,
    back: async () => button(await stepBack(app)),
    skip: () => button("Skip"),
  };
}

export interface Controller extends Hands {
  readonly press: (button: number) => Promise<void>;
  readonly stick: (x: number, y: number, time: number) => Promise<void>;
}

/** Stands in for the browser's list of gamepads. No real controller is involved. */
export async function controller(app: AppUnderTest): Promise<Controller> {
  const { page } = app;
  const session = await page.context().newCDPSession(page);
  // Controllers are ignored while another window has the focus, as it may during a test.
  await session.send("Emulation.setFocusEmulationEnabled", { enabled: true });
  await page.evaluate(() => {
    const pad = {
      connected: true,
      buttons: Array.from({ length: 17 }, () => ({ pressed: false })),
      axes: [0, 0, 0, 0],
    };
    Object.assign(window, { pad });
    navigator.getGamepads = () => [null, pad as unknown as Gamepad];
  });
  const hold = (button: number | null, axes: number[], time: number) =>
    page.evaluate(
      async ([button, axes, time]) => {
        const { pad } = window as unknown as {
          pad: { buttons: { pressed: boolean }[]; axes: number[] };
        };
        const frames = async (count: number) => {
          for (let i = 0; i < count; i += 1) await new Promise(requestAnimationFrame);
        };
        if (button !== null) pad.buttons[button]!.pressed = true;
        pad.axes = axes;
        await frames(2);
        await new Promise((resolve) => setTimeout(resolve, time));
        if (button !== null) pad.buttons[button]!.pressed = false;
        pad.axes = [0, 0];
        await frames(3);
      },
      [button, axes, time] as const,
    );
  const press = (button: number) => hold(button, [0, 0], 0);
  const [A, B, MENU, UP, DOWN, LEFT, RIGHT] = [0, 1, 9, 12, 13, 14, 15] as const;

  /** The cursor, as the panel tells the player. */
  const cursor = async () => {
    const words = await page.locator(".decide > .ground").innerText();
    return /at (\d+),(\d+)/.exec(words)!.slice(1).map(Number) as unknown as Tile;
  };
  return {
    press,
    stick: (x, y, time) => hold(null, [x, y], time),
    back: () => press(B),
    skip: () => press(B),
    async tile(tile) {
      for (let i = 0; i < 40; i += 1) {
        const [across, down] = [tile[0] - (await cursor())[0], tile[1] - (await cursor())[1]];
        if (!across && !down) return press(A);
        await press(across > 0 ? RIGHT : across < 0 ? LEFT : down > 0 ? DOWN : UP);
      }
      assert.fail(`The cursor never reached ${tile.join()}`);
    },
    async button(name) {
      // Outside a menu, a controller ends the turn through the Menu button.
      if ((await page.locator("[data-scope]").count()) === 0) await press(MENU);
      for (let i = 0; i < 20; i += 1) {
        const at = await page.evaluate(() => (document.activeElement as HTMLElement).innerText);
        if (at === name) return press(A);
        await press(DOWN);
      }
      assert.fail(`The highlight never reached ${name}`);
    },
  };
}

/** Skips whatever is being shown, with the same hands, and waits for orders or a result. */
export async function settle(app: AppUnderTest, hands: Hands = mouse(app)): Promise<void> {
  const skip = app.button("Skip");
  if ((await skip.count()) > 0) await hands.skip();
  await skip.waitFor({ state: "detached" });
}

interface Options {
  /** Opens a forecast and cancels the move before each attack, as A8 asks. */
  readonly careful?: boolean;
  /** Leaves the enemy phase to play out at its own pace. */
  readonly watch?: boolean;
}

/** Plays one action as a person would, and returns the battle as it should now be. */
export async function playAction(
  app: AppUnderTest,
  hands: Hands,
  battle: Battle,
  action: Action,
  { careful = false, watch = false }: Options = {},
): Promise<Battle> {
  const { page } = app;
  const after = commit(battle, action);
  assert.equal(after.rejected, null);
  if (action.do === "end_phase") {
    await hands.button("End turn");
    const question = page.getByRole("dialog", { name: "End turn?" });
    const ready = battle.units.some((u) => u.hp > 0 && !u.acted && u.base.faction === "player");
    if (ready) {
      await question.waitFor();
      await hands.button("End turn");
    }
  } else {
    const from = findUnit(battle, action.unit)!.tile;
    const target = action.do === "attack" ? findUnit(battle, action.target!)! : null;
    const name = target ? "Attack" : action.do === "seize" ? "Seize" : "Wait";
    await hands.tile(from);
    await hands.tile(action.to);
    await app.button(name).waitFor();
    if (target) {
      if (careful) {
        await hands.button(name);
        await page.getByTestId("forecast").waitFor();
        await hands.back();
        await hands.back();
        await page.getByText("a blue tile to move").waitFor();
        await hands.tile(action.to);
        await app.button(name).waitFor();
      }
      await hands.button(name);
      await page.getByTestId("forecast").waitFor();
      const confirm = `Attack ${target.base.name}`;
      for (let i = 0; i < 5 && (await app.button(confirm).count()) === 0; i += 1)
        await hands.button("Next target");
      await hands.button(confirm);
    } else {
      await hands.button(name);
    }
  }
  if (watch) await app.button("Skip").waitFor({ state: "detached", timeout: 60_000 });
  else await settle(app, hands);
  return after.battle;
}

/** Plays a script's legal actions on the battle now open. */
export async function playScript(
  app: AppUnderTest,
  pack: Pack,
  script: Script,
  handsFor: (index: number) => Hands,
  options: Options & {
    readonly refused?: ReadonlySet<number>;
    /** The first action to play, when the app already shows the battle up to there. */
    readonly from?: number;
  } = {},
): Promise<Battle> {
  let battle = startBattle(pack, script.seed, script.setup);
  await settle(app, handsFor(0));
  const from = options.from ?? 0;
  for (const action of script.actions.slice(0, from)) battle = commit(battle, action).battle;
  for (const [i, action] of script.actions.entries())
    if (i >= from && !options.refused?.has(i))
      battle = await playAction(app, handsFor(i), battle, action, options);
  return battle;
}

/** Saves the log with a given button press, and returns what reached the disk. */
export async function savedLog(
  app: AppUnderTest,
  name: string,
  save: () => Promise<void> = () => mouse(app).button("Save log"),
): Promise<unknown> {
  return JSON.parse(await app.saving(name, save));
}
