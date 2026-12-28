// The ending: the highest tower of the castle at night, and the snake that winds its way around it, up to the moon.
//
// The picture is a whole map of the Game Boy high, and the screen goes up in front of it. It is drawn twice, without the snake
// and with it. The game begins with the first one, and wherever the snake has come it takes the tile of the other.

import { climb, LEFT, RIGHT, UP } from '../../megadrive/tools/climb.js';
import { Canvas } from './canvas.js';
import { bay, bat, moon } from './rooms.js';

export const WIDTH = 160;
export const HEIGHT = 256;
const MIDDLE = 80;
const [TIP, EAVE, SHAFT] = [68, 124, 140]; // lines: where the roof begins, where it ends, and where the wall begins
const MOON = [80, 68, 28];

// --- The tower. It never is black, because the head disappears behind everything but black --------------------------------------

const roofHalf = (y) => 1.5 + ((y - TIP) / (EAVE - TIP)) ** 1.2 * 27;
const wrap = (value, size) => ((value % size) + size) % size;
/** The shade of a dot, or -1 */
function towerAt(px, y) {
  const x = px - MIDDLE + 0.5;
  const a = Math.abs(x);
  if (y >= TIP - 12 && y < TIP - 5) return a < 1 ? 2 : -1;
  if (y >= TIP - 5 && y < TIP) return a < [1, 2, 2, 2, 1][y - TIP + 5] ? (x < 0 ? 1 : 2) : -1;
  if (y < TIP) return -1;
  if (y < EAVE) {
    const half = roofHalf(y);
    if (a > half) return -1;
    if (x < 1.4 - half) return 0;
    // slates, lighter on the side of the moonlight
    const row = y >> 3;
    const u = wrap(px + (row & 1 ? 4 : 0), 8);
    const v = y & 7;
    if (v === 7 || (v === 6 && (u === 0 || u === 7))) return x > half * 0.3 && u > 5 ? 1 : 2;
    const light = -x / half;
    return light + (v < 2 ? 0.25 : 0) > bay(px, y) * 0.9 - 0.25 ? 1 : 2;
  }
  if (y < EAVE + 8) return a > 32 ? -1 : [0, 1, 1, 2, 2, 1, 2, 2][y - EAVE];
  if (y < SHAFT) return a > 28 ? -1 : wrap(px, 8) < 4 ? (wrap(px, 8) === 0 ? 0 : 1) : 2;
  if (a > 24) return -1;
  // a window with a light in it, every eight rows
  const v = wrap(y - 160, 64);
  if (v < 16 && a < 8) {
    const inside = v < 6 ? 6 - Math.hypot(Math.max(0, a - 0.5), 6 - v) : v > 13 ? -1 : 6 - a;
    if (inside > 1) return a < 1 || v === 8 ? 2 : 0;
    if (inside > 0 || v > 13) return v > 13 ? (v === 14 ? 0 : 2) : 2;
  }
  // stones, and the right side of the tower is in the shade
  const layer = y >> 3;
  const u = wrap(px + (layer & 1 ? 8 : 0), 16);
  if (u === 15 || (y & 7) === 7) return 2;
  if (x < -22) return 0;
  if (x > 8 && x < 16) return (px + y) & 1 ? 2 : 1;
  if (x > 16) return (y & 7) === 0 && u < 6 ? 1 : 2;
  return (y & 7) === 0 && x < 0 ? 0 : 1;
}

/** What a dot of the tower is, for those who have more than four shades: slate, brass, window, wall or nothing */
export function partAt(x, y) {
  const shade = towerAt(x, y);
  if (shade < 0) return '';
  if (y < TIP) return 'brass';
  if (y < EAVE + 8) return 'slate';
  const v = wrap(y - 160, 64);
  return y >= SHAFT && !shade && Math.abs(x - MIDDLE + 0.5) < 6 && v > 0 && v < 14 ? 'window' : 'wall';
}

// --- What is behind it ----------------------------------------------------------------------------------------------------------------

