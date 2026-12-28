/**
 * Draws everything the game shows on the Mega Drive, and writes it as C: src/art.c and src/art.h.
 *
 * All of it is made of tiles of 8 x 8 pixels with 15 colours and transparent. There is no paint program involved:
 * small things are drawn with letters below, and the rest is calculated.
 *
 *   node tools/draw-art.js
 */

import { writeFileSync } from 'node:fs';
import { climb, RIGHT, UP } from './climb.js';

const range = (n, f) => Array.from({ length: n }, (_, i) => f(i));
const clamp = (v, low, high) => Math.max(low, Math.min(high, v));

/** A picture of colour numbers. 0 is transparent. */
class Picture {
  constructor(width, height, paint = () => 0) {
    this.width = width;
    this.height = height;
    this.pixels = new Uint8Array(width * height);
    for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) this.pixels[y * width + x] = paint(x, y);
  }
  at(x, y) {
    return x < 0 || y < 0 || x >= this.width || y >= this.height ? 0 : this.pixels[y * this.width + x];
  }
  set(x, y, colour) {
    if (y < 0 || y >= this.height) return;
    this.pixels[y * this.width + (((x % this.width) + this.width) % this.width)] = colour;
  }
  map(paint) {
    return new Picture(this.width, this.height, (x, y) => paint(this.at(x, y), x, y));
  }
  /** Turned a quarter, so that up becomes left. */
  turned() {
    return new Picture(this.height, this.width, (x, y) => this.at(this.width - 1 - y, x));
  }
  /** The 8 x 8 tiles: row by row, or column by column as sprites want them. */
  tiles(columnsFirst = false) {
    const [w, h] = [this.width / 8, this.height / 8];
    const tile = (tx, ty) => range(64, (i) => this.at(tx * 8 + (i % 8), ty * 8 + (i >> 3)));
    return columnsFirst
      ? range(w * h, (i) => tile(Math.floor(i / h), i % h))
      : range(w * h, (i) => tile(i % w, Math.floor(i / w)));
  }
}

/** A picture drawn with letters: a dot is transparent, 1 to 9 and a to f are the colours. */
function drawn(...rows) {
  const width = rows[0].length;
  rows.forEach((row) => {
    if (row.length !== width) throw new Error(`This row is ${row.length} wide instead of ${width}: ${row}`);
  });
  return new Picture(width, rows.length, (x, y) => (rows[y][x] === '.' ? 0 : parseInt(rows[y][x], 16)));
}

// Up, left, down, right: the numbers the rules use
const SIDES = [
  [0, -1],
  [-1, 0],
  [0, 1],
  [1, 0],
];
const LIGHT = [-0.55, -0.83]; // from the upper left

// --- What goes into the video memory, and where ------------------------------------------------------------------

const tiles = [];
const names = [];
function add(name, list) {
  names.push([`TILE_${name}`, tiles.length]);
  tiles.push(...list);
}

// --- Palette 0: walls. Three ramps of four, a colour for shadows and one for sparks -------------------------------

const INK = 1;
const RAMP = { a: 2, b: 6, c: 10 };
const SHADOW = 14;
const SPARK = 15;

/** Eight kinds of brick, as many as the original has. The texture is a shade from 0 to 3. */
/** Weathered blocks. A letter is moss. Every other cell in a row is the mirror image, so that a block is two cells wide. */
const cut = (ramp, rows) => ({
  ramp,
  shade: (x, y) => ('0123'.includes(rows[y][x]) ? Number(rows[y][x]) : 1),
  stud: (x, y) => ({ m: 1, n: 2, o: 3 })[rows[y][x]] ?? 0,
});
const TEXTURES = [
  cut('a', ['00000000', '01111111', '01211111', '01111021', '01110111', '0m111111', '0nm11111', '0mnm1111']),
  cut('b', ['00000000', '01111112', '01211111', '01111111', '01110111', '01101111', '01111121', '01111111']),
  cut('a', ['00000000', '01111111', '01111121', '01121111', '01111111', '011111mm', '01111mnm', '011mmnnm']),
  { ramp: 'a', shade: (x, y) => [2, 2, 1, 1, 0, 1, 2, 3][(Math.abs(x - 3.5) + Math.abs(y - 3.5)) | 0] },
  // the frame: a carved sign in every block
  {
    ramp: 'b',
    shade: (x, y) =>
      Number(['22222220', '21111110', '21000110', '21011010', '21010010', '21011110', '21111110', '00000000'][y][x]),
  },
  { ramp: 'b', shade: (x, y) => [0, 1, 2, 2][(y + Math.floor(Math.abs(x - 3.5))) % 4] },
  {
    ramp: 'a',
    shade: (x, y) => {
      const far = Math.hypot(((x + (y & 4)) % 8) - 3.5, (y % 4) + 0.5);
      return far > 4.2 ? 0 : far > 3 ? 1 : 2;
    },
  },
  { ramp: 'b', shade: (x, y) => [0, 2, 2, 1][(x + y) % 4] },
];

/** A brick, by which of its neighbours are bricks too: 1 up, 2 left, 4 down, 8 right. */
function brick({ ramp, shade, stud }, mask) {
  const [up, left, down, right] = [1, 2, 4, 8].map((bit) => mask & bit);
  const colour = (level) => RAMP[ramp] + clamp(level, 0, 3);
  return new Picture(8, 8, (x, y) => {
    const corner = (free, dx, dy) => free && dx + dy < 1;
    if (corner(!up && !left, x, y) || corner(!up && !right, 7 - x, y)) return 0;
    if (corner(!down && !left, x, 7 - y) || corner(!down && !right, 7 - x, 7 - y)) return 0;
    if (!down && y === 7) return INK;
    if (!right && x === 7) return INK;
    if (!up && y === 0) return colour(3);
    if (!left && x === 0) return colour(3);
    if (!down && y === 6) return colour(0);
    if (stud?.(x, y)) return RAMP.c + stud(x, y);
    return colour(shade(x, y) + (!up && y === 1 ? 1 : 0));
  });
}

add('BLANK', [range(64, () => 0)]);
add(
  'WALL',
  TEXTURES.flatMap((texture) => range(16, (mask) => brick(texture, mask).tiles()[0])),
);

// The shadow of a wall on the floor: 1 below a wall, 2 to the right of one, 4 below and to the right.
// Every other pixel is see-through, which a television blends into half a shadow.
add(
  'SHADOW',
  range(
    8,
    (mask) =>
      new Picture(8, 8, (x, y) => {
        const depth = (mask & 1 && y < 3) || (mask & 2 && x < 2) || (mask & 4 && y < 3 && x < 2);
        return depth && ((x + y) & 1) === 0 ? SHADOW : 0;
      }).tiles()[0],
  ),
);

// The posts beside an open door, with a lamp, and the shaft that leads from one maze to the next
const post = drawn('.111111.', '1dcccba1', '1cffffa1', '1cfeefa1', '1bfeefa1', '1bffffa1', '1aaaaaa1', '.111111.');
add('POST', [post.map((c) => (c === 15 ? RAMP.a : c === 14 ? SPARK : c === 1 ? INK : c)).tiles()[0]]);
add('SHAFT', [
  new Picture(8, 8, (x, y) =>
    x === 7 ? INK : x === 6 ? RAMP.b : y % 4 === 3 ? RAMP.b : x === 0 ? RAMP.b + 3 : RAMP.b + 1 + (x < 3),
  ).tiles()[0],
  new Picture(8, 8, (x, y) =>
    x === 0 ? INK : x === 7 ? RAMP.b : y % 4 === 3 ? RAMP.b : x === 1 ? RAMP.b + 3 : RAMP.b + 1 + (x < 4),
  ).tiles()[0],
]);

// --- Palette 2: the snake and its food ------------------------------------------------------------------------------

const [BODY_INK, GREEN, YELLOW] = [1, 2, 6];

const pattern = (place, across, light) => {
  // a viper: golden diamonds along the back, and dark scales beside them
  const diamond = Math.abs(place - 4) / 2.9 + Math.abs(across) / 2.3;
  if (diamond < 0.5) return YELLOW + 1;
  if (diamond < 1) return YELLOW;
  if ((Math.floor(place) + Math.floor(across + 4)) % 2 === 0 && light < 0.3) return GREEN;
  return 0;
};
/**
 * One cell of the snake. It enters through one side and leaves through another; `flow` is how far the pattern has
 * moved along, and `tip` is where the tail ends, counted in pixels from the side where the snake comes in.
 */
function segment(from, to, flow, tip = -99) {
  const [fx, fy] = SIDES[from];
  const [tx, ty] = SIDES[to];
  const straight = fx === -tx && fy === -ty;
  return new Picture(8, 8, (px, py) => {
    const [x, y] = [px - 3.5, py - 3.5];
    let along, across, normal;
    if (straight) {
      along = 4 + x * tx + y * ty;
      normal = [-ty, tx];
      across = x * normal[0] + y * normal[1];
    } else {
      // a quarter of a circle around the corner between the two sides
      const [dx, dy] = [x - 4 * (fx + tx), y - 4 * (fy + ty)];
      const radius = Math.hypot(dx, dy);
      const angle = Math.atan2(Math.abs(dx * fx + dy * fy) > 0 ? -(dx * fx + dy * fy) : 0, -(dx * tx + dy * ty));
      along = (angle / (Math.PI / 2)) * 8;
      across = radius - 4;
      normal = [dx / radius, dy / radius];
    }
    const half = 4 * Math.min(1, Math.max(0, (along - tip) / 7)) ** 0.75;
    if (Math.abs(across) >= half) return 0;
    if (Math.abs(across) > half - 1) return BODY_INK;
    const light = (across / 4) * (normal[0] * LIGHT[0] + normal[1] * LIGHT[1]);
    const place = (((along - flow) % 8) + 8) % 8;
    const mark = pattern(place, across, light);
    if (mark) return mark;
    return GREEN + (light > 0.3 ? 3 : light > 0.02 ? 2 : light > -0.36 ? 1 : 0);
  }).tiles()[0];
}

