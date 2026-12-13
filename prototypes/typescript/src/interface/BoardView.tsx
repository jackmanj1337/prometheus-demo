import { useEffect, useRef, useState, type PointerEvent } from "react";
import type { Tile } from "../simulation/index.ts";
import type { Art } from "./art.ts";
import { Board, type Scene } from "./board.ts";

interface Props {
  readonly scene: Scene;
  readonly art: Art;
  readonly description: string;
  readonly onPress: (tile: Tile) => void;
  readonly onHover?: (tile: Tile | null) => void;
  readonly onRelease?: () => void;
  readonly onCancel?: () => void;
}

/** Connects the PixiJS board to React: size, pointer and redraws. */
export function BoardView(props: Props) {
  const { scene, art, description, onPress, onHover, onRelease, onCancel } = props;
  const room = useRef<HTMLDivElement>(null);
  const [board, setBoard] = useState<Board | null>(null);
  const [size, setSize] = useState({ width: 0, height: 0 });
  const [failure, setFailure] = useState<string | null>(null);

  useEffect(() => {
    let current: Board | null = null;
    let closed = false;
    Board.create().then(
      (created) => {
        if (closed) return created.destroy();
        current = created;
        room.current!.append(created.canvas);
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
    board.show(scene, art, size);
  }, [board, scene, art, size, description]);

  const tileAt = (event: PointerEvent): Tile | null => {
    if (!board) return null;
    const box = board.canvas.getBoundingClientRect();
    return board.tileAt(event.clientX - box.left, event.clientY - box.top);
  };

  return (
    <div
      ref={room}
      className="board"
      onPointerDown={(event) => {
        if (event.button !== 0 || event.target !== board?.canvas) return;
        event.currentTarget.setPointerCapture(event.pointerId);
        const tile = tileAt(event);
        if (tile) onPress(tile);
      }}
      onPointerMove={(event) => onHover?.(tileAt(event))}
      onPointerUp={(event) => event.button === 0 && onRelease?.()}
      onPointerCancel={onCancel}
      onPointerLeave={() => onHover?.(null)}
    >
      {failure && <p className="notice bad">{failure}</p>}
    </div>
  );
}
