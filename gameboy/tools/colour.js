// The colours, for the Game Boy Color: light walls on a dark castle.
//
// The background has eight palettes of four colours, and each tile of 8 x 8 dots uses one of them. A cell of the field is
// smaller than a tile, so all that can be in one has to do with the same four: 0 is what can be seen of the room, 1 the dark,
// 2 the walls, and 3 belongs to the snake alone. In the panel 1 is the paper, and 0 the frame and the signs.

import { Canvas } from './canvas.js';
import * as ending from './ending.js';
import * as pictures from './pictures.js';
import { castle, drawCastle, moon } from './rooms.js';

const range = (count, make) => Array.from({ length: count }, (_, i) => make(i));
export const mix = (a, b, part) => a.map((value, i) => Math.round(value * (1 - part) + b[i] * part));
/** Red, green and blue have 5 bits each. */
export const word = ([red, green, blue]) => red | (green << 5) | (blue << 10);

// --- The palettes -------------------------------------------------------------------------------------------------------------

const NIGHT = [1, 1, 6];
const PAPER = [1, 1, 5];
const INK = [31, 29, 22];
const GREEN = [8, 28, 6];
const GOLD = [31, 22, 6];
const RED = [28, 3, 3];
/** The dark, three colours for the room, and the walls */
export const ROOMS = [
  [[2, 3, 9], [6, 10, 20], [18, 17, 14], [9, 8, 15], [26, 28, 31]], // the gate: night, the moon, the arch
  [[4, 2, 7], [11, 6, 11], [4, 9, 19], [22, 11, 3], [30, 25, 18]], // the windows: stone, glass, candles
  [[3, 2, 8], [9, 7, 15], [21, 4, 8], [4, 9, 24], [28, 26, 31]], // the rose window: stone, ruby, sapphire
  [[5, 2, 1], [14, 7, 3], [5, 10, 9], [21, 13, 4], [31, 24, 13]], // the library: brown and green books, a candlestick
  [[1, 4, 5], [4, 11, 12], [18, 12, 3], [15, 6, 3], [31, 24, 10]], // the clockwork: iron, brass, copper
  [[1, 1, 6], [6, 7, 15], [18, 17, 14], [10, 5, 13], [25, 27, 31]], // the battlements: clouds, the moon, towers
]; // prettier-ignore
const roomPalettes = ([dark, first, second, third, wall]) => {
  const frame = mix(dark, wall, 0.45);
  return [
    ...[first, second, third].map((tone) => [tone, dark, wall, GREEN]),
    [mix(dark, wall, 0.36), dark, mix(dark, wall, 0.62), GREEN], // the floors between the mazes
    [frame, PAPER, INK, INK], // the panel: signs and numbers
    [mix(dark, wall, 0.6), PAPER, [29, 12, 2], GOLD], // the glass and the tower
    [frame, PAPER, RED, [8, 24, 5]], // apples
    [frame, PAPER, INK, [31, 20, 3]], // the stage
  ];
};
const [PAGE_INK, PAGE_WALL, PAGE_GOLD, PAGE_FRUIT] = [0, 1, 2, 3];
const PAGE = [
  [NIGHT, NIGHT, NIGHT, INK],
  [NIGHT, [17, 15, 22], [9, 8, 15], [3, 3, 9]], // the wall around it
  [NIGHT, NIGHT, NIGHT, GOLD],
  [NIGHT, NIGHT, [8, 24, 5], RED],
];
const page = (paletteAt) =>
  range(20 * 18, (i) => {
    const [column, row] = [i % 20, Math.floor(i / 20)];
    if (!row || row === 17 || !column || column === 19) return PAGE_WALL;
    return paletteAt(column, row);
  });
const golden = (...rows) => page((_, row) => (rows.includes(row) ? PAGE_GOLD : PAGE_INK));
/** What is written in which colour, on 20 x 18 tiles. The names are for the game. */
export const pages = {
  colours: PAGE,
  names: ['STORY', 'BUTTONS', 'LIST', 'RESULT', 'RECORD', 'MUSIC'],
  layouts: [
    page((column, row) => (row === 2 ? PAGE_GOLD : row === 4 && column > 12 && column < 16 ? PAGE_FRUIT : PAGE_INK)),
    page((column, row) => (column < 7 && row > 1 && row < 14 && row !== 9 ? PAGE_GOLD : PAGE_INK)),
    golden(2),
    golden(4, 7),
    golden(4, 7, 11),
    page((column, row) => (row === 1 || row === 11 ? PAGE_GOLD : column === 5 && row < 10 ? PAGE_FRUIT : PAGE_INK)),
  ],
};
export const SPRITE_PALETTES = {
  HEAD: [[12, 31, 8], [31, 31, 31], [1, 5, 3]],
  APPLE: [[29, 3, 3], [8, 24, 5], [31, 22, 20]],
  WORDS: [[2, 1, 6], [31, 29, 22], [31, 25, 6]],
  BODY: [[1, 7, 3], GREEN, GREEN],
  CLIMBER: [[31, 31, 31], [14, 31, 8], [1, 4, 3]],
  BATS: [[2, 1, 5], [2, 1, 5], [2, 1, 5]],
  CRUMBS: [[31, 31, 24], [31, 27, 12], [31, 22, 6]],
}; // prettier-ignore