const nothing = range(64, () => 0);
const ways = range(16, (i) => [i >> 2, i & 3]);
const bodyFrames = range(8, (flow) => ways.map(([from, to]) => (from === to ? nothing : segment(from, to, flow))));
const FIRST_TIP = -7;
const TIPS = 16;
const tailFrames = ways.map(([from, to]) =>
  range(TIPS, (i) => (from === to ? nothing : segment(from, to, FIRST_TIP + i - 4, FIRST_TIP + i))),
);
add('BODY', bodyFrames[0]); // replaced for every step of the way
add(
  'TAIL_LIVE',
  range(3, () => nothing),
); // the three cells the tail is in while it moves
add(
  'TAIL',
  range(4, (way) => segment((way + 2) & 3, way, 0, 4 - 3)),
);

const HEAD = [
  '................',
  '......1111......',
  '.....144431.....',
  '....14155131....',
  '....14555431....',
  '...1445544331...',
  '..114455443311..',
  '..1d14544431d1..',
  '..1dc145431cd1..',
  '.12111444311121.',
  '.14421474312431.',
  '.14442767324431.',
  '.12444373244321.',
  '..122446644221..',
  '...1224664221...',
  '....12277221....',
];
const mouth = [
  '....11....11....',
  '...1451..1431...',
  '...1478117431...',
  '...14b8888b31...',
  '...1448888431...',
  '...1444884331...',
  '..114455443311..',
];

const head = {
  calm: drawn(...HEAD),
  hungry: drawn(...mouth, ...HEAD.slice(mouth.length)),
  blinking: drawn(...HEAD.map((row) => row.replaceAll('d', '2'))),
  dead: drawn(...HEAD.map((row, y) => row.replaceAll('d', y & 1 ? 'b' : '1'))),
};
const both = (picture) => [...picture.tiles(true), ...picture.turned().tiles(true)];
add('HEAD', Object.values(head).flatMap(both)); // for each mood 4 tiles up and 4 to the left

const tongue = drawn('........', '..9..9..', '..99.9..', '...999..', '...99...', '...99...', '...99...', '...99...');
add('TONGUE', [...tongue.tiles(), ...tongue.turned().tiles()]);

const apple = drawn(
  ...['................', '.........11.....', '........1c111...', '....11.1c1431...', '...19911c1311...'],
  ...['..1ab999119981..', '..1bba99999981..', '..1ab999999981..', '..1a9999999881..', '..199999999881..'],
  ...[
    '..199999998881..',
    '...1999998881...',
    '...1199889811...',
    '.....111111.....',
    '................',
    '................',
  ],
);
add('APPLE', apple.tiles(true));
const smallApple = drawn(
  '....1c1.',
  '..111c1.',
  '.1a99981',
  '1ab99981',
  '1a999981',
  '19999881',
  '.199881.',
  '..1111..',
);
add('SMALL_APPLE', smallApple.tiles());

// Shadows of things that move: the hardware darkens what is below colour 15 of palette 3
const shade = (picture) => picture.map((c) => (c ? 15 : 0));
add('HEAD_SHADE', both(shade(head.calm)));
add('APPLE_SHADE', shade(apple).tiles(true));
// and lights up what is below colour 14: the light that falls through the exit, 32 x 32
add('BEAM', new Picture(32, 32, (x, y) => (Math.abs(x - 15.5) < 5 + y * 0.34 ? 14 : 0)).tiles(true));

// What flies off a bitten apple, and the sparkle of a new one
add('CRUMB', [
  ...drawn('........', '..1111..', '.19a981.', '.1a9981.', '.199881.', '..1111..', '........', '........').tiles(),
  ...drawn('........', '........', '...11...', '..1b91..', '..1981..', '...11...', '........', '........').tiles(),
  ...drawn('...b....', '...b....', '...7....', 'bb7b7bb.', '...7....', '...b....', '...b....', '........').tiles(),
  ...drawn('........', '........', '...b....', '..b7b...', '...b....', '........', '........', '........').tiles(),
]);
add(
  'ARROW',
  drawn(
    ...[
      '.......11.......',
      '......1771......',
      '.....177771.....',
      '....17777661....',
      '...1777776661...',
      '..177777766661..',
    ],
    ...[
      '.17777777666661.',
      '.11117777666111.',
      '....17777661....',
      '....17777661....',
      '....17777661....',
      '....11111111....',
    ],
    ...range(4, () => '................'),
  ).tiles(true),
);

// --- Palette 3: letters and the panel ---------------------------------------------------------------------------------

const PANEL = 2;
const PANEL_IN_PALETTE_2 = 15;

/** Seven rows for each character from the space to the underscore. The highest bit is the second pixel. */
const LETTERS = {
  '!': '18181818180018',
  "'": '18183000000000',
  '(': '0c18303030180c',
  ')': '30180c0c0c1830',
  '*': '00361c7f1c3600',
  '+': '0018187e181800',
  ',': '00000000181830',
  '-': '0000007e000000',
  '.': '00000000001818',
  '/': '03060c18306040',
  0: '1c266363633261',
  1: '0c1c0c0c0c0c3f',
  2: '3e63071e3c707f',
  3: '3f060c1e03633e',
  4: '0e1e36667f0606',
  5: '7e607e0303633e',
  6: '1e30607e63633e',
  7: '7f63060c181818',
  8: '3c62723c4f433e',
  9: '3e63633f03063c',
  ':': '00181800181800',
  '<': '0c183060301806',
  '=': '007e00007e0000',
  '>': '30180c060c1830',
  '?': '3e63070e1c001c',
  '@': '3c429991998142',
  A: '1c3663637f6363',
  B: '7e63637e63637e',
  C: '1e33606060331e',
  D: '7c66636363667c',
  E: '7f60607e60607f',
  F: '7f60607e606060',
  G: '1f30606763331f',
  H: '6363637f636363',
  I: '3f0c0c0c0c0c3f',
  J: '0303030303633e',
  K: '63666c787c6e67',
  L: '6060606060607f',
  M: '63777f7f6b6363',
  N: '63737b7f6f6763',
  O: '3e63636363633e',
  P: '7e6363637e6060',
  Q: '3e6363636f663d',
  R: '7e6363677c6e67',
  S: '3c66603e03633e',
  T: '3f0c0c0c0c0c0c',
  U: '6363636363633e',
  V: '636363773e1c08',
  W: '63636b7f7f7763',
  X: '63773e1c3e7763',
  Y: '3333331e0c0c0c',
  Z: '7f070e1c38707f',
  '^': '00004428102844',
  _: '0000000000007f',
  '&': '386c3876dccc76',
};
LETTERS['0'] = '1c26636363321c';
LETTERS['@'] = '3c4299a1a19942'; // the copyright sign

const FIRST_LETTER = 32;
const letterBits = range(64, (i) => {
  const rows = LETTERS[String.fromCharCode(FIRST_LETTER + i)] ?? '00000000000000';
  const wide = i === 32; // the copyright sign uses all eight columns
  return new Picture(8, 8, (x, y) =>
    y < 7 ? (parseInt(rows.slice(y * 2, y * 2 + 2), 16) >> ((wide ? 7 : 6) - x)) & 1 : 0,
  );
});

const WHITE = [6, 6, 6, 6, 6, 5, 5, 5];
const GOLD = [7, 7, 7, 8, 8, 8, 9, 9];
const lettered = (bits, colours, ground) =>
  bits.map((on, x, y) =>
    on ? colours[Math.floor((y * 8) / bits.height)] : bits.at(x - 1, y - 1) || bits.at(x, y - 1) ? 1 : ground,
  );
add(
  'WHITE',
  letterBits.flatMap((bits) => lettered(bits, WHITE, PANEL).tiles()),
);
add(
  'GOLD',
  letterBits.flatMap((bits) => lettered(bits, GOLD, PANEL).tiles()),
);
/** For letters without a panel behind them: with a black line all around. */
const outlined = (bits, colours) =>
  bits.map((on, x, y) => {
    if (on) return colours[Math.floor((y * 8) / bits.height)];
    for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) if (bits.at(x + dx, y + dy)) return 1;
    return 0;
  });
add(
  'FREE',
  letterBits.flatMap((bits) => outlined(bits, GOLD).tiles()),
);

