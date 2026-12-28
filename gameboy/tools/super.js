// The colours of the Super Game Boy, which shows the four shades of the Game Boy in colours, and puts a picture around them.
//
// It has four palettes for the screen, not for the tiles: which palette a place has does not depend on what the game draws
// there. The first colour is the same in all of them. That is the dark, and a layout says which palette each place has.

import { Canvas } from './canvas.js';
import { distance, endingName, ENDING_COLOURS, mix, pages, ROOMS, titleName, TITLE_COLOURS, zoneOf } from './colour.js';
import * as ending from './ending.js';

const range = (count, make) => Array.from({ length: count }, (_, i) => make(i));
const [COLUMNS, ROWS] = [20, 18];
const layout = (paletteAt) => range(COLUMNS * ROWS, (i) => paletteAt(i % COLUMNS, Math.floor(i / COLUMNS)));

// --- The mazes: the three parts of the room, and the panel -------------------------------------------------------------------------

const GREEN = [8, 28, 6];
const INK = [31, 29, 22];
const FIELD_TOP = 12;
const PANEL = 3;
const roomColours = ([dark, first, second, third, wall]) => [
  ...[first, second, third].map((tone) => [dark, mix(tone, wall, 0.08), wall, GREEN]),
  [dark, mix(dark, wall, 0.45), INK, [31, 22, 6]],
];
/** Without a room, for the way up: the places stand still, and the rooms do not. Then all of it has the first palette. */
const roomLayout = (room) =>
  layout((column, row) => {
    const apples = column > 17 && row > 4 && row < 13;
    const life = column < 17 && row === 14;
    if (column > 14) return apples || life ? 0 : PANEL;
    if (row < 1 || row > 16 || room === undefined) return 0;
    return zoneOf(room, column * 8 + 4, Math.min(119, Math.max(0, row * 8 + 4 - FIELD_TOP)));
  });

// --- The title and the ending: the pictures of the first Game Boy, and for each place the palette that comes closest ------------------

/** shadeAt has the number of the colour, and nameAt what it should be. The snake matters more than what is behind it. */
const closest = (palettes, colours, shadeAt, nameAt) =>
  layout((column, row) => {
    const errors = palettes.map((palette) => {
      let error = 0;
      for (let i = 0; i < 64; i++) {
        const [x, y] = [column * 8 + (i & 7), row * 8 + (i >> 3)];
        const name = nameAt(x, y);
        error += distance(palette[shadeAt(x, y)], colours[name]) * (name === 'snake' || name === 'head' ? 4 : 1);
      }
      return error;
    });
    return errors.indexOf(Math.min(...errors));
  });
const pick = (colours, names) => names.split(' ').map((name) => colours[name]);

const titleColours = [
  'night dot head snake',
  'night stone2 stone1 window',
  'night cloud2 crater moon',
  'night cloud2 gold white',
].map((names) => pick(TITLE_COLOURS, names));

const TOWER_BOTTOM = 112;
/** The screen goes up in front of the picture, and there is a layout for each row that it has gone. */
export const CLIMB_LAYOUTS = TOWER_BOTTOM / 8 + 1;
const HEAD_ROW = 10;
const LIGHT_WINDOW = [29, 30, 27];
const endingColours = [
  [...pick(ENDING_COLOURS, 'night far farlight'), INK],
  [...pick(ENDING_COLOURS, 'night wall2 wall1'), LIGHT_WINDOW],
  pick(ENDING_COLOURS, 'night slate2 crater moon'),
  [...pick(ENDING_COLOURS, 'night slate2 slate1'), [17, 31, 11]],
];
const climbLayout = (row) => {
  const scroll = TOWER_BOTTOM - row * 8;
  // where the snake has been, and at the top it is everywhere
  const been = (y) => scroll === 0 || y >= HEAD_ROW * 8;
  const names = [endingName(false), endingName(true)];
  return closest(
    endingColours,
    { ...ENDING_COLOURS, window: LIGHT_WINDOW },
    (x, y) => 3 - (been(y) ? ending.climbed : ending.bare).get(x, y + scroll),
    (x, y) => names[Number(been(y))](x, y + scroll),
  );
};