// --- Which of its three palettes a tile of a room has ------------------------------------------------------------------------------

const near = (x, y, a, b, radius) => Math.hypot(x - a, y - b) < radius;
const zones = [
  (x, y) =>
    near(x, y, 86, 44, 17)
      ? 1
      : y > 106 || (Math.hypot(x - 59.5, y - 66) > 58 && y < 66) || Math.abs(x - 59.5) > 50
        ? 2
        : 0,
  (x, y) =>
    Math.abs(((x + 20) % 40) - 20) < 8 && y > 48 && y < 76
      ? 2
      : y > 8 && y < 104 && Math.abs((x % 40) - 20) < 14
        ? 1
        : 0,
  (x, y) => {
    const far = Math.hypot(x - 59.5, y - 56.5);
    const petal = Math.round(Math.atan2(y - 56.5, x - 59.5) / (Math.PI / 6));
    return far > 48 ? 0 : far < 13 || petal & 1 ? 1 : 2;
  },
  (x, y) => (x >= 40 && x < 80 ? 2 : [0, 1, 0, 0, 1][(Math.floor(y / 24) + (x > 60 ? 2 : 0)) % 5]),
  (x, y) =>
    near(x, y, 59.5, 45.5, 42) || (Math.abs(x - 60) < 9 && y > 80)
      ? 1
      : near(x, y, 8, 98, 30) || near(x, y, 114, 6, 24)
        ? 2
        : 0,
  (x, y) =>
    near(x, y, 69, 34, 26) ? 1 : (x < 26 && y > 18) || (x > 94 && y > 34) || (x > 28 && x < 44 && y > 54) ? 2 : 0,
];
/** For each room 15 rows of 16 tiles, of which the last is behind the panel */
export const zoneMaps = zones.map((zone) => range(15 * 16, (i) => zone((i % 16) * 8 + 4, (i >> 4) * 8 + 4)));
export const zoneOf = (room, x, y) => zones[room](x, y);

// --- The field ----------------------------------------------------------------------------------------------------------------------

const change = (canvas, shades) => {
  const result = new Canvas(canvas.width, canvas.height);
  return result.fill(0, 0, canvas.width, canvas.height, (x, y) => shades[Math.max(0, canvas.get(x, y))]);
};
export const cells = {
  empty: new Canvas(pictures.CELL_WIDTH, pictures.CELL_HEIGHT, 1),
  /** A green one: the only other colour there is. On a Game Boy Color it is behind a sprite of a red one. */
  apple: Canvas.from('1111 1331 3233 3333 1331'.split(' ')),
  brick: (canvas) => change(canvas, [2, 2, 2, 1]),
  snake: (canvas) => change(canvas, [1, 1, 1, 3]),
};
export const apple = Canvas.from(`
  ...2....
  ..2.....
  .1111...
  131111..
  111111..
  111111..
  .1111...
  ........`);

// --- The panel, the floors and the sprites: tiles with the same numbers as on the first Game Boy ------------------------------------

const draw = (rows) => Canvas.from(rows.split(' '));
export const heads = [
  '..333.. .31113. 3121213 3131313 3111113 .31113. ..333..',
  '..333.. .31113. 3123113 3111113 3123113 .31113. ..333..',
].map(draw);
/** After a crash its eyes are shut. */
export const dazed = [
  '..333.. .31113. 3111113 3331333 3111113 .31113. ..333..',
  '..333.. .31313. 3113113 3111113 3113113 .31313. ..333..',
].map(draw);
export const drawPanel = () => {
  const shades = pictures.drawPanel();
  const signs = [0, 3, 13, 15];
  return new Canvas(40, 144).fill(0, 0, 40, 144, (x, y) => {
    const shade = shades.get(x, y);
    if (x === 1 || x === 38) return 1;
    if (y >= 136) return shade === 2 ? 0 : 1;
    if (signs.includes(y >> 3) && (y & 7) < 7) return shade === 3 ? 0 : 2;
    return shade === 3 ? 0 : 1;
  });
};
export const drawSlab = () => change(pictures.drawSlab(), [1, 2, 0, 1]);
/** For the Super Game Boy, where the floors have the same colours as the field, and the light one belongs to the walls */
export const drawSimpleSlab = () => change(pictures.drawSlab(), [1, 0, 0, 1]);
export const simpleCounter = (canvas) => change(canvas, [0, 1, 3, 2]);
export const drawGlass = (level) =>
  new Canvas(8, 8).fill(0, 0, 8, 8, (x, y) => {
    if (x === 0 || x === 3 || x === 7) return 0;
    return x < 3 || y < 8 - level ? 1 : x === 4 ? 3 : 2;
  });