/** Twice as large, with smooth slopes: a corner takes the colour of its two neighbours if they agree. */
const enlarged = (bits) =>
  new Picture(16, 16, (x, y) => {
    const [u, v] = [x >> 1, y >> 1];
    const beside = bits.at(u + (x & 1 ? 1 : -1), v);
    const above = bits.at(u, v + (y & 1 ? 1 : -1));
    const opposite = [bits.at(u - (x & 1 ? 1 : -1), v), bits.at(u, v - (y & 1 ? 1 : -1))];
    return beside === above && opposite[0] !== beside && opposite[1] !== above ? beside : bits.at(u, v);
  });
const shifted = (bits) => bits.map((_, x, y) => bits.at(x - 1, y - 1));
add(
  'BIG',
  letterBits.slice(33, 59).flatMap((bits) => outlined(shifted(enlarged(bits)), GOLD).tiles(true)),
);
// digits of double height for the score
add(
  'TALL',
  letterBits.slice(16, 26).flatMap((bits) => {
    const tall = new Picture(8, 16, (x, y) => (y < 14 ? bits.at(x, y >> 1) : 0));
    return lettered(tall, WHITE, PANEL).tiles();
  }),
);

// The panel: its ground, its edges, and lines across it
const panel = (paint) => new Picture(8, 8, paint).tiles()[0];
add('PANEL', [
  panel(() => PANEL),
  panel((x, y) => (y === 7 && x < 4 ? 1 : y === 0 && x > 0 && x < 4 ? 5 : [1, 5, 4, 3, 1, PANEL, PANEL, PANEL][x])), // left edge
  panel((x, y) => (y === 7 && x > 3 ? 1 : y === 0 && x > 3 && x < 7 ? 5 : [PANEL, PANEL, PANEL, 1, 5, 4, 3, 1][x])), // right edge
  panel((x, y) => [PANEL, PANEL, 3, 4, 5, 3, PANEL, PANEL][y]), // line
  panel((x, y) => (x < 4 ? [1, 4, 5, 4][x] : [PANEL, PANEL, 3, 4, 5, 3, PANEL, PANEL][y])), // line meets the left edge
  panel((x, y) => (x > 3 ? [4, 5, 4, 1][x - 4] : [PANEL, PANEL, 3, 4, 5, 3, PANEL, PANEL][y])),
  panel((x, y) => (y < 4 ? [1, 4, 5, 4][y] : y === 4 ? 3 : PANEL)), // top
  panel((x, y) => (y > 3 ? [3, 4, 5, 1][y - 4] : PANEL)), // bottom
  // corners: upper left, upper right, lower left, lower right
  ...[
    [0, 0],
    [1, 0],
    [0, 1],
    [1, 1],
  ].map(([right, low]) =>
    panel((x, y) => [1, 4, 5, 4, 3, PANEL, PANEL, PANEL][Math.min(right ? 7 - x : x, low ? 7 - y : y)]),
  ),
]);

// The time, as juice in a glass tube: green, yellow and red, each filled for 0 to 8 pixels
const JUICE = [
  [12, 11, 6],
  [9, 8, 7],
  [14, 10, 9],
];
add(
  'TUBE',
  JUICE.flatMap(([dark, plain, light]) =>
    range(9, (level) =>
      panel((x, y) => {
        if (x === 0 || x === 7) return PANEL;
        if (x === 1 || x === 6) return 5;
        const inside = 8 - y <= level;
        if (!inside) return x === 2 ? 4 : 3;
        if (8 - y === level && level < 8) return light;
        return [plain, light, plain, dark][x - 2];
      }),
    ),
  ),
);
// The tower of mazes is a castle: 30 floors of four pixels, lit from below. The pictures are for no floor, one floor and
// two floors lit in each tile; its right half is the mirror image of the left one.
const TOWER_ROWS = 15;
const outline = (y) =>
  y < 24 ? 0.6 + y * 0.24 : y < 28 ? 8 : y < 46 ? 6 : y < 50 ? 10 : y < 76 ? 8 : y < 80 ? 11 : y < 104 ? 9 : 15.6;
const crown = (y) => [24, 46, 76].some((top) => y >= top && y < top + 2);
// two slender turrets beside the lower floors
const turret = (across, y) =>
  y >= 74 && y < 86 ? Math.abs(across - 12.5) < (y - 73) * 0.26 : y >= 86 && y < 104 && across > 10 && across < 15.6;
const towerTiles = [],
  towerSeen = new Map();
const towerMap = range(3, (lit) =>
  range(TOWER_ROWS, (row) => {
    const half = range(2, (column) => {
      const tile = panel((x, y) => {
        const across = 15.5 - (column * 8 + x),
          down = row * 8 + y,
          on = y < 4 ? lit > 1 : lit > 0,
          wide = outline(down);
        if (across > wide)
          return !turret(across, down)
            ? PANEL
            : down < 86
              ? on
                ? 9
                : 3
              : across > 14 || across < 11 || down % 4 === 3
                ? 1
                : down % 8 === 5 && across < 13 && across > 11.9
                  ? on
                    ? 6
                    : 1
                  : on
                    ? 8
                    : 4;
        if (crown(down) && Math.floor(across / 2) % 2) return PANEL;
        if (across > wide - 1) return 1;
        if ((y & 3) === 3 && down > 28) return 1;
        const windows = down > 28 && (y & 3) === 1 && Math.floor(across) % 4 === 1 && across < wide - 3;
        if (on) return windows ? 6 : [7, 8, 9][Math.min(2, (y & 3) + (across > wide * 0.6 ? 1 : 0))];
        return windows ? 1 : across < wide * 0.35 ? 5 : across < wide * 0.75 ? 4 : 3;
      });
      const key = tile.join();
      if (!towerSeen.has(key)) {
        towerSeen.set(key, tiles.length + towerTiles.length);
        towerTiles.push(tile);
      }
      return towerSeen.get(key);
    });
    return [half[0], half[1], half[1] | 0x800, half[0] | 0x800];
  }),
);
add('TOWER', towerTiles);

// Icons with the ground of the panel, but in the colours of the snake
const onPanel = (picture) => picture.map((c) => c || PANEL_IN_PALETTE_2);
add('ICON_APPLE', onPanel(smallApple).tiles());
add('ICON_EATEN', onPanel(smallApple.map((c) => (c ? 14 : 0))).tiles()); // only its place is left
add('ICON_BIG_APPLE', onPanel(apple).tiles());
add('ICON_SNAKE', onPanel(head.calm).tiles());
// one lamp for each stage: green, yellow, orange, red. First dark, then lit
const lamp = (dark, plain, light) =>
  new Picture(16, 8, (x, y) => {
    const slant = x - (7 - y) / 2;
    if (slant < 1 || slant > 12 || y > 6) return PANEL;
    if (y === 6 || slant > 11 || slant < 2) return 1;
    return y === 0 ? light : y < 4 ? plain : dark;
  });
add(
  'LAMP',
  [lamp(3, 3, 4), lamp(12, 11, 7), lamp(9, 8, 7), lamp(14, 9, 8), lamp(14, 10, 9)].flatMap((p) => p.tiles()),
);

// --- Palette 1: the castle behind the mazes --------------------------------------------------------------------------------

const ROWS = 232; // of tiles, from the top of the world down to the ground
const COLUMNS = 64;
const world = new Picture(COLUMNS * 8, ROWS * 8);
const BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
const dither = (value, x, y) => Math.floor(value + BAYER[(x & 3) + 4 * (y & 3)] / 16);
let seed = 1983;
const random = () => (seed = (seed * 48271) % 2147483647) / 2147483647;
const rowOf = (row) => row * 8;

/** Copies a picture into the world, with its lower left corner in a tile, so that copies share their tiles. */
function stamp(picture, column, bottomRow, mirrored = false) {
  const top = rowOf(bottomRow) - picture.height;
  for (let y = 0; y < picture.height; y++) {
    for (let x = 0; x < picture.width; x++) {
      const colour = picture.at(mirrored ? picture.width - 1 - x : x, y);
      if (colour) world.set(column * 8 + x, top + y, colour);
    }
  }
}

const wrap = (v, n) => ((v % n) + n) % n;
const bay = (x, y) => BAYER[(x & 3) + 4 * (y & 3)] / 16;
/** Repeats a picture over the whole width of the world. */
const across = (picture, bottomRow, offset = 0) =>
  range((COLUMNS * 8) / picture.width, (i) => stamp(picture, (i * picture.width) / 8 + offset, bottomRow));
// A Gothic castle: the gate, the hall of windows, the arcade, the chapel, the library, the clockwork and the roof
const [K, S1, S2, S3, S4, C1, C2, C3, M1, M2, MOSS, RED, GOLD_, L1, L2] = range(15, (i) => i + 1);
const bands = [];
for (let y = 0; y < ROWS * 8; y++) for (let x = 0; x < COLUMNS * 8; x++) world.set(x, y, 0);
const hash = (a, b = 0) => {
  const v = Math.sin(a * 127.1 + b * 311.7) * 43758.5453;
  return v - Math.floor(v);
};