/** In the order of the scenes in colour.js */
export const palettes = [...ROOMS.map(roomColours), pages.colours, titleColours, endingColours];
export const makeLayouts = (titlePicture, logo, words) => [
  ...ROOMS.map((_, room) => roomLayout(room)),
  ...pages.layouts,
  closest(titleColours, TITLE_COLOURS, (x, y) => 3 - titlePicture.get(x, y), titleName(logo, words)),
  ...range(CLIMB_LAYOUTS, climbLayout),
  roomLayout(),
];
/** Four places in each byte, from the left */
export const pack = (values) =>
  range(values.length / 4, (i) => values.slice(i * 4, i * 4 + 4).reduce((byte, value) => (byte << 2) | value, 0));

// --- The picture around the screen: a wall of the castle by the light of two torches, and somebody who looks in -------------------------

const [WIDTH, HEIGHT] = [256, 224];
const SCREEN = { left: 48, top: 40, right: 208, bottom: 184 };
export const borderColours = [
  [0, 0, 0], // the screen can be seen here
  [1, 1, 6], [3, 3, 9], [5, 5, 12], [8, 7, 15], [12, 11, 20], [19, 18, 27], // the wall in the dark
  [11, 7, 11], [16, 10, 11], [23, 14, 11], // and near the torches
  [31, 21, 5], [31, 30, 19], // flames
  [8, 27, 6], [2, 11, 5], // the snake
  [31, 31, 31], [28, 4, 3], // its eyes, and apples
]; // prettier-ignore
const [
  NIGHT,
  JOINT,
  STONE_0,
  STONE_1,
  STONE_2,
  STONE_3,
  WARM_1,
  WARM_2,
  WARM_3,
  FLAME,
  CORE,
  SNAKE,
  SCALE,
  WHITE,
  RED,
] = range(15, (i) => i + 1);
const TORCHES = [
  [20, 92],
  [236, 92],
];
const LIGHTS = [
  [JOINT, STONE_0, STONE_1],
  [JOINT, STONE_1, STONE_2],
  [STONE_0, WARM_1, WARM_2],
  [STONE_1, WARM_2, WARM_3],
];
class Border {
  constructor() {
    this.dots = Array.from({ length: HEIGHT }, () => Array(WIDTH).fill(0));
  }
  fill(left, top, width, height, colourAt) {
    for (let y = Math.max(0, top); y < Math.min(HEIGHT, top + height); y++) {
      for (let x = Math.max(0, left); x < Math.min(WIDTH, left + width); x++) {
        const colour = typeof colourAt === 'function' ? colourAt(x, y) : colourAt;
        if (colour >= 0) this.dots[y][x] = colour;
      }
    }
  }
  draw(canvas, left, top, colours, flipY = false) {
    this.fill(left, top, canvas.width, canvas.height, (x, y) => {
      const dot = canvas.get(x - left, flipY ? canvas.height - 1 - y + top : y - top);
      return dot < 0 ? -1 : colours[dot];
    });
  }
}

const FLAME_PICTURE = Canvas.from(`
  .....2......
  .....2..2...
  ..2.22......
  ....222.....
  ...22222....
  ...2211222..
  ..22111222..
  ..221111222.
  .2221111122.
  .2211001122.
  .2211000122.
  .2211000122.
  ..211001122.
  ..22110122..
  ...222222...`);
const BIG_APPLE = Canvas.from(`
  ......33......
  .....33.......
  .111.3.1111...
  1111131111111.
  1021111111111.
  10211111111111
  11111111111111
  11111111111111
  11111111111111
  .111111111111.
  .111111111111.
  ..1111111111..
  ...111..111...`);

