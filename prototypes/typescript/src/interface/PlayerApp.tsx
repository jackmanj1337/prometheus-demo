import { useSyncExternalStore } from "react";
import { messageFor } from "../pack/index.ts";
import { parseSeed } from "./appStore.ts";
import { BattleScreen, Goals } from "./BattleScreen.tsx";
import { ArtWarning, NoticeBox, SeedField, SkinPicker } from "./common.tsx";
import { useDevice, useIntents } from "./devices.ts";
import type { PlayerState, PlayerStore } from "./playerStore.ts";

export function PlayerApp({ store }: { readonly store: PlayerStore }) {
  const state = useSyncExternalStore(store.subscribe, store.get);
  const { art, playing } = state;
  return (
    <main className="player">
      <NoticeBox store={store} state={state} timed={playing !== null} />
      {playing && art ? (
        <BattleScreen
          {...playing}
          art={art}
          onSaveLog={(name, text) => void store.saveLog(name, text)}
          onLeave={() => store.leaveBattle()}
          leaveLabel="Leave battle"
        >
          <SkinPicker store={store} state={state} />
          <ArtWarning state={state} pack={playing.pack} />
        </BattleScreen>
      ) : (
        <StartScreen store={store} state={state} />
      )}
    </main>
  );
}

interface Props {
  readonly store: PlayerStore;
  readonly state: PlayerState;
}

const KEYS_HELP: Readonly<Record<string, string>> = {
  controller: "A choose · Left and right change a field · LB and RB change the seed by 100",
  keyboard: "Up and down move · Enter choose",
};

/** Chooses the pack, seed, skin and starting state. */
function StartScreen({ store, state }: Props) {
  const { pack, packName, problems, starts, start, seed, art } = state;
  const device = useDevice();
  useIntents(() => false);
  const playable = pack.factions.some((f) => f.controller === "person");
  return (
    <div className="start">
      <section>
        <h1>{pack.name}</h1>
        <p className="quiet" data-testid="pack">
          {packName}
        </p>
        {playable && <Goals pack={pack} />}
        {problems.length > 0 && (
          <div className="faults" role="alert">
            <strong>This pack cannot be played yet. Fix it in the editor.</strong>
            <ul>
              {problems.map((p) => (
                <li key={p.code + p.at}>
                  {messageFor(p)}{" "}
                  <code>
                    {p.code} at {p.at}
                  </code>
                </li>
              ))}
            </ul>
          </div>
        )}
        <ArtWarning state={state} pack={pack} />
      </section>
      <section className="choices" data-scope>
        <button
          data-first
          className="primary big"
          disabled={!art || problems.length > 0 || parseSeed(seed) === null}
          onClick={() => store.play()}
        >
          Play
        </button>
        <div className="row">
          <SeedField value={seed} onChange={(value) => store.set({ seed: value })} />
          <button onClick={() => store.set({ seed: String(Math.floor(Math.random() * 100_000)) })}>
            Random seed
          </button>
        </div>
        <SkinPicker store={store} state={state} />
        <label>
          Start from{" "}
          <select value={start ?? ""} onChange={(e) => store.chooseStart(e.target.value || null)}>
            <option value="">The pack's own start</option>
            {starts.map(({ id }) => (
              <option key={id} value={id}>
                {id}
              </option>
            ))}
          </select>
        </label>
        <div className="row">
          <button onClick={() => void store.open()}>Open a pack</button>
          <button onClick={() => store.useReference()}>Reference battle</button>
          <button onClick={() => void store.openStarts()}>Open test starts</button>
        </div>
        {KEYS_HELP[device] && <p className="keys">{KEYS_HELP[device]}</p>}
      </section>
    </div>
  );
}