// Large blocks, two courses of them over and over, darker than anything in the maze
const cracks = [
  [
    [9, 1],
    [11, 4],
    [10, 7],
    [13, 10],
  ],
  [
    [25, 14],
    [23, 11],
    [24, 8],
  ],
];
const ashlar = new Picture(64, 64, (x, y) => {
  const course = y >> 4,
    along = wrap(x + (course & 1 ? 16 : 0), 64),
    block = along >> 5,
    [u, v] = [along & 31, y & 15];
  if (v === 15 || u === 31) return K;
  const which = course * 2 + block;
  if ((v === 14 || u === 30) && hash(u * 3 + v, which) < 0.6) return K;
  if ((u < 2 || u > 28) && (v < 2 || v > 12) && hash(which, u + v) < 0.45) return K; // worn corners
  if (v === 0 && hash(u >> 1, which + 7) < 0.8) return S2;
  if (u === 0 && hash(v >> 1, which + 3) < 0.6) return S2;
  const crack = which % 3 === 1 ? cracks[(which >> 1) & 1] : [];
  for (let i = 1; i < crack.length; i++) {
    const [[ax, ay], [bx, by]] = [crack[i - 1], crack[i]],
      t = by === ay ? 0 : (v - ay) / (by - ay);
    if (t >= 0 && t <= 1 && Math.round(ax + (bx - ax) * t) === u) return K;
  }
  if (which % 4 === 2 && hash(u >> 1, v + 40 * which) < 0.1) return S2;
  return hash(u + 32 * v, which + 11) < 0.025 ? K : S1;
});
for (let row = 232; row > 40; row -= 8) across(ashlar, row);

/** How far inside a pointed arch: its half width, the radius of its two arcs, and where they begin. */
const pointed = (x, y, a, radius, spring) =>
  y < spring ? radius - Math.hypot(Math.abs(x) + radius - a, y - spring) : a - Math.abs(x);
const moulding = (d, list) => list[Math.floor(d)];
/** Torn clouds at night. */
const torn = (x, y, much = 0) => {
  const f =
    Math.sin(x * 0.11 + y * 0.2 + 2 * Math.sin(y * 0.09)) +
    0.8 * Math.sin(x * 0.06 - y * 0.16 + 1.3) +
    0.4 * Math.sin(y * 0.42 + x * 0.05) +
    much +
    bay(x, y) * 0.5;
  return f > 1.75 ? C3 : f > 1.15 ? C2 : f > 0.45 ? C1 : 0;
};

const range2 = (list, x, y, bottom) => {
  // mountains, lit by the moon from the left
  let top = -1,
    side = 0;
  for (const [px, peak, slope] of list) {
    const h = peak - Math.abs(x - px) * slope;
    if (h > top) {
      top = h;
      side = x - px;
    }
  }
  const depth = y - (bottom - top);
  if (depth < 0) return 0;
  const jag = ((y * 5 + (y >> 2) * 3) % 7) - 3;
  return side + jag < 0 && depth < 26 + bay(x, y) * 10 ? M2 : M1;
};

// The hall: tall windows with tracery, and the mountains outside
const window1 = new Picture(64, 144, (px, y) => {
  const x = px - 31.5,
    d = pointed(x, y, 32, 50, 50);
  if (d < 0) return 0;
  if (y >= 134) return y === 134 ? S4 : y < 138 ? S3 : y === 138 ? K : y < 142 ? (d > 2 ? S2 : 0) : d > 2 ? K : 0; // the sill
  if (d < 8) return moulding(d, [K, S3, S2, S1, K, S2, S3, K]);
  // two lights and a rose of four leaves
  const cx = Math.abs(x) - 11.2,
    light = pointed(cx, y, 10, 17, 66);
  const [rx, ry] = [Math.abs(x), Math.abs(y - 37)];
  const leaf = Math.min(Math.hypot(rx - 4.4, ry), Math.hypot(rx, ry - 4.4)) < 4.6;
  const rose = Math.hypot(rx, ry) < 12;
  if (!leaf && !(light > 1.5 && y > 48))
    return leaf || light > 0 || (rose && Math.hypot(rx, ry) > 10.4) ? S3 : light > -1.2 || rose ? S2 : S1;
  if (y > 60 && (y - 60) % 24 === 0) return K; // iron bars
  return (
    range2(
      [
        [4, 44, 1.1],
        [30, 30, 0.9],
        [50, 58, 1.3],
      ],
      px,
      y,
      134,
    ) || torn(px, y)
  );
});
const course = new Picture(32, 8, (x, y) => [S4, S3, S2, K, S2, (x & 7) < 5 ? S1 : K, (x & 7) < 4 ? S1 : K, K][y]);
const sconce = drawn(
  '.......d........',
  '......ddd.......',
  '......dfd.......',
  '.....dffd.......',
  '.....dffd.......',
  '......dfd.......',
  '.......4........',
  '......444.......',
  '......555.......',
  '......444.......',
  '......444.......',
  '...4..444..4....',
  '....44444444....',
  '......222.......',
  '.......2........',
  '................',
);
for (const column of [1, 11, 21, 31, 41, 51]) stamp(window1, column, 198);
for (const column of [9, 19, 29, 39]) stamp(sconce, column, 191);
across(course, 199);
across(course, 178);

// The arcade: round columns, and the night behind them
const arcade = new Picture(48, 96, (px, y) => {
  const x = px - 23.5,
    d = pointed(x, y, 24, 30, 34);
  if (y >= 92) return [S4, S3, S2, K][y - 92];
  if (y >= 32 && Math.abs(x) >= 17) {
    // half a column on each side
    const u = 24 - Math.abs(x);
    if (y < 40) return [S4, S3, S2, K, S3, S2, K, S1][y - 32] ?? 0;
    if (y > 85) return u < 7 ? [S3, S2, S1, S3, S2, K][y - 86] : 0;
    return u > 5 ? 0 : u > 4 ? K : u < 1.6 ? S3 : u < 3 ? S2 : S1;
  }
  if (d < 0 || (d < 7 && y < 34)) return moulding(Math.max(0, d), [K, S3, S3, S2, K, S2, K]);
  return (
    range2(
      [
        [2, 26, 0.7],
        [27, 34, 1],
      ],
      px,
      y,
      92,
    ) || torn(px + 60, y + 30, -0.1)
  );
});
for (const column of [0, 6, 12, 18, 24, 30, 36]) stamp(arcade, column, 175);

// The chapel: a rose window between narrow ones
const GLASS = [
  [RED, L1],
  [M2, C3],
];
const rose = new Picture(128, 128, (px, py) => {
  const [x, y] = [px - 63.5, py - 63.5],
    far = Math.hypot(x, y);
  if (far > 63.5) return 0;
  if (far > 55) return moulding(63.5 - far, [K, S3, S2, S1, K, S2, S3, S2, K]);
  const turn = (Math.atan2(y, x) / (2 * Math.PI)) * 12,
    petal = Math.round(turn),
    off = ((turn - petal) / 12) * 2 * Math.PI;
  const [glass, bright] = GLASS[Math.abs(petal) & 1];
  if (far < 13)
    return far < 3 ? GOLD_ : far < 9.5 ? (far > 8 ? S1 : bay(px, py) < 0.4 ? GOLD_ : RED) : far < 11 ? S2 : S3;
  // twelve petals with round ends, and small round panes between their tips
  const side = Math.abs(off) * far,
    along = far - 14;
  const half = far > 43 ? Math.sqrt(Math.max(0, 9.5 ** 2 - (far - 43) ** 2)) : 1.2 + along * 0.285;
  if (along > 0 && side < half - 1.6)
    return far > 47
      ? K
      : side < half * 0.35 && bay(px, py) < 0.55 && far > 24
        ? bright
        : Math.floor(far) % 9 === 0
          ? K
          : glass;
  if (along > 0 && side < half) return S2;
  const between = ((turn + 0.5 - Math.floor(turn + 0.5) - 0.5) / 12) * 2 * Math.PI;
  const edge = ((Math.abs(turn - petal) - 0.5) / 12) * 2 * Math.PI * far;
  if (Math.hypot(edge, far - 51) < 2.6) return C2;
  return between === 99 ? 0 : S1;
});
stamp(rose, 7, 158);
const pane = new Picture(24, 112, (px, y) => {
  const x = px - 11.5,
    d = pointed(x, y, 12, 20, 20);
  if (d < 0) return 0;
  if (y > 107) return [S4, S3, S2, K][y - 108];
  if (d < 4) return moulding(d, [K, S3, S2, K]);
  const a = wrap(px + y, 8),
    b = wrap(px - y + 1, 8);
  if (a === 0 || b === 0) return K;
  const lozenge = (Math.floor((px + y) / 8) + 2 * Math.floor(y / 32)) & 3;
  return [RED, C2, M2, MOSS][lozenge];
});
for (const column of [2, 25, 32, 36]) stamp(pane, column, 157);
across(course, 160);

// The great hall: the windows again, with the red banners of the house between them
const banner = new Picture(32, 104, (px, y) => {
  const x = Math.abs(px - 15.5);
  if (y < 3) return x < 15.5 ? [S4, S3, K][y] : 0;
  const end = 101 - Math.abs(x - 7) * 1.3; // two points
  if (x > 14 || y > end) return 0;
  if (x > 12.5 || y > end - 2) return GOLD_ && (y + px) % 3 ? L1 : RED;
  const fold = Math.sin(x * 0.85 + 0.6);
  // a snake that bites its tail
  const ring = Math.hypot(x, (y - 38) * 0.95);
  if (ring > 6 && ring < 9.2 && !(px > 15 && y < 38 && Math.abs(px - 18 + (y - 30)) < 1.5))
    return ring > 8.2 ? L1 : GOLD_;
  if (y > 52 && y < 72 && x < 1) return GOLD_;
  return fold < -0.35 - bay(px, y) * 0.5 ? K : RED;
});
for (const column of [1, 15, 29]) stamp(window1, column, 138);
for (const column of [10, 24, 38]) stamp(banner, column, 136);
across(course, 139);
across(course, 119);

