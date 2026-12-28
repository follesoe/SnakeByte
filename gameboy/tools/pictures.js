// All pictures of the game, drawn with the four shades of the Game Boy.

import { Canvas } from './canvas.js';
import { signs, write } from './letters.js';
import { drawCastle } from './rooms.js';

/** A cell of the field is 4 dots wide and 5 high, a little taller than wide, as on the Apricot. */
export const CELL_WIDTH = 4;
export const CELL_HEIGHT = 5;
export const FIELD_WIDTH = 120;
export const FIELD_HEIGHT = 120;
export const DOOR = 16;

export const UP = 0;
export const LEFT = 1;
export const DOWN = 2;
export const RIGHT = 3;
const STEP = [
  [0, -1],
  [-1, 0],
  [0, 1],
  [1, 0],
];

export const empty = new Canvas(CELL_WIDTH, CELL_HEIGHT);

export const apple = Canvas.from(`
  0020
  0330
  3133
  3333
  0330`);

/** The walls, by the original's numbers. 0 is not used, 5 is also the frame, 10 is a gate post. */
export const bricks = [
  '1111 1111 1111 1111 1111',
  '0000 0223 0223 2233 3333', // a stone
  '0002 2223 2033 2322 3333', // laid bricks
  '0000 2222 2332 2222 3333', // a plank
  '0000 0223 0333 2333 3333',
  '0002 0223 0233 2233 3333', // the frame
  '0000 2332 2332 2222 3333', // holes
  '0020 2322 3222 2223 3333', // stripes
  '0000 2323 3232 2323 3333', // checks
  '0000 2222 2222 2222 3333',
  '3333 3003 3003 3003 3333', // a gate post
].map((rows) => Canvas.from(rows.split(' ')));

/** The snake is 3 dots thick, so that there is light between two bends side by side. */
const MIDDLE_X = 1;
const MIDDLE_Y = 2;

function pathOf(ways) {
  const path = new Set();
  const add = (x, y) => path.add(`${x},${y}`);
  add(MIDDLE_X, MIDDLE_Y);
  for (const way of ways) {
    const [dx, dy] = STEP[way];
    for (let x = MIDDLE_X, y = MIDDLE_Y; x >= -1 && x <= CELL_WIDTH && y >= -1 && y <= CELL_HEIGHT; x += dx, y += dy)
      add(x, y);
  }
  return path;
}

function snakeCell(ways) {
  const cell = new Canvas(CELL_WIDTH, CELL_HEIGHT);
  const path = pathOf(ways);
  for (const at of path) {
    const [x, y] = at.split(',').map(Number);
    for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) cell.set(x + i, y + j, 3);
  }
  cell.set(MIDDLE_X, MIDDLE_Y, 0); // a light spot in each cell, so that one can count them
  return cell;
}

/** From one side to another. A body that turns back is never seen. */
export const body = Array.from({ length: 16 }, (_, i) => snakeCell([i >> 2, i & 3]));

/** The last cell, by the way it goes. */
export const tail = [
  '3330 3330 0300 0300 0000',
  '0000 3300 3333 3300 0000',
  '0000 0300 0300 3330 3330',
  '0000 0033 3333 0033 0000',
].map((rows) => Canvas.from(rows.split(' ')));

/** Heads are sprites, a little larger than a cell. The other two are these, turned over by the Game Boy. */
const HEAD_UP = `
  ..333..
  .31113.
  3101013
  3131313
  3111113
  .31113.
  ..333..`;
const HEAD_LEFT = `
  ..333..
  .31113.
  3103113
  3111113
  3103113
  .31113.
  ..333..`;
export const heads = [Canvas.from(HEAD_UP), Canvas.from(HEAD_LEFT)];

// --- The tower around the field: thick floors of stone with a shaft in them ------------------------------------------------

export const SLAB_HEIGHT = 24;
export function drawSlab() {
  const slab = new Canvas(FIELD_WIDTH, SLAB_HEIGHT);
  const stone = (x, y) => {
    const row = Math.floor(y / 6);
    const across = (x + (row % 2 ? 6 : 0)) % 12;
    const down = y % 6;
    if (down === 5 || across === 11) return 3;
    if (down === 0 || across === 0) return 1;
    return 2;
  };
  slab.fill(0, 0, FIELD_WIDTH, SLAB_HEIGHT, stone);
  const left = (DOOR - 1) * CELL_WIDTH;
  slab
    .fill(left - 4, 0, 12, SLAB_HEIGHT, 3)
    .fill(left - 3, 0, 2, SLAB_HEIGHT, 1)
    .fill(left + 5, 0, 2, SLAB_HEIGHT, 1);
  slab.fill(left, 0, CELL_WIDTH, SLAB_HEIGHT, 0);
  return slab;
}

