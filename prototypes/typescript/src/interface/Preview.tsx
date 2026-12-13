import type { Pack } from "../simulation/index.ts";
import type { Art } from "./art.ts";
import { BattleScreen } from "./BattleScreen.tsx";
import type { EditorStore } from "./store.ts";

interface Props {
  readonly store: EditorStore;
  readonly art: Art;
  readonly pack: Pack;
  readonly seed: number;
}

/** Fights the edited pack as a player would. The battle is its own data and never touches the pack. */
export function Preview({ store, art, pack, seed }: Props) {
  return (
    <BattleScreen
      pack={pack}
      art={art}
      seed={seed}
      onSaveLog={(name, text) => void store.saveLog(name, text)}
      onLeave={() => store.stopPlaying()}
      leaveLabel="Return to editing"
    />
  );
}