// The library: books up to the ceiling
const shelf = (() => {
  const picture = new Picture(48, 120, (x, y) => (y % 24 === 21 ? S3 : y % 24 === 22 ? S2 : K));
  for (let level = 0; level < 5; level++) {
    for (let x = 1; x < 46;) {
      const wide = 3 + Math.floor(hash(x, level + 1) * 3),
        high = 12 + Math.floor(hash(x, level + 5) * 7),
        skin = [RED, M1, MOSS, S1, C1, S1, RED, S2][Math.floor(hash(x, level + 9) * 8)];
      if (hash(x, level + 17) < 0.12) {
        x += 4;
        continue;
      }
      for (let i = 0; i < wide && x + i < 47; i++)
        for (let j = 0; j < high; j++) {
          picture.set(
            x + i,
            level * 24 + 20 - j,
            i === wide - 1
              ? K
              : wide > 3 && i > 0 && (j === high - 3 || j === 3)
                ? L1
                : i === 0 && skin === S1
                  ? S2
                  : skin,
          );
        }
      x += wide;
    }
  }
  return picture;
})();
const candles = drawn(
  '...d........d........d..',
  '..dfd......dfd......dfd.',
  '..dfd......dfd......dfd.',
  '...d........d........d..',
  '...4........4........4..',
  '...4........4........4..',
  '..444......444......444.',
  '...3........3........3..',
  '...3........3........3..',
  '...33.......3.......33..',
  '....333.....3.....333...',
  '......333...3...333.....',
  '........3333333333......',
  '...........232..........',
  '...........232..........',
  '...........232..........',
);
const niche = new Picture(48, 120, (px, y) => {
  const x = px - 23.5,
    d = pointed(x, y - 4, 21, 32, 30);
  if (d < 0 || y > 116) return y > 116 ? [S3, S2, K][y - 117] : (y & 7) === 7 ? K : S1;
  if (d < 6) return moulding(d, [K, S3, S2, S1, K, S2]);
  const cx = px - 12,
    cy = y - 34;
  const c = candles.at(cx, cy);
  if (c) return c;
  if (cy >= 16 && y < 108 && cx > 10 && cx < 14) return cx === 12 ? S3 : S2;
  if (y >= 108 && Math.abs(cx - 12) < (y - 106) * 1.4) return y & 1 ? S2 : S3;
  const glow = Math.min(...[3, 12, 21].map((at) => Math.hypot(cx - at, cy - 2)));
  return glow < 10 && 0.8 - glow / 12 > bay(px, y) ? RED : K;
});
const post1 = new Picture(8, 120, (x) => (x === 0 || x === 7 ? K : [S2, S3, S2, S1, S1, S1][x - 1]));
[1, 8, 15, 22, 29, 36].forEach((column, i) => {
  stamp(i % 3 === 1 ? niche : shelf, column, 116);
  stamp(post1, column - 1, 116);
});
across(course, 100);
across(course, 117);

// The clock, and the wheels that drive it
const dial = new Picture(112, 112, (px, py) => {
  const [x, y] = [px - 55.5, py - 55.5],
    far = Math.hypot(x, y);
  if (far > 55.5) return 0;
  if (far > 48) return moulding(55.5 - far, [K, S3, S4, S3, S2, S1, K, K]);
  const turn = (Math.atan2(y, x) / (2 * Math.PI)) * 12,
    off = (Math.abs(turn - Math.round(turn)) / 12) * 2 * Math.PI * far;
  const hour = Math.abs(Math.round(turn));
  if (far > 34 && far < 45 && off < (hour % 3 === 0 ? 2.6 : 1.1)) return hour % 3 === 0 && off < 0.8 ? K : L1;
  if (far > 45.5 && far < 47) return S2;
  if (far > 31 && far < 32.2) return S2;
  if (far < 4.5) return far < 2.5 ? K : GOLD_;
  const hand = (angle, length, wide) => {
    const [c, s] = [Math.cos(angle), Math.sin(angle)],
      along = x * c + y * s,
      side = Math.abs(-x * s + y * c);
    return along > 0 && along < length && side < (along > length - 9 ? (length - along) * 0.45 : wide);
  };
  if (hand(-Math.PI / 2 - 0.02, 41, 1.2) || hand(-Math.PI / 2 - 0.52, 27, 1.8)) return GOLD_;
  return far < 31 && bay(px, py) < 0.12 ? K : S1;
});
const gear = (size, teeth, spokes) =>
  new Picture(size, size, (px, py) => {
    const middle = size / 2 - 0.5,
      [x, y] = [px - middle, py - middle],
      far = Math.hypot(x, y),
      angle = Math.atan2(y, x),
      R = size / 2;
    const tooth = Math.cos(angle * teeth) > -0.1,
      edge = R - (tooth ? 0.5 : 5.5);
    if (far > edge) return 0;
    if (far > edge - 1.2) return K;
    if (far > R - 8) return MOSS;
    if (far > R - 9.2) return S3;
    if (far > R - 14) return far > R - 10.4 ? RED : MOSS;
    if (far > R - 15) return K;
    if (far < 8) return far < 3 ? K : far < 6.5 ? MOSS : S3;
    if (Math.cos(angle * spokes) > 1 - 11 / far) return Math.cos(angle * spokes) > 1 - 3 / far ? S2 : MOSS;
    return K;
  });
const [large, middling, little] = [gear(96, 24, 4), gear(64, 16, 4), gear(48, 12, 4)];
stamp(middling, 0, 88);
stamp(little, 1, 80);
stamp(middling, 22, 90);
stamp(little, 23, 81);
stamp(large, 29, 92);
stamp(dial, 8, 93);
const chain = drawn('..4444..', '.43..34.', '.43..34.', '.43..34.', '..4444..', '...43...', '...43...', '...43...');
for (let row = 50; row < 79; row++) for (const column of [16, 28]) stamp(chain, column, row);
stamp(large, 1, 74);
stamp(middling, 13, 67);
stamp(large, 20, 76);
stamp(large, 34, 72);
stamp(little, 6, 58);
stamp(large, 13, 58);
stamp(middling, 25, 62);
stamp(middling, 32, 58);
stamp(little, 1, 52);
stamp(little, 25, 52);
across(course, 77);

// The roof: battlements, spires, and the moon
for (let y = 0; y < 45 * 8; y++) for (let x = 0; x < COLUMNS * 8; x++) world.set(x, y, 0);
const sparkle = [
  drawn('........', '........', '...e....', '........', '........', '........', '........', '........'),
  drawn('........', '......8.', '........', '........', '.e......', '........', '........', '........'),
  drawn('........', '...8....', '..8f8...', '...8....', '........', '........', '........', '........'),
];
for (let row = 4; row < 36; row++)
  for (let i = 0; i < 4; i++) stamp(sparkle[Math.floor(random() ** 1.6 * 3)], Math.floor(random() * COLUMNS), row);