// --- The panel: 5 tiles wide and 18 high, as in the games of 1989 ------------------------------------------------------------

export const PANEL_WIDTH = 40;
const frameOf = (x) => ({ 0: 3, 1: 1, 38: 1, 39: 3 })[x] ?? 0;

/** What never changes: the frame and the signs. The numbers and gauges between them are put there by the game. */
export function drawPanel() {
  const canvas = new Canvas(PANEL_WIDTH, 144).fill(0, 0, PANEL_WIDTH, 144, frameOf);
  const sign = (row, text) => {
    canvas.fill(2, row * 8, 36, 7, 3);
    write(canvas, signs, text, (PANEL_WIDTH + 1 - text.length * 6) >> 1, row * 8 + 1, { step: 6, shade: 0 });
  };
  sign(0, 'SCORE');
  sign(3, 'MAZE');
  sign(13, 'LIVES');
  sign(15, 'STAGE');
  canvas.fill(2, 17 * 8, 36, 1, 3).fill(0, 17 * 8 + 1, PANEL_WIDTH, 7, (x, y) => ((x + y) & 1 ? 2 : 3));
  return canvas;
}

/** A piece of the glass with the time: 0 to 8 dots of it are full. */
export function drawGlass(level) {
  return new Canvas(8, 8).fill(0, 0, 8, 8, (x, y) => {
    if (x < 3) return frameOf(x);
    if (x === 3 || x === 7) return 3;
    return y >= 8 - level ? (x === 4 ? 1 : 2) : 0;
  });
}

/** Four floors of the tower, of which the lower ones are lit. The top one of the tower only has two, and a roof. */
export function drawFloors(lit, top) {
  const canvas = new Canvas(16, 8);
  for (let floor = 0; floor < (top ? 2 : 4); floor++)
    canvas
      .fill(1, 6 - 2 * floor, 14, 1, 3)
      .fill(2, 7 - 2 * floor, 12, 1, floor < lit ? 0 : 2)
      .set(1, 7 - 2 * floor, 3);
  for (let floor = 0; floor < (top ? 2 : 4); floor++) canvas.set(14, 7 - 2 * floor, 3);
  if (top) canvas.fill(0, 3, 16, 1, 3).fill(0, 1, 16, 2, (x) => (x % 4 < 2 ? 3 : -1));
  return canvas;
}

const COUNTER = Canvas.from(`
  ...2..
  .3333.
  303333
  333333
  333333
  .3333.`);
/** One of the ten apples, on the left or on the right */
export function drawCounter(full, right) {
  const canvas = new Canvas(8, 8);
  if (right) canvas.fill(0, 0, 8, 8, (x) => frameOf(32 + x));
  const x = right ? 0 : 1;
  return full ? canvas.draw(COUNTER, x, 1) : canvas.fill(x + 2, 4, 2, 2, 1);
}

/** Four of these say how fast it goes. */
export const chevron = Canvas.from(`
  33....
  333...
  .333..
  ..333.
  .333..
  333...
  33....`);

// --- Small sprites -----------------------------------------------------------------------------------------------------------

/** After a crash */
export const dazed = [
  `
  ..333..
  .31113.
  3131313
  3313133
  3131313
  .31113.
  ..333..`,
  `
  ..333..
  .31313.
  3113113
  3131313
  3111113
  .31313.
  ..333..`,
].map((text) => Canvas.from(text));

export const tongues = ['3.3.....\n.3......\n.3......', '3.......\n.33.....\n3.......'].map((text) =>
  Canvas.from(text),
);

export const sparks = [
  '...3....\n...3....\n........\n33...33.\n........\n...3....\n...3....',
  '........\n.2...2..\n........\n...3....\n........\n.2...2..\n........',
  '........\n........\n...33...\n...33...\n........\n........\n........',
].map((text) => Canvas.from(text));

/** The snake in the shaft between two mazes */
export const straight = new Canvas(3, 8, 3);
straight.set(1, 2, 1);
straight.set(1, 6, 1);

export const arrow = Canvas.from(`
  ...3...
  ..333..
  .33333.
  3333333
  ..333..
  ..333..`);