export const drawKeep = (keep) =>
  new Canvas(keep.width, keep.height).fill(
    0,
    0,
    keep.width,
    keep.height,
    (x, y) => ({ '-1': 1, 0: 3, 2: 1, 3: 0 })[keep.get(x, y)],
  );
export const drawCounter = (full, right) => {
  const canvas = new Canvas(8, 8, 1);
  if (right) canvas.fill(7, 0, 1, 8, 0);
  const x = right ? 0 : 1;
  const picture = Canvas.from('...3.. .2222. 222222 222222 222222 .2222.'.split(' '));
  return full ? canvas.draw(picture, x, 1) : canvas.fill(x + 2, 4, 2, 2, 0);
};
/** The palette of each tile in the panel */
export const panelPalettes = range(18 * 5, (i) => {
  const [row, column] = [Math.floor(i / 5), i % 5];
  if (row === 17) return 3;
  if (row === 16) return 7;
  return row < 5 || row > 12 ? 4 : column < 3 ? 5 : 6;
});

// --- Whole pictures: every dot has a name, and every tile the palette that comes closest ------------------------------------------------

export const distance = (a, b) => 2 * (a[0] - b[0]) ** 2 + 4 * (a[1] - b[1]) ** 2 + 3 * (a[2] - b[2]) ** 2;
/** Tiles of numbers from 0 to 3 as canvases, and the palettes for them */
function paint(palettes, colours, width, height, nameAt) {
  const tiles = [];
  for (let top = 0; top < height; top += 8) {
    for (let left = 0; left < width; left += 8) {
      const names = range(64, (i) => nameAt(left + (i & 7), top + (i >> 3)));
      const choices = palettes.map((palette, number) => {
        const nearest = {};
        let error = 0;
        for (const name of names) {
          const away = (colour) => distance(palette[colour], colours[name]);
          nearest[name] ??= [0, 1, 2, 3].reduce((best, colour) => (away(colour) < away(best) ? colour : best), 0);
          error += away(nearest[name]);
        }
        return { number, nearest, error };
      });
      const { number, nearest } = choices.reduce((best, choice) => (choice.error < best.error ? choice : best));
      tiles.push({ palette: number, canvas: new Canvas(8, 8).fill(0, 0, 8, 8, (x, y) => nearest[names[y * 8 + x]]) });
    }
  }
  return tiles;
}

// --- The title --------------------------------------------------------------------------------------------------------------------------

export const TITLE_COLOURS = {
  night: NIGHT, snake: [8, 27, 6], head: [15, 31, 8], dot: [2, 12, 5], white: [31, 31, 31], gold: [30, 22, 8], ground: [1, 1, 4],
  edge: [14, 10, 17], crag1: [12, 10, 16], crag2: [7, 5, 12], crag3: [2, 2, 7], stone1: [20, 19, 25], stone2: [11, 11, 19],
  stone3: [4, 4, 11], roof1: [14, 16, 29], roof2: [7, 8, 22], roof3: [3, 3, 12], window: [31, 21, 5], moon: [31, 30, 22],
  crater: [24, 22, 15], cloud1: [20, 12, 20], cloud2: [9, 5, 15], hill: [9, 5, 15], star: [25, 25, 31],
}; // prettier-ignore
const pick = (colours, names) => names.split(' ').map((name) => colours[name]);
const titlePalettes = [
  'night snake white dot',
  'night snake head roof2',
  'night stone1 stone2 window',
  'night roof2 stone1 cloud2',
  'night cloud2 cloud1 star',
  'moon crater cloud2 night',
  'ground white gold edge',
  'ground crag2 crag1 window',
].map((names) => pick(TITLE_COLOURS, names));
/** The middle of each roof, half its width, and the line where it ends, seen from the foot of the castle */
const TITLE_ROOFS = [[0, 6, -44], [-11, 4, -30], [11, 4.5, -34], [-20, 3.5, -20], [20, 3.5, -23], [-28, 3, -11], [28, 3, -13]]; // prettier-ignore
const GROUND = 118;