const seas = [
  [32, 30, 12],
  [58, 26, 9],
  [52, 50, 12],
  [30, 60, 8],
  [68, 46, 6],
  [42, 74, 7],
];
const moon1 = new Picture(96, 96, (x, y) => {
  const far = Math.hypot(x - 47.5, y - 47.5);
  if (far > 46) return 0;
  const sea = Math.max(...seas.map(([cx, cy, r]) => 1 - Math.hypot(x - cx, y - cy) / r));
  return sea > 0.12 + bay(x, y) * 0.3 || far > 44.5 ? L1 : L2;
});
stamp(moon1, 13, 17);
const bat = drawn(
  '................',
  '1......11......1',
  '.11..1.11.1..11.',
  '.11111111111111.',
  '..111111111111..',
  '..1.11111111.1..',
  '.......11.......',
  '................',
);
stamp(bat, 21, 9);
stamp(bat, 26, 12);
stamp(bat, 16, 14);
const veil = new Picture(256, 40, (x, y) => {
  const edge = Math.sin((x * Math.PI) / 128) * 5 + Math.sin((x * Math.PI) / 32 + 1) * 3,
    body = y - 14 - edge;
  if (body < 0 || y > 34 + edge * 0.6) return 0;
  return body < 2 ? C3 : body < 5 + bay(x, y) * 5 ? C2 : (34 + edge * 0.6 - y) / 6 > bay(x, y) ? C1 : 0;
});
stamp(veil, 0, 19);
stamp(veil, 32, 19);
const spire = (columns, rows, roof) => {
  const [w, h] = [columns * 8, rows * 8],
    half = w / 2 - 4;
  return new Picture(w, h, (px, y) => {
    const x = px - w / 2 + 0.5,
      a = Math.abs(x);
    if (y < 8) return a < 1 ? S3 : y > 2 && y < 5 && a < 3 ? S3 : 0;
    if (y < roof) {
      // a slender roof of slate
      const wide = ((y - 8) / (roof - 8)) ** 1.15 * (half + 3);
      if (a > wide) return 0;
      if (a > wide - 1) return K;
      return (y & 7) === 7 ? K : x < -wide * 0.25 ? M2 : (y & 7) === 0 ? M2 : M1;
    }
    if (y < roof + 8) return a > half + 3 ? 0 : [S4, S3, K, S2, S2, S1, (px & 7) < 4 ? S1 : K, K][y - roof];
    if (a > half) return 0;
    if (a > half - 1) return K;
    const v = (y - roof - 8) % 48;
    const slit = pointed(x, v, 3, 5, 14);
    if (slit > 0 && v < 32) return slit > 1 ? (v > 30 || v % 6 === 5 ? S3 : GOLD_) : S2;
    return (y & 7) === 7 || (px + (y & 8 ? 8 : 0)) % 16 === 0 ? K : x < -half * 0.4 ? S2 : S1;
  });
};
stamp(spire(6, 26, 96), 2, 42);
stamp(spire(4, 17, 64), 10, 42);
stamp(spire(6, 20, 96), 24, 42);
stamp(spire(4, 17, 64), 20, 44, true);
stamp(spire(6, 26, 96), 34, 42);
const merlon = new Picture(32, 32, (x, y) => {
  if (y < 16 && x > 19) return 0;
  const top = x > 19 ? 16 : 0;
  if (y === top) return S4;
  if (y === top + 1) return S3;
  if (y < 16 && (x === 0 || x === 19)) return K;
  if (y === top + 2) return K;
  return (y & 7) === 7 || (x + (y & 8 ? 8 : 0)) % 16 === 3 ? K : (y & 7) === 0 ? S2 : S1;
});
across(merlon, 43);
across(ashlar, 48);
across(
  new Picture(32, 16, (x, y) => {
    const d = pointed((x & 15) - 7.5, y - 2, 8, 9, 9);
    return y < 2 ? [S3, K][y] : d > 2.4 ? K : d > 1 ? S2 : S1;
  }),
  45,
);
// clouds that drift, high up
const long = new Picture(256, 24, (x, y) =>
  // none of them at the sides, where the picture meets itself
  torn(
    x,
    y * 1.6 + 8,
    0.45 -
      Math.abs(y - 12) / 7 +
      0.4 * Math.sin((x * Math.PI) / 128) -
      2.5 * Math.max(0, 1 - Math.min(x, 255 - x) / 28),
  ),
);
stamp(long, 0, 4);
stamp(long, 32, 4);
bands.push([0, 3, 6]);

// The gate: two great arches, and the castle in the moonlight
const [TOP, WIDE, HIGH] = [202, 320, 240];
const towers = [
  // middle, half its width, its top and the height of its roof
  [70, 7, 96, 34],
  [84, 10, 62, 46],
  [98, 7, 84, 30],
  [112, 8, 108, 26],
  [54, 6, 118, 22],
  [126, 5, 126, 18],
];
const castle = (x, y) => {
  let colour = 0;
  if (y > 128 + Math.abs(((x >> 2) & 1) * 3) && x > 40 && x < 130) colour = M1; // the walls between the towers
  for (const [cx, half, top, roof] of towers) {
    const dx = x - cx;
    if (y >= top - roof && y < top && Math.abs(dx) <= ((y - top + roof) / roof) ** 1.2 * (half + 2))
      colour = dx < -1 ? M2 : M1;
    else if (y >= top && y < top + 3 && Math.abs(dx) <= half + 1) colour = dx < 0 ? S3 : M2;
    else if (y >= top + 3 && Math.abs(dx) <= half) {
      colour = dx < -half * 0.45 ? M2 : dx > half - 1 ? K : M1;
      const [u, v] = [Math.round(dx) + 8, y - top - 7];
      if (v >= 0 && v % 11 < 3 && (u === 6 || u === 10) && hash(cx + u, Math.floor(v / 11)) < 0.55)
        colour = v % 11 === 0 ? RED : GOLD_;
    }
  }
  // the rock it stands on
  const crag = 148 + Math.abs(x - 84) * 0.55 + 5 * Math.sin(x * 0.35) + 3 * Math.sin(x * 0.9);
  if (y > crag) colour = y < crag + 9 + 6 * Math.sin(x * 0.5) && Math.sin(x * 0.6 + y * 0.2) > 0 ? M2 : M1;
  return colour;
};
const [mx, my] = [236, 74];
const branch = (x, y) => {
  // a dead tree
  const limbs = [
    [262, 232, 258, 176, 4],
    [258, 180, 240, 150, 2.4],
    [258, 184, 278, 148, 2.4],
    [240, 150, 226, 142, 1.3],
    [243, 155, 240, 134, 1.3],
    [272, 159, 290, 146, 1.3],
    [226, 142, 216, 146, 0.8],
  ];
  return limbs.some(([ax, ay, bx, by, w]) => {
    const [dx, dy] = [bx - ax, by - ay],
      t = clamp(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0, 1);
    return Math.hypot(x - ax - dx * t + Math.sin(y * 0.5) * 0.6, y - ay - dy * t) < w * (1 - 0.45 * t);
  });
};
const gate = new Picture(WIDE, HIGH, (px, y) => {
  const x = wrap(px, 160) - 79.5,
    spring = 118,
    d = pointed(x, y, 79.5, 128, spring);
  if (d < 0) return ashlar.at(px & 63, (y + TOP * 8) & 63);
  if (y >= 220) {
    // a parapet with openings like leaves
    if (y < 224) return [S4, S3, S2, K][y - 220];
    if (y > 236) return y === 237 ? S3 : K;
    const u = wrap(px, 16) - 7.5,
      hole = Math.min(Math.hypot(Math.abs(u) - 2.6, y - 231), Math.hypot(u, y - 228)) < 3.4;
    return hole ? K : y === 224 || Math.abs(u) > 7 ? S2 : S1;
  }
  if (d < 13) {
    if (y >= spring && y < spring + 10) return [S4, S3, S2, K, S3, S3, S2, S1, K, K][y - spring];
    if (y > 208) return [S4, S3, S2, K, S3, S3, S2, S2, S1, S1, K, K][y - 208];
    return moulding(d, [K, S1, S2, S3, S2, S1, K, S2, S3, S4, S3, S1, K]);
  }
  if (px > 160 && branch(px, y)) return K;
  const fence =
    y > 190 &&
    ((px % 8 === 2 && y > 192) || (px % 8 > 0 && px % 8 < 4 && y > 193 && y < 197) || y === 200 || y === 201);
  if (fence) return K;
  const hill = 196 + 5 * Math.sin((px * Math.PI) / 80 + 2) + 2 * Math.sin((px * Math.PI) / 32);
  if (y > hill) return y < hill + 2 ? MOSS : K;
  if (px < 160) {
    const c = castle(px, y);
    if (c) return c;
  }
  const far = range2(
    [
      [16, 34, 0.7],
      [54, 44, 0.8],
      [102, 30, 0.6],
      [140, 48, 0.9],
    ],
    wrap(px, 160),
    y,
    200,
  );
  if (far) return far;
  const cloudy = torn(wrap(px, 160), y, -0.25 + y / 420); // both arches have the same sky
  const lit = Math.hypot(px - mx, y - my);
  if (lit < 25)
    return cloudy >= C2
      ? C2
      : seas
            .slice(0, 5)
            .some(([cx, cy, r]) => Math.hypot((px - mx) * 1.9 + 48 - cx, (y - my) * 1.9 + 48 - cy) < r * 0.8) ||
          lit > 24
        ? L1
        : L2;
  return cloudy && lit < 42 && cloudy < C3 ? cloudy + 1 : cloudy;
});
for (let y = 0; y < HIGH; y++) for (let x = 0; x < WIDE; x++) world.set(x, TOP * 8 + y, gate.at(x, y));

