import { useEffect, useMemo, useState, type ReactNode } from "react";
import type { Intent } from "../play/controller.ts";
import {
  advance,
  back,
  choose,
  confirmAttack,
  cycle,
  endTurn,
  factionShown,
  forecastOf,
  moveCursor,
  optionsOf,
  ordersOf,
  ownAlliance,
  pointAt,
  press,
  readyUnits,
  skip,
  startPlay,
  viewOf,
  type Play,
} from "../play/play.ts";
import { describe, goals, outcomeFor, wordFor } from "../play/words.ts";
import {
  findUnit,
  livingUnits,
  sameTile,
  toBattleLog,
  type Battle,
  type BattleResult,
  type Pack,
  type Setup,
  type Tile,
} from "../simulation/index.ts";
import { parseSeed } from "./appStore.ts";
import type { Art } from "./art.ts";
import { BoardView } from "./BoardView.tsx";
import { ForecastTable, Ground, Team, UnitCard } from "./cards.tsx";
import { SeedField } from "./common.tsx";
import { currentDevice, useDevice, useIntents, type Device } from "./devices.ts";

interface Props {
  readonly pack: Pack;
  readonly art: Art;
  readonly seed: number;
  readonly setup?: Setup | undefined;
  readonly onSaveLog: (name: string, text: string) => void;
  /** Continues a kept battle instead of starting one. */
  readonly from?: Play | undefined;
  /** Told about every committed change. */
  readonly onBattle?: (battle: Battle) => void;
  readonly onLeave: (finished: boolean) => void;
  readonly leaveLabel: string;
  /** Anything else the app wants in the menu. */
  readonly children?: ReactNode;
}

const SPEEDS = { slow: 1.7, normal: 1, fast: 0.35 } as const;
type Speed = keyof typeof SPEEDS;

const STEPS: Partial<Record<Intent, Tile>> = {
  up: [0, -1],
  down: [0, 1],
  left: [-1, 0],
  right: [1, 0],
};
const PICK: Readonly<Record<Device, string>> = {
  mouse: "Click",
  touch: "Tap",
  controller: "Press A on",
  keyboard: "Press Enter on",
};
const KEYS_HELP: Partial<Record<Device, string>> = {
  controller: "A choose · B back · Y next unit · Menu options",
  keyboard: "Arrows move · Enter choose · Esc back · N next unit · M menu",
};
const STEP_BACK = { move: "Cancel", orders: "Cancel move", forecast: "Back" } as const;