/** Letters that fly over the field have a light edge, so that one can read them in front of a wall. */
export function withEdge(picture) {
  const canvas = new Canvas(8, 8, -1);
  for (let y = 0; y < 8; y++)
    for (let x = 0; x < 8; x++) {
      for (let j = -1; j <= 1; j++)
        for (let i = -1; i <= 1; i++) if (picture.get(x - 1 + i, y - 1 + j) === 3) canvas.set(x, y, 1);
    }
  return canvas.draw(picture, 1, 1);
}

// --- The pages: white paper on a wall of bricks -------------------------------------------------------------------------------------

export const PAGE_PARTS = {
  WALL_LEFT: 0,
  WALL_RIGHT: 1,
  TOP: 2,
  BOTTOM: 3,
  LEFT: 4,
  RIGHT: 5,
  TOP_LEFT: 6,
  TOP_RIGHT: 7,
  BOTTOM_LEFT: 8,
  BOTTOM_RIGHT: 9,
  LINE: 10,
  APPLE: 11,
  SNAKE: 12,
};
export function drawPageTiles() {
  // bricks of 16 x 4 dots
  const brick = (x, y) => {
    const across = (x + (y & 4 ? 8 : 0)) & 15;
    return (y & 3) === 3 || across === 15 ? 3 : (y & 3) === 0 || across === 0 ? 1 : 2;
  };
  const edge = (left, right, top, bottom) =>
    new Canvas(8, 8).fill(0, 0, 8, 8, (x, y) => {
      const outside = Math.max(left ? 4 - x : -9, right ? x - 3 : -9, top ? 4 - y : -9, bottom ? y - 3 : -9);
      return outside > 1 ? brick(x, y) : outside === 1 ? 3 : 0;
    });
  return [
    new Canvas(8, 8).fill(0, 0, 8, 8, brick),
    new Canvas(8, 8).fill(0, 0, 8, 8, (x, y) => brick(x + 8, y)),
    edge(0, 0, 1, 0),
    edge(0, 0, 0, 1),
    edge(1, 0, 0, 0),
    edge(0, 1, 0, 0),
    edge(1, 0, 1, 0),
    edge(0, 1, 1, 0),
    edge(1, 0, 0, 1),
    edge(0, 1, 0, 1),
    new Canvas(8, 8).fill(0, 3, 8, 1, 3).fill(0, 4, 8, 1, 1),
    new Canvas(8, 8).draw(COUNTER, 1, 1),
    new Canvas(8, 8).draw(heads[0], 0, 0),
  ];
}

// --- The title: snakes that spell the name of the game, above a tower at nightfall -----------------------------------------------

const LOGO_CELL = 5;
const LOGO_X = 5;
const LOGO_Y = 3;
const [HEAD, TAIL, BODY] = [188, 196, 204]; // the first characters of each kind in SNAKE.CHR

const BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
/** A shade between two shades, as a pattern of dots. */
const between = (level) => (x, y) => Math.floor(level(x, y) + (BAYER[(y & 3) * 4 + (x & 3)] + 0.5) / 16);

const LOGO_HEADS = [
  `
  ..33333..
  .3111113.
  300111003
  303111303
  300111003
  311111113
  311111113
  .3110113.
  ..31013..`,
  `
  ..33333..
  .3000113.
  310301113
  311111111
  311111100
  311111111
  310301113
  .3000113.
  ..33333..`,
].map((text) => Canvas.from(text));

export function drawLogo(canvas, logo) {
  const snakes = [];
  logo.forEach((row, top) =>
    row.forEach((code, left) => {
      if (code < TAIL || code >= BODY) return;
      let [x, y] = [left, top];
      let way = (code - TAIL) >> 1;
      const cells = [{ x, y, ways: [way] }];
      for (;;) {
        x += STEP[way][0];
        y += STEP[way][1];
        const next = logo[y][x];
        const from = (way + 2) & 3;
        if (next >= HEAD && next < TAIL) {
          snakes.push({ cells, head: { x, y, way } });
          return;
        }
        // the drawing does not say in which direction the snake goes through a cell
        const [a, b] = [(next - BODY) >> 3, ((next - BODY) >> 1) & 3];
        way = a === from ? b : a;
        cells.push({ x, y, ways: [from, way] });
      }
    }),
  );
  const middle = (cell) => [LOGO_X + cell.x * LOGO_CELL + 2, LOGO_Y + cell.y * LOGO_CELL + 2];
  for (const { cells, head } of snakes) {
    const stroke = (radius, shade) => {
      for (const cell of cells) {
        const [x, y] = middle(cell);
        for (const way of cell.ways) {
          const last = cell.ways.length === 1 ? 2 : 3;
          for (let i = 0; i < last; i++)
            canvas.fill(
              x + STEP[way][0] * i - radius,
              y + STEP[way][1] * i - radius,
              radius * 2 + 1,
              radius * 2 + 1,
              shade,
            );
        }
      }
    };
    stroke(2, 3);
    stroke(1, 0);
    // a pattern along the back
    cells.forEach((cell, i) => {
      const [x, y] = middle(cell);
      canvas.set(x, y, 2);
      const way = cell.ways.at(-1);
      if (i % 2) canvas.set(x + STEP[way][0], y + STEP[way][1], 2);
    });
    const [x, y] = middle(head);
    canvas.draw(LOGO_HEADS[head.way & 1], x - 4, y - 4, { flipX: head.way === RIGHT, flipY: head.way === DOWN });
  }
}

