import { Application, Container, Graphics, Sprite, Text, type Texture } from "pixi.js";
import { terrainAt, type Pack, type Tile } from "../simulation/index.ts";
import type { Art } from "./art.ts";

export interface SceneUnit {
  readonly id: string;
  readonly sprite: string;
  readonly faction: string;
  readonly tile: Tile;
  readonly hp: number;
  readonly maxHp: number;
  readonly acted?: boolean;
}

/** Everything the board draws. The editor and the battle both describe themselves this way. */
export interface Scene {
  readonly pack: Pack;
  readonly units: readonly SceneUnit[];
  readonly objectives: readonly Tile[];
  readonly selected?: Tile | null;
  readonly hover?: Tile | null;
  readonly cursor?: Tile | null;
  /** The unit an attack is aimed at. */
  readonly aimed?: Tile | null;
  readonly reachable?: readonly Tile[];
  readonly targets?: readonly Tile[];
  readonly problems?: readonly Tile[];
  /** A battle shows health and gives the map more room. The editor marks tiles just off the map. */
  readonly mode: "edit" | "play";
}

/** Where the map sits on the canvas, in screen pixels. */
export interface Geometry {
  readonly tile: number;
  readonly left: number;
  readonly top: number;
}

const INK = 0x14171c;
const WHITE = 0xffffff;
const GOLD = 0xffd23f;
const BLUE = 0x2d7ff9;
const RED = 0xe03131;
const MAGENTA = 0xff2bd6;

/** Room around the map, in tiles, for coordinates and for sprites that overlap the edge. */
const MARGINS = {
  edit: { left: 1, right: 1, top: 1, bottom: 1 },
  play: { left: 0.5, right: 0.15, top: 0.65, bottom: 0.45 },
} as const;
/** A smaller tile would be hard to read, or in play hard to tap. A large map scrolls instead. */
const SMALLEST_TILE = { edit: 32, play: 40 } as const;

/**
 * Screen pixels for each art pixel. Whole multiples keep pixel art even. Small
 * screens in play need the steps between, as fine as the screen can show.
 */
function scaleFor(mode: Scene["mode"], fit: number, t: number): number {
  const step = mode === "play" && fit < 3 ? 1 / Math.max(2, window.devicePixelRatio) : 1;
  const steps = (size: number) => size / step + 1e-6;
  return Math.max(Math.ceil(SMALLEST_TILE[mode] / t / step - 1e-6), Math.floor(steps(fit))) * step;
}

/** One drawing. `world` is in art pixels, and `labels` is in screen pixels so text stays sharp. */
interface Layers {
  readonly scene: Scene;
  readonly art: Art;
  readonly world: Container;
  readonly labels: Container;
  /** Tile size in art pixels. */
  readonly t: number;
  /** Screen pixels for each art pixel. */
  readonly scale: number;
}

/** Draws scenes on a canvas. It decides nothing about the game. */
export class Board {
  readonly #app: Application;
  #at: Geometry = { tile: 1, left: 0, top: 0 };

  private constructor(app: Application) {
    this.#app = app;
  }

  static async create(): Promise<Board> {
    const app = new Application();
    await app.init({
      preference: "webgl",
      backgroundAlpha: 0,
      resolution: window.devicePixelRatio,
      autoDensity: true,
      roundPixels: true,
      autoStart: false,
    });
    return new Board(app);
  }

  get canvas(): HTMLCanvasElement {
    return this.#app.canvas;
  }

  destroy(): void {
    // Textures belong to the loaded skin, which outlives this board.
    this.#app.destroy({ removeView: true }, { children: true });
  }

  /** The tile under a point on the canvas. It may be off the map. */
  tileAt(x: number, y: number): Tile {
    const { tile, left, top } = this.#at;
    return [Math.floor((x - left) / tile), Math.floor((y - top) / tile)];
  }

