import { useEffect, useEffectEvent, useSyncExternalStore } from "react";
import { PadReader, type Intent } from "../play/controller.ts";

/** What the person last used. It only changes wording and highlights, never what is possible. */
export type Device = "mouse" | "touch" | "controller" | "keyboard";

let device: Device = matchMedia("(pointer: coarse)").matches ? "touch" : "mouse";
const listeners = new Set<() => void>();
/** The screen now in front. One reader outlives every screen, so a held button acts once. */
let receiver: ((intent: Intent) => void) | null = null;
const reader = new PadReader();

function use(next: Device): void {
  if (device === next) return;
  device = next;
  document.documentElement.dataset["device"] = next;
  for (const listener of listeners) listener();
}

const KEYS: Readonly<Record<string, Intent>> = {
  ArrowUp: "up",
  ArrowDown: "down",
  ArrowLeft: "left",
  ArrowRight: "right",
  Enter: "confirm",
  " ": "confirm",
  Escape: "back",
  Backspace: "back",
  n: "next",
  m: "menu",
};

function pressKey(event: KeyboardEvent): void {
  const intent = event.ctrlKey || event.metaKey || event.altKey ? undefined : KEYS[event.key];
  if (!intent || !receiver) return;
  const target = event.target as HTMLElement;
  // Fields keep their own keys, and a focused button already answers Enter and Space.
  if (target.matches("input, select") && event.key !== "Escape") return;
  if (target.matches("button") && intent === "confirm") return;
  event.preventDefault();
  use("keyboard");
  receiver(intent);
}

/** Where the mouse was. Browsers also report a move when the page changes under a still mouse. */
let mouse = { x: -1, y: -1 };

function notePointer(event: PointerEvent): void {
  if (event.pointerType === "touch" || event.pointerType === "pen") return use("touch");
  const moved = event.screenX !== mouse.x || event.screenY !== mouse.y;
  mouse = { x: event.screenX, y: event.screenY };
  if (moved || event.type === "pointerdown") use("mouse");
}

function readPads(now: number): void {
  requestAnimationFrame(readPads);
  // Some browsers have no controller support, or offer it only at a secure address.
  const all = (navigator as Partial<Navigator>).getGamepads?.() ?? [];
  const pads = all.filter((pad) => pad !== null && pad.connected);
  const intents = reader.read(pads as Gamepad[], now);
  // A press meant for another window is read, so that it is not a new press later, but ignored.
  if (!document.hasFocus()) return;
  for (const intent of intents) {
    use("controller");
    receiver?.(intent);
  }
}

let started = false;
function start(): void {
  if (started) return;
  started = true;
  document.documentElement.dataset["device"] = device;
  window.addEventListener("keydown", pressKey);
  window.addEventListener("pointerdown", notePointer, true);
  window.addEventListener("pointermove", notePointer, true);
  requestAnimationFrame(readPads);
}

export const currentDevice = (): Device => device;

export const useDevice = (): Device =>
  useSyncExternalStore(
    (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    () => device,
  );

/** A controller moves through the newest `data-scope` on the page: a menu, or a dialog over it. */
const scope = () => [...document.querySelectorAll<HTMLElement>("[data-scope]")].at(-1);

const choicesIn = (area: HTMLElement) => [
  ...area.querySelectorAll<HTMLElement>("button:enabled, input:enabled, select:enabled"),
];

/** Puts the highlight on a menu's first choice, unless it is already inside. True if it moved. */
function settleFocus(): boolean {
  const area = scope();
  if (!area || area.contains(document.activeElement)) return false;
  (area.querySelector<HTMLElement>("[data-first]:enabled") ?? choicesIn(area)[0])?.focus();
  return true;
}

/** Changes a field the way its own arrow keys would. */
function adjust(field: Element | null, by: number): boolean {
  if (field instanceof HTMLInputElement && field.type === "number") {
    field.stepUp(by);
    field.dispatchEvent(new Event("input", { bubbles: true }));
    return true;
  }
  if (field instanceof HTMLSelectElement) {
    const index = field.selectedIndex + Math.sign(by);
    if (index >= 0 && index < field.options.length) {
      field.selectedIndex = index;
      field.dispatchEvent(new Event("change", { bubbles: true }));
    }
    return true;
  }
  return false;
}

function moveThroughMenu(intent: Intent): void {
  const area = scope();
  // The first press only shows where the highlight is.
  if (!area || settleFocus()) return;
  const now = document.activeElement as HTMLElement;
  const sideways = { left: -1, right: 1, previous: -100, next: 100 }[intent as string];
  if (sideways !== undefined && adjust(now, sideways)) return;
  const choices = choicesIn(area);
  const move = (by: number) =>
    choices[(choices.indexOf(now) + by + choices.length) % choices.length]?.focus();
  if (intent === "confirm") now.click();
  if (intent === "up" || intent === "left") move(-1);
  if (intent === "down" || intent === "right") move(1);
}

/**
 * Sends controller and keyboard presses to a screen. What the screen does not
 * take, by returning false, moves through its open menu instead.
 */
export function useIntents(take: (intent: Intent) => boolean): void {
  const current = useDevice();
  const receive = useEffectEvent((intent: Intent) => {
    if (!take(intent)) moveThroughMenu(intent);
  });
  useEffect(() => {
    start();
    const own = (intent: Intent) => receive(intent);
    receiver = own;
    return () => {
      if (receiver === own) receiver = null;
    };
  }, []);
  // After each change, so a menu that just opened has its first choice ready.
  useEffect(() => {
    if (current === "controller" || current === "keyboard") settleFocus();
  });
}