// Every different tile once; a tile and its mirror images are the same one
const flip = (tile, h, v) => range(64, (i) => tile[(h ? 7 - (i % 8) : i % 8) + 8 * (v ? 7 - (i >> 3) : i >> 3)]);
const PALETTE_1 = 1 << 13;
const seen = new Map([[nothing.join(), 0]]);
const SCREEN_COLUMNS = 40;
const REACH = 32; // two rows that are further apart are never in the video memory at the same time
const different = [];
const speeds = range(ROWS, (row) => bands.find(([first, last]) => row >= first && row <= last)?.[2] ?? 0);
const places = world.tiles().map((tile, i) => {
  if (!speeds[Math.floor(i / COLUMNS)] && i % COLUMNS >= SCREEN_COLUMNS) return 0; // never seen
  const key = tile.join();
  if (!seen.has(key)) {
    different.push(tile);
    for (const [h, v] of [
      [1, 1],
      [0, 1],
      [1, 0],
      [0, 0],
    ])
      seen.set(flip(tile, h, v).join(), { tile: different.length - 1, flips: (h << 11) | (v << 12) });
  }
  return seen.get(key);
});
// There are more tiles than fit into the video memory, so they come and go with the rows. A visit is the time a tile stays.
const visits = [];
const visitOf = range(ROWS, () => new Map());
const rowsOf = different.map(() => new Set());
places.forEach((place, i) => place && rowsOf[place.tile].add(Math.floor(i / COLUMNS)));
rowsOf.forEach((rows, tile) => {
  let visit;
  for (const row of [...rows].sort((a, b) => a - b)) {
    if (!visit || row - visit.to > REACH) visits.push((visit = { tile, from: row }));
    visit.to = row;
    visitOf[row].set(tile, visit);
  }
});
visits.sort((a, b) => a.from - b.from || a.tile - b.tile);
const until = []; // the last row each place in the video memory is needed for
const isFree = (slot, row) => until[slot] === undefined || until[slot] + REACH < row;
let last = -1;
visits.forEach((visit, number) => {
  visit.number = number;
  if (!isFree(last + 1, visit.from) || last + 1 >= until.length) {
    // where most of them can go one after the other, because that is copied at once
    let best = [0, until.length];
    for (let slot = 0, run = 0; slot < until.length; slot++) {
      run = isFree(slot, visit.from) ? run + 1 : 0;
      if (run > best[0]) best = [run, slot - run + 1];
    }
    last = best[1] - 1;
  }
  visit.slot = ++last;
  until[last] = visit.to;
});
const firstWorldTile = tiles.length;
const worldMap = places.map((place, i) => {
  if (!place) return PALETTE_1;
  return PALETTE_1 | (firstWorldTile + visitOf[Math.floor(i / COLUMNS)].get(place.tile).slot) | place.flips;
});
const rowVisits = visitOf.map((map) =>
  [...map.values()].sort((a, b) => a.number - b.number).map((visit) => visit.number),
);
const worldTiles = visits.map((visit) => different[visit.tile]);
names.push(['TILE_WORLD', tiles.length], ['WORLD_SLOTS', until.length]);
const inMemory = tiles.length + until.length;

// --- The ending: the highest tower, in the place of the walls -------------------------------------------------------------------

const ENDING_ROWS = 52;
const ENDING_COLUMNS = 40;
const MIDDLE = 19 * 8; // in front of the moon
const [ROOF_TOP, EAVE, SHAFT] = [96, 184, 200];
const [E_INK, STONE, SLATE, GLOW, RIM, BRASS] = [1, 2, 6, 10, 13, 14];
const roofHalf = (y) => 2 + ((y - ROOF_TOP) / (EAVE - ROOF_TOP)) ** 1.25 * 31;
const highest = new Picture(ENDING_COLUMNS * 8, ENDING_ROWS * 8, (px, y) => {
  const x = px - MIDDLE + 0.5;
  const a = Math.abs(x);
  if (y < ROOF_TOP + 6) {
    // a ball and a point of brass
    const ball = Math.hypot(x, y - 92);
    if (ball < 4) return ball > 3 ? E_INK : x < 0 ? BRASS + 1 : BRASS;
    if (y > 78 && y < 92 && a < 1) return x < 0 ? BRASS + 1 : BRASS;
    if (y < ROOF_TOP) return 0;
  }
  if (y < EAVE) {
    const half = roofHalf(y);
    if (a > half) return 0;
    if (a > half - 1) return x < 0 ? RIM : E_INK;
    // slates with round ends
    const row = y >> 3;
    const u = wrap(px + (row & 1 ? 4 : 0), 8) - 3.5;
    const v = y & 7;
    if (v + (Math.abs(u) > 2.6 ? 2 : Math.abs(u) > 1.6 ? 1 : 0) > 7) return E_INK;
    const light = -x / half;
    return SLATE + clamp(Math.floor(1.6 + light * 1.5 + (v < 2 ? 0.7 : 0) + bay(px, y) * 0.6 - 0.3), 0, 3);
  }
  if (y < EAVE + 8) {
    if (a > 36) return 0;
    return [RIM, STONE + 3, STONE + 2, E_INK, STONE + 1, STONE + 1, STONE, E_INK][y - EAVE];
  }
  if (y < SHAFT) {
    // corbels below the eave
    const v = y - EAVE - 8;
    if (a > 32 - v) return 0;
    const u = wrap(px, 8);
    return u < 1 || v > 6 ? E_INK : u < 5 ? STONE + (u < 2 ? 3 : 2) - (v > 4 ? 1 : 0) : E_INK;
  }
  if (a > 24) return 0;
  if (a > 23) return x < 0 ? RIM : E_INK;
  // a window with a light in it, every eight rows
  const v = wrap(y - 27 * 8, 64);
  const arch = pointed(x, v - 1, 6, 9, 8);
  if (arch > 0 && v < 22) {
    if (arch < 1.5) return v < 21 ? STONE + 3 : E_INK;
    if (a < 1 || v === 11) return E_INK;
    return GLOW + clamp(Math.floor(2.7 - Math.hypot(x, v - 13) / 5 + bay(px, y) * 0.6), 0, 2);
  }
  if (a < 9 && v >= 22 && v < 24) return v === 22 ? STONE + 3 : E_INK;
  const layer = y >> 3;
  const u = wrap(px + (layer & 1 ? 8 : 0), 16);
  if (u === 15 || (y & 7) === 7) return E_INK;
  const light = x < -14 ? 1 : x > 10 ? -1 : 0;
  return STONE + clamp(1 + light + (u === 0 || (y & 7) === 0 ? 1 : 0), 0, 3);
});
const bats = [
  drawn(
    '................',
    '1......11......1',
    '.11..1.11.1..11.',
    '.11111111111111.',
    '..111111111111..',
    '..1.11111111.1..',
    '.......11.......',
    '................',
  ),
  drawn(
    '................',
    '................',
    '.......11.......',
    '.....1.11.1.....',
    '..111111111111..',
    '.11111111111111.',
    '11.1.111111.1.11',
    '1......11......1',
  ),
];
const endingTiles = [];
const endingSeen = new Map([[nothing.join(), 0]]);
const FIRST_ENDING = 1;
const LAST_ENDING = names.find(([name]) => name === 'TILE_BODY')[1]; // the snake is needed there too
const [TOWER_LEFT, TOWER_COLUMNS] = [14, 10];
const endingMap = range(ENDING_ROWS * TOWER_COLUMNS, (i) => {
  const [column, row] = [TOWER_LEFT + (i % TOWER_COLUMNS), Math.floor(i / TOWER_COLUMNS)];
  const tile = highest.tiles()[row * ENDING_COLUMNS + column];
  const key = tile.join();
  if (!endingSeen.has(key)) {
    for (const flips of [3, 2, 1, 0])
      endingSeen.set(flip(tile, flips & 1, flips & 2).join(), (FIRST_ENDING + endingTiles.length) | (flips << 11));
    endingTiles.push(tile);
  }
  return endingSeen.get(key);
});
const firstBat = FIRST_ENDING + endingTiles.length;
endingTiles.push(...bats.flatMap((bat) => bat.tiles()));
if (FIRST_ENDING + endingTiles.length > LAST_ENDING) throw new Error(`${endingTiles.length} tiles for the ending`);
const way = climb({ width: highest.width, height: highest.height, has: (x, y) => highest.at(x, y) > 0 }, 50, 12, [
  [RIGHT, 1],
  [UP, 2],
  [RIGHT, 1],
  [UP, 1],
]);
/** Behind the tower: 0 not, 1 half, so that a part of it can be seen, 2 all of it. */
const hiddenIn = ({ x, y, behind }) => {
  if (!behind) return 0;
  const solid = range(64, (i) => highest.at(x * 8 + (i % 8), y * 8 + (i >> 3)) > 0).filter(Boolean).length;
  return solid === 64 ? 2 : solid ? 1 : 0;
};
const climbSteps = way.map((cell) => [cell.x, cell.y, (cell.from << 2) | cell.way, hiddenIn(cell)]);

// --- Colours: red, green and blue from 0 to 7 ------------------------------------------------------------------------------

const colour = (digits) => {
  const [r, g, b] = [...String(digits)].map(Number);
  return (b << 9) | (g << 5) | (r << 1);
};
const colours = (text) => text.trim().split(/\s+/).map(colour);

/** Stone in the light of the moon, a little different in every part of the castle. Much lighter than what is behind it. */
const walls = [
  '000  122 344 455 676  112 334 445 667  121 342 453 574  000 775',
  '000  112 334 455 667  112 333 444 665  121 342 453 574  000 775',
  '000  122 344 455 676  112 333 444 666  121 343 454 675  000 775',
  '000  122 333 544 765  112 333 444 665  121 342 453 574  000 775',
  '000  112 333 455 677  211 432 543 764  210 431 541 763  000 775',
  '000  112 334 455 667  112 334 556 777  112 234 345 567  000 777',
];
/** Mortar, four stones, three clouds, two mountains, moss, red, gold, and two for the moon. Dark, so that the maze stands out. */
const outside = [
  '000 001 011 112 222  001 112 223  011 112  011  300 530  554 776',
  '000 001 011 111 122  001 112 223  011 112  011  300 530  432 654',
  '000 001 111 112 222  001 112 223  011 112  011  300 420  321 654',
  '000 001 111 211 321  001 112 223  011 112  110  200 420  321 653',
  '000 001 111 211 321  001 112 223  011 112  110  200 420  321 653',
  '000 001 011 112 222  001 112 224  011 112  110  200 420  554 776',
];
const daylight = '000 111 122 233 333  112 223 335  011 123  021  400 640  554 776';
const SKY = [
  [0, '000'],
  [8, '001'],
  [34, '112'],
  [44, '001'],
  [130, '112'],
  [140, '001'],
  [170, '112'],
  [176, '001'],
  [189, '112'],
  [199, '001'],
  [222, '112'],
];
const TITLE_SKY = [
  [0, '001'],
  [18, '112'],
];
const snake = '000  021 132 243 465  430 750  500 700 744 777  530 760 000 001';
const letters = '000  001 112 223 445  776 764 642 420 711 342 231 653 300 111';
/** Ink, four stones, four slates, three for the light in the windows, the edge in the moonlight, and brass. */
const ending = '000  112 223 334 556  112 113 224 335  410 630 762  667  420 752';