const STARS = [
  [10, 42],
  [34, 70],
  [139, 50],
  [124, 91],
  [20, 98],
  [148, 80],
  [44, 45],
  [150, 106],
];
/** The lower towers around it, at the sides of the screen: the middle, half the width, where the wall begins, and the roof */
const TOWERS = [
  [16, 9, 200, 40],
  [40, 4, 224, 24],
  [148, 9, 184, 40],
  [124, 4, 216, 24],
];
export const isMoon = (x, y) => moon(x + 0.5, y + 0.5, ...MOON) > 0;
function behind(x, y) {
  const shine = moon(x + 0.5, y + 0.5, ...MOON);
  if (shine) return shine === 1 ? 0 : 1;
  for (const [middle, half, top, roof] of TOWERS) {
    const across = x - middle + 0.5;
    const wide = y < top ? ((y - top + roof) / roof) * (half + 2) : half;
    if (y < top - roof || Math.abs(across) > wide) continue;
    if (y === top) return 1;
    if (half > 4 && y > top && wrap(y - top - 8, 32) < 8 && Math.abs(across) < 2) return 1;
    return y < top
      ? (x + y) & 1 || across < -wide * 0.4
        ? 2
        : 3
      : across < -half + 2
        ? 2
        : (x + (y >> 1) * 2) & 3
          ? 3
          : 2;
  }
  return STARS.some(([a, b]) => a === x && b === y) ? 0 : 3;
}

// --- The snake --------------------------------------------------------------------------------------------------------------------------

const solid = { width: WIDTH, height: HEIGHT, has: (x, y) => towerAt(x, y) >= 0 };
export const way = climb(solid, 30, 12, [
  [RIGHT, 5],
  [UP, 2],
  [LEFT, 1],
  [UP, 2],
]);
const SIDES = [
  [3.5, 0],
  [0, 3.5],
  [3.5, 7],
  [7, 3.5],
];
/** How far a dot of a cell is from the middle of the snake, which comes in at one side and leaves at another */
export function fromMiddle(x, y, sides) {
  let least = Infinity;
  for (const side of sides) {
    const [u, v] = [SIDES[side][0] - 3.5, SIDES[side][1] - 3.5];
    const along = Math.max(0, Math.min(1, ((x - 3.5) * u + (y - 3.5) * v) / 12.25));
    least = Math.min(least, Math.hypot(x - 3.5 - u * along, y - 3.5 - v * along));
  }
  return least;
}
const cells = new Map(way.slice(0, -1).map((cell) => [`${cell.x},${cell.y}`, cell]));
/** How far a dot is from the middle of the snake, or Infinity if it is not on the screen there */
function fromSnake(x, y) {
  const cell = cells.get(`${x >> 3},${y >> 3}`);
  if (!cell || (cell.behind && towerAt(x, y) >= 0)) return Infinity;
  return fromMiddle(x & 7, y & 7, [cell.from, cell.way]);
}
export const isSnake = (x, y) => fromSnake(x, y) < 3.3;
function drawSnake(canvas) {
  canvas.fill(0, 0, WIDTH, HEIGHT, (x, y) => {
    // light, with an edge, and with a dark spot in each cell
    const far = fromSnake(x, y);
    return far >= 3.3 ? -1 : far > 2.4 ? 3 : Math.hypot((x & 7) - 3.5, (y & 7) - 3.5) < 1 ? 2 : 0;
  });
}

const picture = () =>
  new Canvas(WIDTH, HEIGHT).fill(0, 0, WIDTH, HEIGHT, (x, y) => (towerAt(x, y) >= 0 ? towerAt(x, y) : behind(x, y)));
export const [bare, climbed] = [picture(), picture()];
drawSnake(climbed);

/** Its head, on its way up and to the left. As sprites, 1 is white. */
const HEAD = `
  ................
  ................
  .....333333.....
  ....32122123....
  ...3222222223...
  ...3222222223...
  ..331122221133..
  ..313122221313..
  ..331122221133..
  ..322222222223..
  ..322222222223..
  ...3222222223...
  ....33222233....
  .....311113.....
  ................
  ................`;
const up = Canvas.from(HEAD);
const turned = (canvas) => new Canvas(16, 16, -1).fill(0, 0, 16, 16, (x, y) => canvas.get(y, x));
const asleep = new Canvas(16, 16, -1)
  .draw(up, 0, 0)
  .fill(3, 6, 2, 3, (x, y) => (y === 7 ? 3 : 2))
  .fill(11, 6, 2, 3, (x, y) => (y === 7 ? 3 : 2));
/** Up, left, and up with its eyes closed: 2 x 2 tiles each */
export const heads = [up, turned(up), asleep];
const tongue = Canvas.from(`
  .1....1.
  ..1..1..
  ...11...
  ...11...
  ...11...
  ...11...
  ........
  ........`);
export const tongues = [tongue, new Canvas(8, 8, -1).fill(0, 0, 8, 8, (x, y) => tongue.get(y, x))];
export const bats = [
  bat,
  Canvas.from(`
  .....3.....
  ....333....
  .333333333.
  33..333..33
  3....3....3`),
].map((one) => new Canvas(16, 8, -1).draw(one, 2, 1));
