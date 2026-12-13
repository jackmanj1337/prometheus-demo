/** What a person asks for with a controller or keyboard, whatever the hardware. */
export type Intent =
  | "up" | "down" | "left" | "right"
  | "confirm" | "back" | "next" | "previous" | "menu";

/** The parts of a browser gamepad this reads. */
export interface Pad {
  readonly buttons: readonly { readonly pressed: boolean }[];
  readonly axes: readonly number[];
}

/** Positions in the browser's standard layout. Names follow an Xbox controller. */
const BUTTONS: Readonly<Record<Intent, readonly number[]>> = {
  confirm: [0], // A
  back: [1], // B
  previous: [4], // LB
  next: [3, 5], // Y, RB
  menu: [9], // Menu
  up: [12],
  down: [13],
  left: [14],
  right: [15],
};
const STICK = { press: 0.6, release: 0.4 };
const REPEAT = { first: 350, then: 110 };
const DIRECTIONS: readonly Intent[] = ["up", "down", "left", "right"];

/** Turns repeated readings of every controller into single presses. Held directions repeat. */
export class PadReader {
  /** Each held intent, and when it next repeats. */
  #held = new Map<Intent, number>();

  read(pads: readonly Pad[], now: number): Intent[] {
    const down = (Object.keys(BUTTONS) as Intent[]).filter((intent) =>
      pads.some((pad) => this.#isDown(pad, intent)),
    );
    const presses: Intent[] = [];
    const held = new Map<Intent, number>();
    for (const intent of down) {
      const due = this.#held.get(intent);
      const fires = due === undefined || now >= due;
      if (fires) presses.push(intent);
      const wait = due === undefined ? REPEAT.first : REPEAT.then;
      const repeats = DIRECTIONS.includes(intent);
      held.set(intent, !repeats ? Infinity : fires ? now + wait : due);
    }
    this.#held = held;
    return presses;
  }

  #isDown(pad: Pad, intent: Intent): boolean {
    if (BUTTONS[intent].some((i) => pad.buttons[i]?.pressed)) return true;
    const [x = 0, y = 0] = pad.axes;
    const push = { up: -y, down: y, left: -x, right: x }[intent as string];
    if (push === undefined) return false;
    // A diagonal counts as its stronger side, so the cursor moves one tile at a time.
    const limit = this.#held.has(intent) ? STICK.release : STICK.press;
    const across = intent === "left" || intent === "right";
    const strongest = across ? Math.abs(x) > Math.abs(y) : Math.abs(y) >= Math.abs(x);
    return strongest && push > limit;
  }
}