  show(scene: Scene, art: Art, room: { readonly width: number; readonly height: number }): Geometry {
    const t = art.skin.tile_size;
    const margin = MARGINS[scene.mode];
    const width = (scene.pack.grid[0]!.length + margin.left + margin.right) * t;
    const height = (scene.pack.grid.length + margin.top + margin.bottom) * t;
    const scale = scaleFor(scene.mode, Math.min(room.width / width, room.height / height), t);
    this.#at = { tile: t * scale, left: margin.left * t * scale, top: margin.top * t * scale };
    this.#app.renderer.resize(width * scale, height * scale);
    Object.assign(this.canvas.dataset, this.#at);

    const { stage } = this.#app;
    for (const child of stage.removeChildren()) child.destroy({ children: true });
    const origin = { x: this.#at.left, y: this.#at.top };
    const world = stage.addChild(new Container({ ...origin, scale }));
    const labels = stage.addChild(new Container(origin));
    const layers: Layers = { scene, art, world, labels, t, scale };
    drawMap(layers);
    drawUnits(layers);
    drawMarks(layers);
    if (scene.mode === "play") drawHealth(layers);
    this.#app.render();
    return this.#at;
  }
}

function drawMap({ scene, art, world, labels, t, scale }: Layers): void {
  const { pack, objectives, reachable = [], targets = [] } = scene;
  const size = t * scale;
  const margin = MARGINS[scene.mode];
  // Some supplied tiles have clear pixels, which are meant to look white.
  world.addChild(new Graphics().rect(0, 0, pack.grid[0]!.length * t, pack.grid.length * t).fill(WHITE));
  for (const [row, line] of pack.grid.entries()) {
    labels.addChild(label(String(row), 13, (-margin.left / 2) * size, (row + 0.5) * size));
    for (let column = 0; column < line.length; column += 1) {
      const isObjective = objectives.some(([c, r]) => c === column && r === row);
      const type = terrainAt(pack, [column, row])!.id;
      world.addChild(picture(art.terrain(type), column * t, row * t, t, t));
      if (isObjective) world.addChild(picture(art.objective, column * t, row * t, t, t));
    }
  }
  for (let column = 0; column < pack.grid[0]!.length; column += 1)
    labels.addChild(label(String(column), 13, (column + 0.5) * size, (pack.grid.length + margin.bottom / 2) * size));

  const tint = (tiles: readonly Tile[], color: number) => {
    for (const [c, r] of tiles)
      world.addChild(
        new Graphics()
          .rect(c * t + 0.5, r * t + 0.5, t - 1, t - 1)
          .fill({ color, alpha: 0.45 })
          .stroke({ color, width: 0.5 }),
      );
  };
  tint(reachable, BLUE);
  tint(targets, RED);
}

function drawUnits({ scene, art, world, labels, t, scale }: Layers): void {
  const { width, height, ground_line } = art.skin.unit_frame;
  // Lower rows are nearer, so they cover the tile above.
  const units = [...scene.units].sort((a, b) => a.tile[1] - b.tile[1]);
  for (const unit of units) {
    const [x, y] = [unit.tile[0] * t, unit.tile[1] * t];
    world.addChild(
      new Graphics()
        .ellipse(x + t / 2, y + t - 3, t / 2, 4)
        .fill(art.ring(unit.faction) ?? MAGENTA)
        .stroke({ color: INK, width: 0.75 }),
    );
    const texture = art.sprite(unit.sprite);
    const body = texture
      ? picture(texture, x + (t - width) / 2, y + t - ground_line, width, height)
      : picture(null, x + t * 0.2, y + t * 0.1, t * 0.6, t * 0.75);
    if (unit.acted) body.tint = 0x8a8a8a;
    world.addChild(body);
    if (!texture) labels.addChild(label("?", 24, (x + t / 2) * scale, (y + t * 0.48) * scale, WHITE));
  }
}

/** Drawn last, so it stays readable on the objective. */
function drawHealth({ scene, art, world, labels, t, scale }: Layers): void {
  for (const { tile, hp, maxHp, faction } of scene.units) {
    const [x, y] = [tile[0] * t, tile[1] * t];
    const share = Math.max(0, Math.min(1, hp / maxHp));
    const color = share > 0.5 ? 0x51cf66 : share > 0.25 ? GOLD : 0xff6b6b;
    world.addChild(
      new Graphics()
        .rect(x + 1, y, t - 2, 2)
        .fill(INK)
        .rect(x + 1.5, y + 0.5, (t - 3) * share, 1)
        .fill(color),
    );
    // The team's colour again, because an objective or a target mark can hide the ring.
    const text = label(String(hp), 15, 0, 0, WHITE, 2);
    const [width, right, bottom] = [Math.max(22, text.width + 2), (x + t) * scale, (y + t) * scale];
    text.position.set(right - width / 2, bottom - 9);
    labels.addChild(
      new Graphics()
        .roundRect(right - width, bottom - 18, width, 18, 5)
        .fill(art.ring(faction) ?? MAGENTA)
        .stroke({ color: WHITE, width: 1.5 }),
      text,
    );
  }
}

/** Marks drawn over units, so a unit never hides an objective or a problem. */
function drawMarks({ scene, world, labels, t, scale }: Layers): void {
  const frame = ([c, r]: Tile, color: number, inset: number, width: number) =>
    world.addChild(
      new Graphics()
        .rect(c * t + inset, r * t + inset, t - 2 * inset, t - 2 * inset)
        .stroke({ color, width }),
    );
  /** Four corner marks over a dark edge, which show on any ground. */
  const corners = ([c, r]: Tile, color: number, width: number, length: number) => {
    const [x, y] = [c * t, r * t];
    const lines = new Graphics();
    for (const stroke of [{ color: INK, width: width + 1 }, { color, width }]) {
      for (const [cx, cy, dx, dy] of [[x, y, 1, 1], [x + t, y, -1, 1], [x, y + t, 1, -1], [x + t, y + t, -1, -1]] as const)
        lines.moveTo(cx + dx * length, cy).lineTo(cx, cy).lineTo(cx, cy + dy * length);
      lines.stroke(stroke);
    }
    world.addChild(lines);
  };
  for (const tile of scene.objectives) {
    frame(tile, INK, 0.25, 1.75);
    frame(tile, GOLD, 0.25, 1);
  }
  for (const tile of scene.mode === "play" ? (scene.targets ?? []) : []) corners(tile, RED, 1, 3.5);
  if (scene.aimed) frame(scene.aimed, RED, 0.75, 1.5);
  if (scene.hover) frame(scene.hover, WHITE, 0.25, 0.5);
  if (scene.selected) frame(scene.selected, WHITE, 1.25, 0.75);
  if (scene.cursor) corners(scene.cursor, GOLD, 1.5, 5);
  for (const [c, r] of scene.problems ?? []) {
    const [x, y] = [(c + 0.82) * t * scale, (r + 0.18) * t * scale];
    labels.addChild(
      new Graphics().circle(x, y, 11).fill(RED).stroke({ color: WHITE, width: 2 }),
      label("!", 16, x, y, WHITE),
    );
  }
}

/** An image at a fixed size, or an obvious magenta check pattern when there is none. */
function picture(
  texture: Texture | null,
  x: number,
  y: number,
  width: number,
  height: number,
): Container {
  if (!texture)
    return new Graphics({ x, y })
      .rect(0, 0, width, height)
      .fill(INK)
      .rect(0, 0, width / 2, height / 2)
      .rect(width / 2, height / 2, width / 2, height / 2)
      .fill(MAGENTA);
  const sprite = new Sprite({ texture, x, y });
  sprite.setSize(width, height);
  return sprite;
}

function label(text: string, fontSize: number, x: number, y: number, fill = 0xa9b4c2, edge = 4): Text {
  return new Text({
    text,
    x,
    y,
    anchor: 0.5,
    style: {
      fontSize,
      fill,
      fontWeight: "700",
      fontFamily: "system-ui, sans-serif",
      stroke: { color: INK, width: edge, join: "round" },
    },
  });
}