/** One battle, from first phase to result. The player app and the editor preview both use it. */
export function BattleScreen(props: Props) {
  const { pack, art, setup, onSaveLog, onBattle, leaveLabel, children } = props;
  const [play, setPlay] = useState(() => props.from ?? startPlay(pack, props.seed, setup));
  const [dialog, setDialog] = useState<"menu" | "end" | null>(null);
  const [speed, setSpeed] = useState<Speed>("normal");
  const [seedText, setSeedText] = useState(String(props.seed));
  const device = useDevice();

  const { battle, stage } = play;
  const [frame] = play.frames;
  const result = frame ? null : battle.result;
  const ready = readyUnits(battle).length;
  const seed = parseSeed(seedText);

  useEffect(() => {
    if (!frame || dialog) return;
    const timer = setTimeout(() => setPlay(advance), frame.time * SPEEDS[speed]);
    return () => clearTimeout(timer);
  }, [frame, dialog, speed]);

  useEffect(() => onBattle?.(battle), [battle]);
  const onLeave = () => props.onLeave(battle.result !== null);

  function requestEnd(): void {
    if (ready > 0) return setDialog("end");
    confirmEnd();
  }
  function confirmEnd(): void {
    setDialog(null);
    setPlay(endTurn);
  }
  function restart(): void {
    if (seed === null) return;
    setPlay(startPlay(pack, seed, setup));
    setSeedText(String(seed));
    setDialog(null);
  }
  function saveLog(): void {
    const text = `${JSON.stringify(toBattleLog(battle), null, 1)}\n`;
    onSaveLog(`${pack.id}-seed-${battle.seed}.json`, text);
  }

  useIntents((intent) => {
    if (dialog) {
      if (intent !== "back" && intent !== "menu") return false;
      setDialog(null);
      return true;
    }
    if (intent === "menu") {
      setDialog("menu");
      return true;
    }
    if (frame) {
      if (intent === "confirm") setPlay((p) => press(p, p.cursor));
      if (intent === "back") setPlay(skip);
      return true;
    }
    if (battle.result) return false;
    if (intent === "back") {
      setPlay(back);
      return true;
    }
    if (stage.kind === "orders") return false;
    const step = STEPS[intent];
    const by = intent === "next" ? 1 : intent === "previous" ? -1 : null;
    if (stage.kind === "forecast") {
      const turn = by ?? (intent === "right" ? 1 : intent === "left" ? -1 : null);
      if (!turn) return false;
      setPlay((p) => cycle(p, turn));
      return true;
    }
    // The cursor has the keys now, not a button that was clicked earlier.
    (document.activeElement as HTMLElement | null)?.blur();
    if (step) setPlay((p) => moveCursor(p, step));
    if (by) setPlay((p) => cycle(p, by));
    if (intent === "confirm") setPlay((p) => press(p, p.cursor));
    return true;
  });

  const scene = useMemo(() => ({ ...viewOf(play), mode: "play" as const }), [play]);
  const usesCursor = device === "controller" || device === "keyboard";
  const follow = frame
    ? (frame.effect?.tile ?? frame.acting)
    : usesCursor && !battle.result
      ? play.cursor
      : null;

  return (
    <div className="battle">
      <div className="battle-main" inert={dialog !== null}>
        <div className="board-area">
          <BoardView
            scene={scene}
            art={art}
            description={`Battle map of ${pack.name}`}
            onTap={(tile) => setPlay((p) => press(p, tile))}
            onHover={(tile) => {
              if (tile && currentDevice() === "mouse") setPlay((p) => pointAt(p, tile));
            }}
            follow={follow}
            effect={frame?.effect ? { ...frame.effect, key: String(frame.logged) } : null}
          />
          {frame?.banner && (
            <p key={frame.logged} className="banner" data-testid="banner">
              {frame.banner}
            </p>
          )}
        </div>
        <aside className="side">
          <header>
            <div>
              <h2 data-testid="turn">
                {result ? "Battle over" : turnText(pack, frame?.turn ?? battle.turn)}
              </h2>
              {!result && <Team art={art} faction={factionShown(play)} suffix=" phase" />}
            </div>
            <button onClick={() => setDialog("menu")}>Menu</button>
          </header>
          <section className="decide">
            {result ? (
              <Result pack={pack} result={result}>
                <button data-first onClick={saveLog}>
                  Save log
                </button>
                <button onClick={restart} disabled={seed === null}>
                  Play again
                </button>
                <button onClick={onLeave}>{leaveLabel}</button>
              </Result>
            ) : frame ? (
              <p className="caption" role="status" data-testid="caption">
                {frame.caption}
              </p>
            ) : (
              <Decision play={play} art={art} device={device} ready={ready} setPlay={setPlay} />
            )}
          </section>
          <section className="history">
            <h3>What happened, latest first</h3>
            <History play={play} />
          </section>
          <footer>
            {!result && KEYS_HELP[device] && <p className="keys">{KEYS_HELP[device]}</p>}
            {frame ? (
              <button onClick={() => setPlay(skip)}>Skip</button>
            ) : result ? null : stage.kind === "map" ? (
              <button className={ready === 0 ? "primary" : ""} onClick={requestEnd}>
                End turn
              </button>
            ) : (
              <button onClick={() => setPlay(back)}>{STEP_BACK[stage.kind]}</button>
            )}
          </footer>
        </aside>
      </div>

      {dialog === "end" && (
        <Dialog title="End turn?" onClose={() => setDialog(null)}>
          <p>
            {ready} {ready === 1 ? "unit" : "units"} can still act.
          </p>
          <div className="choices" data-scope>
            <button data-first className="primary" onClick={confirmEnd}>
              End turn
            </button>
            <button onClick={() => setDialog(null)}>Keep playing</button>
          </div>
        </Dialog>
      )}
      {dialog === "menu" && (
        <Dialog title="Menu" wide onClose={() => setDialog(null)}>
          <div className="menu">
            <div className="choices" data-scope>
              <div className="row">
                <button data-first onClick={() => setDialog(null)}>
                  Resume
                </button>
                <button
                  disabled={battle.result !== null || frame !== undefined || stage.kind !== "map"}
                  onClick={requestEnd}
                >
                  End turn
                </button>
              </div>
              <button onClick={saveLog}>Save log</button>
              <label>
                Speed{" "}
                <select value={speed} onChange={(e) => setSpeed(e.target.value as Speed)}>
                  {Object.keys(SPEEDS).map((name) => (
                    <option key={name} value={name}>
                      {wordFor(name)}
                    </option>
                  ))}
                </select>
              </label>
              {children}
              <div className="row">
                <SeedField value={seedText} onChange={setSeedText} />
                <button disabled={seed === null} onClick={restart}>
                  Restart battle
                </button>
              </div>
              <button onClick={onLeave}>{leaveLabel}</button>
            </div>
            <div className="reading">
              <Goals pack={pack} />
              <h3>What happened, latest first</h3>
              <History play={play} />
            </div>
          </div>
        </Dialog>
      )}
    </div>
  );
}