/** lines: where the words at the bottom are, as a canvas with 0 for the bright ones and 1 for the others */
export function titleName(logo, words) {
  const plain = new Canvas(160, 144);
  drawCastle(plain, GROUND);
  const snakes = new Canvas(160, 144, -1);
  pictures.drawLogo(snakes, logo);
  return (x, y) => {
    const [text, snake, shade] = [words.get(x, y), snakes.get(x, y), plain.get(x, y)];
    if (text >= 0) return text ? 'gold' : 'white';
    if (snake >= 0) return ['snake', 'head', 'dot', 'night'][snake];
    if (y >= GROUND) return y === GROUND ? 'edge' : 'ground';
    const [u, v] = [(x - 62) / 1.05, (y - GROUND + 16) / 1.05];
    const light = castle(u, v);
    if (light === 2) return 'window';
    if (light >= 0) {
      const crag = -6 + Math.abs(u) * 0.42 - 3 * Math.abs(Math.sin(u * 0.45)) - 2 * Math.abs(Math.sin(u * 0.21 + 1));
      if (v > crag) return `crag${shade}`;
      const inWall = ([middle, half, top]) => v >= top && Math.abs(u - middle) < half;
      const inRoof = ([middle, half, top]) => v < top && v > top - 24 && Math.abs(u - middle) < half + 1.5;
      return `${TITLE_ROOFS.some(inRoof) && !TITLE_ROOFS.some(inWall) ? 'roof' : 'stone'}${shade}`;
    }
    if (moon(x, y, 126, 95, 16)) return shade ? 'crater' : 'moon';
    if (y > GROUND - 7 - 3 * Math.abs(Math.sin((x * Math.PI) / 16))) return shade === 3 ? 'ground' : 'hill';
    if (shade === 3) return 'night';
    return y < 78 || !shade ? 'star' : `cloud${shade}`;
  };
}
export const paintTitle = (logo, words) => paint(titlePalettes, TITLE_COLOURS, 160, 144, titleName(logo, words));

// --- The ending. The head can be behind everything but colour 0 ----------------------------------------------------------------------------

export const ENDING_COLOURS = {
  night: NIGHT, star: [28, 28, 31], farlight: [26, 15, 3], far: [4, 5, 13], snake: [8, 27, 6], dot: [2, 12, 5], moon: [31, 30, 22],
  crater: [24, 22, 15], wall0: [26, 26, 31], wall1: [16, 16, 23], wall2: [8, 8, 15], window: [31, 22, 5], slate0: [21, 24, 31],
  slate1: [9, 13, 27], slate2: [4, 5, 17], brass: [28, 19, 6], gold: [30, 22, 8],
}; // prettier-ignore
/** Letters are 3 on 0, so the first palette writes in white and the last one in gold. */
export const GOLD_LETTERS = 7;
const endingPalettes = [
  'night far farlight star',
  'window wall0 wall1 wall2',
  'night snake wall1 wall2',
  'night slate1 slate2 wall0',
  'night snake slate1 slate2',
  'moon crater slate1 slate2',
  'moon night snake slate1',
  'night snake dot gold',
].map((names) => pick(ENDING_COLOURS, names));
export function endingName(withSnake) {
  const picture = withSnake ? ending.climbed : ending.bare;
  return (x, y) => {
    if (withSnake && ending.isSnake(x, y)) return ['snake', '', 'dot', 'night'][picture.get(x, y)];
    const shade = ending.bare.get(x, y);
    const part = ending.partAt(x, y);
    if (part === 'wall') return `wall${y < 140 && !shade ? 1 : shade}`; // the stones below the roof stand in front of the sky
    if (part) return part === 'slate' ? `slate${shade}` : part;
    if (ending.isMoon(x, y)) return shade ? 'crater' : 'moon';
    return ['star', 'farlight', 'far', 'night'][shade];
  };
}
export const paintEnding = (withSnake) =>
  paint(endingPalettes, ENDING_COLOURS, ending.WIDTH, ending.HEIGHT, endingName(withSnake));

/** Eight palettes for each room, for the pages, the title and the ending */
export const scenes = [...ROOMS.map(roomPalettes), [...PAGE, ...PAGE], titlePalettes, endingPalettes];
export const BLENDS = 8;
/** From each room to the next one */
export const blends = range(ROOMS.length - 1, (room) =>
  range(BLENDS, (step) =>
    scenes[room].map((palette, i) =>
      palette.map((one, j) => mix(one, scenes[room + 1][i][j], (step + 1) / (BLENDS + 1))),
    ),
  ),
);
