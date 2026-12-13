import { useEffect, useRef, useState, type MouseEvent, type PointerEvent } from "react";
import type { Tile } from "../simulation/index.ts";
import type { Art } from "./art.ts";
import { Board, type Geometry, type Scene } from "./board.ts";

interface Props {
  readonly scene: Scene;
  readonly art: Art;
  readonly description: string;
  /** The moment a button or finger goes down, for dragging. */
  readonly onPress?: (tile: Tile) => void;
  /** A finished click or tap. Dragging a finger then scrolls a large map instead. */
  readonly onTap?: (tile: Tile) => void;
  readonly onHover?: (tile: Tile | null) => void;
  readonly onRelease?: () => void;
  readonly onCancel?: () => void;
  /** A tile to scroll to when it is out of sight. */
  readonly follow?: Tile | null;
  /** Words to float over a tile. A new key plays them again. */
  readonly effect?: {
    readonly key: string;
    readonly tile: Tile;
    readonly text: string;
    readonly tone: string;
  } | null;
}

/** Connects the PixiJS board to React: size, pointer and redraws. */
export function BoardView(props: Props) {
  const { scene, art, description, follow, effect } = props;
  const { onPress, onTap, onHover, onRelease, onCancel } = props;
  const room = useRef<HTMLDivElement>(null);
  const stage = useRef<HTMLDivElement>(null);
  const [board, setBoard] = useState<Board | null>(null);
  const [size, setSize] = useState({ width: 0, height: 0 });
  const [geometry, setGeometry] = useState<Geometry | null>(null);
  const [failure, setFailure] = useState<string | null>(null);

  useEffect(() => {
    let current: Board | null = null;
    let closed = false;
    Board.create().then(
      (created) => {
        if (closed) return created.destroy();
        current = created;
        stage.current!.prepend(created.canvas);
        setBoard(created);
      },
      (error: unknown) => setFailure(`The map cannot be drawn on this computer. ${String(error)}`),
    );
    return () => {
      closed = true;
      setBoard(null);
      current?.destroy();
    };
  }, []);

  useEffect(() => {
    const observer = new ResizeObserver(([entry]) => {
      const { width, height } = entry!.contentRect;
      setSize({ width, height });
    });
    observer.observe(room.current!);
    return () => observer.disconnect();
  }, []);

  useEffect(() => {
    if (!board || size.width === 0) return;
    board.canvas.setAttribute("role", "img");
    board.canvas.setAttribute("aria-label", description);
    const now = board.show(scene, art, size);
    setGeometry((old) =>
      old?.tile === now.tile && old.left === now.left && old.top === now.top ? old : now,
    );
  }, [board, scene, art, size, description]);

  const [column, row] = follow ?? [null, null];
  useEffect(() => {
    if (!geometry || column === null || row === null) return;
    const { tile, left, top } = geometry;
    const area = room.current!;
    // Only a map larger than its room can scroll, so this does nothing for a small one.
    const x = scrollFor(area.scrollLeft, area.clientWidth, left + column * tile, tile);
    const y = scrollFor(area.scrollTop, area.clientHeight, top + row * tile, tile);
    if (x !== area.scrollLeft || y !== area.scrollTop) area.scrollTo(x, y);
  }, [geometry, column, row]);

  const tileAt = (event: MouseEvent | PointerEvent): Tile | null => {
    if (!board) return null;
    const box = board.canvas.getBoundingClientRect();
    return board.tileAt(event.clientX - box.left, event.clientY - box.top);
  };
  const onBoard = (event: MouseEvent) => event.button === 0 && event.target === board?.canvas;

  return (
    <div
      ref={room}
      className={`board ${scene.mode}`}
      onPointerDown={(event) => {
        if (!onPress || !onBoard(event)) return;
        event.currentTarget.setPointerCapture(event.pointerId);
        const tile = tileAt(event);
        if (tile) onPress(tile);
      }}
      onClick={(event) => {
        const tile = onTap && onBoard(event) ? tileAt(event) : null;
        if (tile) onTap!(tile);
      }}
      onPointerMove={(event) => onHover?.(tileAt(event))}
      onPointerUp={(event) => event.button === 0 && onRelease?.()}
      onPointerCancel={onCancel}
      onPointerLeave={() => onHover?.(null)}
    >
      <div ref={stage} className="stage">
        {geometry && effect && (
          <strong
            key={effect.key}
            className={`effect ${effect.tone}`}
            data-testid="effect"
            style={{
              left: `clamp(60px, ${geometry.left + (effect.tile[0] + 0.5) * geometry.tile}px, calc(100% - 60px))`,
              top: geometry.top + (effect.tile[1] + 0.3) * geometry.tile,
            }}
          >
            {effect.text}
          </strong>
        )}
      </div>
      {failure && <p className="notice bad">{failure}</p>}
    </div>
  );
}

/** A scroll position that shows a tile with one more tile around it, moving only if needed. */
function scrollFor(now: number, room: number, at: number, tile: number): number {
  const visible = at - tile >= now && at + 2 * tile <= now + room;
  return visible ? now : Math.round(at + tile / 2 - room / 2);
}