function turnText(pack: Pack, turn: number): string {
  const limits = (pack.objectives[ownAlliance(pack)]?.defeat ?? []).flatMap((rule) =>
    rule.type === "turn_limit" ? [rule.turns] : [],
  );
  return limits.length > 0 ? `Turn ${turn} of ${Math.min(...limits)}` : `Turn ${turn}`;
}

interface DecisionProps {
  readonly play: Play;
  readonly art: Art;
  readonly device: Device;
  readonly ready: number;
  readonly setPlay: (change: (play: Play) => Play) => void;
}

/** Whatever the person has to decide next, and what they need to know to do it. */
function Decision({ play, art, device, ready, setPlay }: DecisionProps) {
  const { battle, stage, cursor } = play;
  const { pack } = battle;
  const mover = stage.kind === "map" ? undefined : findUnit(battle, stage.unit);
  const under = livingUnits(battle).find((u) => sameTile(u.tile, cursor));
  const pick = PICK[device];

  if (stage.kind === "forecast") {
    const option = forecastOf(play)!;
    const targets = optionsOf(play).filter((o) => o.target).length;
    return (
      <div className="choices" data-scope>
        <ForecastTable pack={pack} art={art} attacker={mover!} option={option} />
        <button data-first className="primary" onClick={() => setPlay(confirmAttack)}>
          Attack {option.target!.base.name}
        </button>
        {targets > 1 && <button onClick={() => setPlay((p) => cycle(p, 1))}>Next target</button>}
      </div>
    );
  }
  if (stage.kind === "orders")
    return (
      <div className="choices" data-scope>
        <p className="lead">{mover!.base.name}: choose an action</p>
        {ordersOf(play).map((order) => (
          <button key={order} onClick={() => setPlay((p) => choose(p, order))}>
            {wordFor(order)}
          </button>
        ))}
        <Ground pack={pack} tile={stage.to} />
      </div>
    );

  const shown = under ?? mover;
  const hint = mover
    ? `${pick} a blue tile to move, or ${mover.base.name}'s own tile to stay.`
    : ready === 0
      ? "Every unit has acted. End the turn."
      : `${pick} one of your units. ${ready} can act.`;
  return (
    <>
      <p className="lead">{hint}</p>
      {shown ? <UnitCard pack={pack} art={art} unit={shown} /> : <Goals pack={pack} />}
      <Ground pack={pack} tile={cursor} />
    </>
  );
}

export function Goals({ pack }: { readonly pack: Pack }) {
  return (
    <ul className="goals">
      {goals(pack, ownAlliance(pack)).map((goal) => (
        <li key={goal}>{goal}</li>
      ))}
    </ul>
  );
}

/** Only what has been shown so far, so the list never gives away what comes next. */
function History({ play: { battle, frames } }: { readonly play: Play }) {
  const log = battle.log.slice(0, frames[0]?.logged);
  return (
    <ol className="events">
      {log.map((event, i) => <li key={i}>{describe(battle.pack, event)}</li>).reverse()}
    </ol>
  );
}

interface ResultProps {
  readonly pack: Pack;
  readonly result: BattleResult;
  readonly children: ReactNode;
}

function Result({ pack, result, children }: ResultProps) {
  const { title, reason } = outcomeFor(pack, result, ownAlliance(pack));
  return (
    <div className="choices" data-scope>
      <div className={`result ${result.outcome}`} role="status" data-testid="result">
        <strong>{title}</strong>
        <p>{reason}</p>
      </div>
      {children}
    </div>
  );
}

interface DialogProps {
  readonly title: string;
  readonly wide?: boolean;
  readonly onClose: () => void;
  readonly children: ReactNode;
}

function Dialog({ title, wide = false, onClose, children }: DialogProps) {
  return (
    <div className="shade" onClick={(e) => e.target === e.currentTarget && onClose()}>
      <div
        className={wide ? "dialog wide" : "dialog"}
        role="dialog"
        aria-modal="true"
        aria-label={title}
      >
        <h2>{title}</h2>
        {children}
      </div>
    </div>
  );
}
