import { useEffect, useMemo, useState } from "react";
import { moveUnit, paintTerrain, placeObjective, placeUnit } from "../editing/index.ts";
import { getAt, parsePointer, type Problem } from "../pack/index.ts";
import { sameTile, terrainAt, type Pack, type Tile } from "../simulation/index.ts";
import type { Art } from "./art.ts";
import { BoardView } from "./BoardView.tsx";
import type { Scene } from "./board.ts";
import type { EditorState, EditorStore } from "./store.ts";

/** What the pointer is doing between press and release. One gesture is one undo step. */
type Gesture =
  | { readonly kind: "paint"; readonly symbol: string; readonly tiles: readonly Tile[] }
  | {
      readonly kind: "drag";
      readonly id: string;
      readonly from: Tile;
      readonly to: Tile;
      readonly wasSelected: boolean;
    };

function withGesture(pack: Pack, gesture: Gesture | null): Pack {
  if (gesture?.kind === "paint") return paintTerrain(pack, gesture.tiles, gesture.symbol);
  if (gesture?.kind === "drag") return moveUnit(pack, gesture.id, gesture.to);
  return pack;
}

/** Every tile on the way from one to another, so a fast stroke leaves no gaps. */
function tilesTo(from: Tile, to: Tile): Tile[] {
  const [across, down] = [to[0] - from[0], to[1] - from[1]];
  const steps = Math.max(Math.abs(across), Math.abs(down));
  return Array.from({ length: steps }, (_, i): Tile => {
    const share = (i + 1) / steps;
    return [Math.round(from[0] + across * share), Math.round(from[1] + down * share)];
  });
}

/** Tiles to mark on the board. One just off the map still shows in the margin. */
const problemTiles = (pack: Pack, problems: readonly Problem[]): Tile[] =>
  problems
    .map(({ at }) => parsePointer(at))
    .filter((path) => path.at(-1) === "tile")
    .map((path) => getAt(pack, path) as Tile);

interface Props {
  readonly store: EditorStore;
  readonly state: EditorState;
  readonly pack: Pack;
  readonly art: Art;
  readonly problems: readonly Problem[];
}

export function EditorBoard({ store, state, pack, art, problems }: Props) {
  const { tool, selected } = state;
  const [gesture, setGesture] = useState<Gesture | null>(null);
  const [hover, setHover] = useState<Tile | null>(null);

  useEffect(() => {
    const cancel = (event: KeyboardEvent) => event.key === "Escape" && setGesture(null);
    window.addEventListener("keydown", cancel);
    return () => window.removeEventListener("keydown", cancel);
  }, []);

  const unitsOn = (tile: Tile) => pack.units.filter((u) => sameTile(u.tile, tile));

  function press(tile: Tile): void {
    if (tool.kind === "select") {
      const here = unitsOn(tile);
      const wasSelected = here.some((u) => u.id === selected);
      const id = wasSelected ? selected : (here.at(-1)?.id ?? null);
      store.selectUnit(id);
      if (id !== null) setGesture({ kind: "drag", id, from: tile, to: tile, wasSelected });
      return;
    }
    if (!terrainAt(pack, tile)) return;
    if (tool.kind === "paint") setGesture({ kind: "paint", symbol: tool.symbol, tiles: [tile] });
    if (tool.kind === "place") {
      const placed = placeUnit(pack, tile, tool.template);
      store.edit("place unit", () => placed.pack);
      store.selectUnit(placed.id);
    }
    if (tool.kind === "objective")
      store.edit("move objective", (p) => placeObjective(p, tool.alliance, tool.index, tile));
  }

  function move(tile: Tile | null): void {
    const inside = tile && terrainAt(pack, tile) ? tile : null;
    if (hover?.join() !== inside?.join()) setHover(inside);
    if (!tile || !gesture) return;
    if (gesture.kind === "paint") {
      const more = tilesTo(gesture.tiles.at(-1)!, tile);
      if (more.length > 0) setGesture({ ...gesture, tiles: [...gesture.tiles, ...more] });
    } else if (inside && !sameTile(gesture.to, inside)) {
      setGesture({ ...gesture, to: inside });
    }
  }

  function release(): void {
    if (!gesture) return;
    setGesture(null);
    if (gesture.kind === "paint") {
      store.edit("paint terrain", (p) => withGesture(p, gesture));
    } else if (!sameTile(gesture.from, gesture.to)) {
      store.edit("move unit", (p) => withGesture(p, gesture));
    } else if (gesture.wasSelected) {
      // Clicking a shared tile again picks the next unit on it.
      const here = unitsOn(gesture.from);
      const next = here[(here.findIndex((u) => u.id === gesture.id) + 1) % here.length];
      if (next) store.selectUnit(next.id);
    }
  }

  const scene = useMemo((): Scene => {
    const shown = withGesture(pack, gesture);
    return {
      pack: shown,
      units: shown.units.map((u) => ({ ...u, maxHp: u.hp })),
      objectives: Object.values(shown.objectives).flatMap((o) => o.victory.map((r) => r.tile)),
      selected: shown.units.find((u) => u.id === selected)?.tile ?? null,
      hover,
      problems: gesture ? [] : problemTiles(shown, problems),
      showHealth: false,
    };
  }, [pack, gesture, selected, hover, problems]);

  return (
    <BoardView
      scene={scene}
      art={art}
      description={`Map of ${pack.name}`}
      onPress={press}
      onHover={move}
      onRelease={release}
      onCancel={() => setGesture(null)}
    />
  );
}