/** The sky, seen through the gate: colours at some rows of the world, from the top. */
const stepped = (stops, rows) => range(rows, (row) => colour(stops.filter(([from]) => from <= row).at(-1)[1]));
// --- The files -------------------------------------------------------------------------------------------------------------

const hex = (value, digits) => `0x${value.toString(16).padStart(digits, '0')}`;
const longs = (tile) =>
  range(8, (y) =>
    hex(
      parseInt(
        tile
          .slice(y * 8, y * 8 + 8)
          .map((c) => c.toString(16))
          .join(''),
        16,
      ),
      8,
    ),
  ).join(', ');
const words = (list) => list.map((v) => hex(v, 4)).join(', ');
const wrapped = (list, per = 16) =>
  range(Math.ceil(list.length / per), (i) => `    ${words(list.slice(i * per, i * per + per))},\n`).join('');
const palette = (text) => {
  const list = [0, ...colours(text)];
  if (list.length !== 16) throw new Error(`${list.length} colours: ${text}`);
  return list;
};
// The console copies these by DMA, which cannot cross a border of 128 KB. So they are lined up.
const HEADER = '/* Made by tools/draw-art.js. Do not edit. */\n\n';

const FIRST_NAME_TABLE = 0xa800 / 32;
if (inMemory > FIRST_NAME_TABLE) throw new Error(`${inMemory} tiles do not fit into ${FIRST_NAME_TABLE}`);

const header = `${HEADER}#ifndef ART_H
#define ART_H

#include <stdint.h>

typedef uint32_t Tile[8];

/* Where each group of tiles is in the video memory */
enum {
${names.map(([name, first]) => `    ${name} = ${first},\n`).join('')}    TILES = ${tiles.length}
};
extern const Tile tiles[TILES];

/* The snake: by the side it comes in, the side it leaves, and how far the pattern has moved */
extern const Tile body_frames[8][16];
/* Its end: by the sides, and by where the tip is, from ${FIRST_TIP} pixels before the cell */
#define FIRST_TIP (${FIRST_TIP})
#define TIPS ${TIPS}
extern const Tile tail_frames[16][TIPS];

/* The world outside: tiles, how fast each row drifts, and the colour of the sky behind it */
#define WORLD_ROWS ${ROWS}
#define WORLD_COLUMNS ${COLUMNS}
extern const uint16_t world[WORLD_ROWS][WORLD_COLUMNS];
/* Its tiles, which come and go: which ones a row needs, and where each of them goes, counted from TILE_WORLD */
#define WORLD_REACH ${REACH}
extern const Tile world_tiles[${worldTiles.length}];
extern const uint16_t world_slots[${worldTiles.length}];
extern const uint16_t row_tiles[${rowVisits.flat().length}];
extern const uint16_t row_starts[WORLD_ROWS + 1];
extern const uint8_t world_speed[WORLD_ROWS + 1];
extern const uint16_t world_sky[WORLD_ROWS + 1];
extern const uint16_t title_sky[29];

/* The castle in the panel: with none, one or both of the floors of a tile lit */
extern const uint16_t tower_map[3][${TOWER_ROWS}][4];

/* The ending: the highest tower, whose tiles take the place of the walls, bats with two pictures each, and the way of the
   snake: cells of the plane, how it goes through each, and whether that is behind the tower */
#define ENDING_TILES ${endingTiles.length}
extern const Tile ending_tiles[ENDING_TILES];
#define TILE_ENDING ${FIRST_ENDING}
#define TILE_BAT ${firstBat}
#define ENDING_ROWS ${ENDING_ROWS}
#define ENDING_LEFT ${TOWER_LEFT}
#define ENDING_COLUMNS ${TOWER_COLUMNS}
extern const uint16_t ending_map[ENDING_ROWS][ENDING_COLUMNS];
enum { IN_FRONT, HALF_BEHIND, BEHIND };
typedef struct {
    uint8_t x, y, way, place;
} Step;
#define CLIMB_STEPS ${climbSteps.length}
extern const Step climb_steps[CLIMB_STEPS];

/* Colours */
#define ZONES ${walls.length}
extern const uint16_t wall_colours[ZONES][16];
extern const uint16_t world_colours[ZONES][16];
extern const uint16_t daylight_colours[16];
extern const uint16_t snake_colours[16];
extern const uint16_t letter_colours[16];
extern const uint16_t ending_colours[16];

#endif
`;
const table = (type, name, list, align) =>
  `const ${type} ${name}${align ? ` __attribute__((aligned(${align})))` : ''} = {\n${list.join('')}};\n\n`;
const source =
  `${HEADER}#include "art.h"\n\n` +
  table(
    'Tile',
    'tiles[TILES]',
    tiles.map((t) => `    {${longs(t)}},\n`),
    1024,
  ) +
  table(
    'Tile',
    'body_frames[8][16]',
    bodyFrames.map((frame) => `    {\n${frame.map((t) => `        {${longs(t)}},\n`).join('')}    },\n`),
    512,
  ) +
  table(
    'Tile',
    'tail_frames[16][TIPS]',
    tailFrames.map((way) => `    {\n${way.map((t) => `        {${longs(t)}},\n`).join('')}    },\n`),
    32,
  ) +
  table(
    'uint16_t',
    'world[WORLD_ROWS][WORLD_COLUMNS]',
    range(ROWS, (y) => `    {${words(worldMap.slice(y * COLUMNS, y * COLUMNS + COLUMNS))}},\n`),
    128,
  ) +
  table(
    'Tile',
    `world_tiles[${worldTiles.length}]`,
    worldTiles.map((t) => `    {${longs(t)}},\n`),
    32,
  ) +
  table('uint16_t', `world_slots[${worldTiles.length}]`, [wrapped(visits.map((visit) => visit.slot))]) +
  table('uint16_t', `row_tiles[${rowVisits.flat().length}]`, [wrapped(rowVisits.flat())]) +
  table('uint16_t', 'row_starts[WORLD_ROWS + 1]', [
    wrapped(range(ROWS + 1, (row) => rowVisits.slice(0, row).flat().length)),
  ]) +
  table(
    'uint8_t',
    'world_speed[WORLD_ROWS + 1]',
    range(Math.ceil(ROWS / 32), (i) => `    ${speeds.slice(i * 32, i * 32 + 32).join(', ')},\n`),
  ) +
  table('uint16_t', 'world_sky[WORLD_ROWS + 1]', [wrapped(stepped(SKY, ROWS + 1))]) +
  table('uint16_t', 'title_sky[29]', [wrapped(stepped(TITLE_SKY, 29))]) +
  table(
    'uint16_t',
    'tower_map[3][' + TOWER_ROWS + '][4]',
    towerMap.map((rows) => `    {\n${rows.map((r) => `        {${words(r)}},\n`).join('')}    },\n`),
  ) +
  table(
    'uint16_t',
    'wall_colours[ZONES][16]',
    walls.map((p) => `    {${words(palette(p))}},\n`),
  ) +
  table(
    'uint16_t',
    'world_colours[ZONES][16]',
    outside.map((p) => `    {${words(palette(p))}},\n`),
  ) +
  table('uint16_t', 'daylight_colours[16]', [wrapped(palette(daylight))]) +
  table('uint16_t', 'snake_colours[16]', [wrapped(palette(snake))]) +
  table('uint16_t', 'letter_colours[16]', [wrapped(palette(letters))]) +
  table('uint16_t', 'ending_colours[16]', [wrapped(palette(ending))]) +
  table(
    'Tile',
    'ending_tiles[ENDING_TILES]',
    endingTiles.map((t) => `    {${longs(t)}},\n`),
    1024,
  ) +
  table(
    'uint16_t',
    'ending_map[ENDING_ROWS][ENDING_COLUMNS]',
    range(ENDING_ROWS, (y) => `    {${words(endingMap.slice(y * TOWER_COLUMNS, (y + 1) * TOWER_COLUMNS))}},\n`),
  ) +
  table(
    'Step',
    'climb_steps[CLIMB_STEPS]',
    range(
      Math.ceil(climbSteps.length / 8),
      (i) =>
        `    ${climbSteps
          .slice(i * 8, i * 8 + 8)
          .map((step) => `{${step.join(', ')}}`)
          .join(', ')},\n`,
    ),
  ).trimEnd() +
  '\n';

writeFileSync(new URL('../src/art.h', import.meta.url), header);
writeFileSync(new URL('../src/art.c', import.meta.url), source);
console.log(
  `${inMemory} tiles of ${FIRST_NAME_TABLE}, ${until.length} of them for the ${different.length} of the world of ${COLUMNS} x ${ROWS}`,
);
console.log(`${endingTiles.length} tiles for the ending, ${climbSteps.length} steps`);
