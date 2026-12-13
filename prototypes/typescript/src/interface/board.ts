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
  readonly reachable?: readonly Tile[];
  readonly targets?: readonly Tile[];
  readonly problems?: readonly Tile[];
  readonly showHealth: boolean;
}

const INK = 0x14171c;
const WHITE = 0xffffff;
const GOLD = 0xffd23f;
const BLUE = 0x2d7ff9;
const RED = 0xe03131;
const MAGENTA = 0xff2bd6;

/** Tiles left free around the map for coordinates and for sprites that overlap the edge. */
const MARGIN = 1;
const SMALLEST_TILE = 32;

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
  #tileOnScreen = SMALLEST_TILE;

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
    const size = this.#tileOnScreen;
    return [Math.floor(x / size) - MARGIN, Math.floor(y / size) - MARGIN];
  }

  show(scene: Scene, art: Art, room: { readonly width: number; readonly height: number }): void {
    const t = art.skin.tile_size;
    const width = (scene.pack.grid[0]!.length + 2 * MARGIN) * t;
    const height = (scene.pack.grid.length + 2 * MARGIN) * t;
    // Whole multiples keep pixel art even. A large map scrolls instead of shrinking further.
    const fit = Math.floor(Math.min(room.width / width, room.height / height));
    const scale = Math.max(Math.ceil(SMALLEST_TILE / t), fit);
    this.#tileOnScreen = t * scale;
    this.#app.renderer.resize(width * scale, height * scale);
    this.canvas.dataset["tile"] = String(t * scale);

    const { stage } = this.#app;
    for (const child of stage.removeChildren()) child.destroy({ children: true });
    const origin = { x: MARGIN * t * scale, y: MARGIN * t * scale };
    const world = stage.addChild(new Container({ ...origin, scale }));
    const labels = stage.addChild(new Container(origin));
    const layers: Layers = { scene, art, world, labels, t, scale };
    drawMap(layers);
    drawUnits(layers);
    drawMarks(layers);
    if (scene.showHealth) drawHealth(layers);
    this.#app.render();
  }
}

function drawMap({ scene, art, world, labels, t, scale }: Layers): void {
  const { pack, objectives, reachable = [], targets = [] } = scene;
  const size = t * scale;
  // Some supplied tiles have clear pixels, which are meant to look white.
  world.addChild(new Graphics().rect(0, 0, pack.grid[0]!.length * t, pack.grid.length * t).fill(WHITE));
  for (const [row, line] of pack.grid.entries()) {
    labels.addChild(label(String(row), 13, -size * 0.3, (row + 0.5) * size));
    for (let column = 0; column < line.length; column += 1) {
      const isObjective = objectives.some(([c, r]) => c === column && r === row);
      const type = terrainAt(pack, [column, row])!.id;
      world.addChild(picture(art.terrain(type), column * t, row * t, t, t));
      if (isObjective) world.addChild(picture(art.objective, column * t, row * t, t, t));
    }
  }
  for (let column = 0; column < pack.grid[0]!.length; column += 1)
    labels.addChild(label(String(column), 13, (column + 0.5) * size, (pack.grid.length + 0.6) * size));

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
function drawHealth({ scene, world, labels, t, scale }: Layers): void {
  for (const { tile, hp, maxHp } of scene.units) {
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
    labels.addChild(label(String(hp), 15, (x + t - 2.5) * scale, (y + t - 3) * scale, WHITE));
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
  for (const tile of scene.objectives) {
    frame(tile, INK, 0.25, 1.75);
    frame(tile, GOLD, 0.25, 1);
  }
  if (scene.hover) frame(scene.hover, WHITE, 0.25, 0.5);
  if (scene.selected) frame(scene.selected, WHITE, 1.25, 0.75);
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

function label(text: string, fontSize: number, x: number, y: number, fill = 0xa9b4c2): Text {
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
      stroke: { color: INK, width: 4, join: "round" },
    },
  });
}
