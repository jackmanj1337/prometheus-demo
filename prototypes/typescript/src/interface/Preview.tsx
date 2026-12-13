import type { Pack, Setup } from "../simulation/index.ts";
import type { Art } from "./art.ts";
import { BattleScreen } from "./BattleScreen.tsx";
import type { EditorStore } from "./store.ts";

interface Props {
  readonly store: EditorStore;
  readonly art: Art;
  readonly pack: Pack;
  readonly seed: number;
  readonly setup?: Setup | undefined;
}

/** Fights the edited pack as a player would. The battle is its own data and never touches the pack. */
export function Preview({ store, art, pack, seed, setup }: Props) {
  return (
    <BattleScreen
      pack={pack}
      art={art}
      seed={seed}
      setup={setup}
      onSaveLog={(name, text) => void store.saveLog(name, text)}
      onLeave={() => store.stopPlaying()}
      leaveLabel="Return to editing"
    />
  );
}