const TREE = Canvas.from(`
  ........333333..........
  .....3331111113333......
  ....3111221111111133....
  ...311221121113311113...
  ..31121111111133331113..
  ..312111331111333311223.
  .3111113333111133112223.
  .3112113333112111112223.
  311122113312211121122223
  31111221111211122112233.
  311111122111111112222223
  .3133111111221111222323.
  .3333211112211331122233.
  ..3332111111133331222233
  ..32221112211333322223..
  ...3222212221133222333..
  ....332222222222223.....
  ......3333222333333.....
  .........332223.........
  ..........32223.........
  ..........32123.........
  ..........32123.........
  ..........32123.........
  .........3221223........
  ........332112233.......`);

/** The tower with its floors and windows, and a snake that has wound itself around it. */
function drawTower(canvas, left, top, width, floors) {
  const height = floors * 6;
  for (let x = -2; x < width + 2; x += 5) canvas.fill(left + x, top - 4, 3, 4, 3); // battlements
  canvas.fill(left - 2, top - 2, width + 4, 4, 3).fill(left - 1, top - 1, width + 2, 1, 1);
  canvas.fill(left, top + 2, width, height, (x, y) => {
    const across = x - left;
    const down = (y - top - 2) % 6;
    if (across === 0 || across === width - 1 || down === 5) return 3;
    if (across < 5) return 1;
    return across > width - 6 ? 2 : (x + y) & 1 ? 1 : 2;
  });
  for (let floor = 0; floor < floors; floor++) {
    for (const across of [5, 12])
      canvas.fill(left + across, top + 3 + floor * 6, 2, 3, floor % 3 === (across === 5 ? 0 : 2) ? 0 : 3);
  }
  const band = (y) => {
    for (let i = -2; i < width + 2; i++) {
      const edge = i < 0 || i >= width ? 1 : 0;
      const dip = y + Math.round(i * 0.4);
      canvas.fill(left + i, dip + edge, 1, 5 - 2 * edge, 3);
      if (!edge) canvas.fill(left + i, dip + 1, 1, 3, (i + 40) % 4 === 0 ? 2 : 0);
    }
  };
  for (let y = top + 8; y < top + height - 12; y += 14) band(y);
}

export function drawTitle(logo) {
  const canvas = new Canvas(160, 144);
  drawCastle(canvas, 118);
  drawLogo(canvas, logo);
  return canvas;
}

export function drawOldTitle(logo) {
  const canvas = new Canvas(160, 144);
  const HORIZON = 104;
  const GROUND = 117;
  canvas.fill(
    0,
    0,
    160,
    GROUND,
    between((x, y) => (y < 40 ? 3 : Math.max(0, 3 - ((y - 40) / (HORIZON - 40)) * 3.2))),
  );
  for (const [x, y] of [
    [9, 47],
    [28, 2],
    [70, 41],
    [88, 1],
    [118, 2],
    [152, 12],
    [156, 38],
    [3, 20],
    [148, 47],
    [14, 57],
    [120, 44],
    [60, 2],
  ])
    canvas.set(x, y, 0);
  // hills
  canvas.fill(0, 0, 160, GROUND, (x, y) => (y > 104 - 7 * Math.sin(x / 19 + 0.6) - 3 * Math.sin(x / 8) ? 2 : -1));
  canvas.fill(0, 0, 160, GROUND, (x, y) => {
    const edge = 112 - 5 * Math.sin(x / 27 + 3.4);
    return y > edge ? 3 : y > edge - 1 ? 1 : -1;
  });
  drawTower(canvas, 139, 61, 19, 9);
  canvas.draw(TREE, 5, GROUND - 24);
  canvas.fill(0, GROUND, 160, 144 - GROUND, 3);
  drawLogo(canvas, logo);
  return canvas;
}