export function drawBorder() {
  const border = new Border();
  // bricks of 16 x 8 dots, each of them as bright as its place
  border.fill(0, 0, WIDTH, HEIGHT, (x, y) => {
    const row = y >> 3;
    const across = (x + (row & 1 ? 8 : 0)) & 15;
    const [middle, line] = [x - across + 8, row * 8 + 4];
    const far = Math.min(...TORCHES.map(([a, b]) => Math.hypot(middle - a, (line - b + 8) * 0.9)));
    const [joint, stone, edge] = LIGHTS[far < 22 ? 3 : far < 40 ? 2 : far < 66 ? 1 : 0];
    if ((y & 7) === 7 || across === 15) return joint;
    return (y & 7) === 0 || across === 0 ? edge : stone;
  });
  // the frame
  const { left, top, right, bottom } = SCREEN;
  const frame = [NIGHT, JOINT, STONE_0, STONE_1, STONE_1, STONE_2, STONE_3, JOINT];
  border.fill(left - 8, top - 8, right - left + 16, bottom - top + 16, (x, y) => {
    const out = Math.max(left - 1 - x, x - right, top - 1 - y, y - bottom);
    return out < 0 ? 0 : frame[out];
  });
  for (const [x, y] of TORCHES) {
    border.fill(x - 4, y, 8, 3, (px, py) => (py === y ? STONE_3 : STONE_1));
    border.fill(x - 2, y + 3, 4, 16, (px) => (px < x ? STONE_2 : STONE_0));
    border.fill(x - 3, y + 8, 6, 2, STONE_3);
    border.draw(FLAME_PICTURE, x - 6, y - 15, [CORE, FLAME, WARM_3]);
  }
  // the snake: up beside the screen, over it, and down on the other side
  const [first, last, high] = [4, 27, 3];
  const cells = [];
  for (let y = 20; y > high; y--) cells.push([first, y, 0, 2]);
  cells.push([first, high, 2, 3]);
  for (let x = first + 1; x < last; x++) cells.push([x, high, 1, 3]);
  cells.push([last, high, 1, 2]);
  for (let y = high + 1; y < 7; y++) cells.push([last, y, 0, 2]);
  for (const [column, row, from, to] of cells) {
    border.fill(column * 8, row * 8, 8, 8, (x, y) => {
      const far = ending.fromMiddle(x & 7, y & 7, [from, to]);
      if (far >= 3.9) return -1;
      return far > 2.9 ? NIGHT : Math.hypot((x & 7) - 3.5, (y & 7) - 3.5) < 1 ? SCALE : SNAKE;
    });
  }
  border.fill(first * 8, 21 * 8, 8, 8, (x, y) => {
    const half = 3.9 - (y & 7) * 0.45;
    const across = Math.abs((x & 7) - 3.5);
    return across > half ? -1 : across > half - 1 ? NIGHT : SNAKE;
  });
  border.draw(ending.heads[0], last * 8 - 4, 6 * 8 + 4, [SNAKE, WHITE, SNAKE, NIGHT], true);
  border.fill(last * 8 + 2, 6 * 8 + 6, 4, 1, SNAKE);
  for (const x of [104, 121, 138]) border.draw(BIG_APPLE, x, 224 - 19, [WHITE, RED, RED, SCALE]);
  border.fill(0, 218, WIDTH, 6, (x, y) =>
    y === 218 ? STONE_3 : y === 219 ? STONE_2 : (x & 31) === 31 ? JOINT : STONE_1,
  );
  return border.dots;
}

/** Tiles of 32 bytes, and a map of 32 x 28 of them */
export function borderTiles() {
  const dots = drawBorder();
  const [tiles, places] = [[], new Map()];
  const map = range(32 * 28, (i) => {
    const [left, top] = [(i & 31) * 8, (i >> 5) * 8];
    const bytes = range(32, (at) => {
      // two bits of a line and then the next line, and after eight lines the other two bits
      const bit = (at & 1) + (at >> 4) * 2;
      const line = dots[top + ((at & 15) >> 1)];
      return range(8, (x) => (line[left + x] >> bit) & 1).reduce((byte, value) => (byte << 1) | value, 0);
    });
    const key = bytes.join();
    if (!places.has(key)) places.set(key, tiles.push(bytes) - 1);
    return places.get(key) | (4 << 10);
  });
  if (tiles.length > 256) throw new Error(`${tiles.length} tiles around the screen`);
  return { tiles, map };
}
