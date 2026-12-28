// The castle: what is behind the mazes, in two shades, and the title.
//
// There are six rooms, one for every five mazes, 120 x 120 dots each: the gate, the tall windows, the rose window, the
// library, the clockwork and the battlements.

import { Canvas } from './canvas.js';

const SIZE = 120;
const BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
export const bay = (x, y) => (BAYER[(y & 3) * 4 + (x & 3)] + 0.5) / 16;
const hash = (a, b = 0) => {
  const v = Math.sin(a * 127.1 + b * 311.7) * 43758.5453;
  return v - Math.floor(v);
};

/** How far a point is inside a pointed arch, which is 2 * half wide and has straight sides from the line `spring` down. */
const pointed = (dx, y, half, spring, steep = 1.6) => {
  const radius = half * steep;
  return y >= spring ? half - Math.abs(dx) : radius - Math.hypot(Math.abs(dx) + radius - half, y - spring);
};
/** Blocks of stone, of which only the edges in the light can be seen, and some of these are worn. */
const wall = (x, y) => {
  const row = Math.floor(y / 12);
  const along = x + (row & 1 ? 10 : 0);
  const across = along % 20;
  const down = y % 12;
  const block = hash(row + 3, Math.floor(along / 20));
  if (down === 0 && across > 1 && across < 18) return block < 0.25 && across > 9 ? 0 : 0.5;
  if (across === 1 && down > 0 && down < 10) return block > 0.7 ? 0 : 0.5;
  return block > 0.8 && down > 3 && down < 7 && Math.abs(across - 6 - down) < 1 ? 1 : 0;
};
/** Rounded mouldings around an opening, by the distance from it */
const MOULDING = [0, 1, 0.5, 0, 0.7, 0.3, 0];
const cloud = (x, y) => Math.sin(x / 9 + Math.sin(y / 5) * 2 + y / 3) + Math.sin(x / 17 - y / 4) * 0.8;

// --- The castle on its crag ------------------------------------------------------------------------------------------------------

/** Towers: the middle, half the width, the top of the wall, and the height of the roof */
const TOWERS = [
  [0, 6, -44, 24],
  [-11, 4, -30, 17],
  [11, 4.5, -34, 18],
  [-20, 3.5, -20, 14],
  [20, 3.5, -23, 14],
  [-28, 3, -11, 10],
  [28, 3, -13, 11],
];
/** Light on the castle at a point, seen from the middle of its foot. Below 0 is the sky. Its windows are 2. */
export const castle = (x, y) => {
  let light = -1;
  for (const [cx, half, top, roof] of [...TOWERS].reverse()) {
    const across = x - cx;
    const spread = y < top ? ((y - top + roof) / roof) * (half + 1.5) : y < top + 2 ? half + 1.5 : half;
    if (y < top - roof || Math.abs(across) > spread || y > 2) continue;
    const floor = Math.floor((y - top - 4) / 9);
    if (y >= top && y < top + 2) light = 1;
    else if (y > top + 3 && (y - top - 4) % 9 < 3 && Math.abs(across - (half > 4 ? (floor & 1 ? 2 : -2) : 0)) < 1)
      light = 2;
    else
      light =
        y < top
          ? across < -spread * 0.2 || across > spread - 1
            ? 0.5
            : 0.12
          : across < -half * 0.4
            ? 1
            : across < half * 0.4
              ? 0.5
              : 0.25;
  }
  const crag = -6 + Math.abs(x) * 0.42 - 3 * Math.abs(Math.sin(x * 0.45)) - 2 * Math.abs(Math.sin(x * 0.21 + 1));
  if (y > crag && light !== 2) light = y < crag + 1 ? 1 : (x + 60 + y * 0.6) % 11 < 3 && y < crag + 16 ? 0.5 : 0.12;
  return light;
};
const craters = [
  [-0.35, -0.3, 0.2],
  [0.3, -0.45, 0.14],
  [0.2, 0.15, 0.26],
  [-0.45, 0.35, 0.15],
  [0.55, 0.3, 0.12],
];
/** The moon, with 0.6 in its seas */
export const moon = (x, y, cx, cy, radius) => {
  if (Math.hypot(x - cx, y - cy) >= radius) return 0;
  return craters.some(([a, b, r]) => Math.hypot((x - cx) / radius - a, (y - cy) / radius - b) < r) ? 0.62 : 1;
};
export const bat = Canvas.from(`
  3.........3
  33..3.3..33
  .333333333.
  ..33.3.33..
  .....3.....`);
const isBat = (x, y, places) => places.some(([a, b]) => bat.get(x - a, y - b) === 3);

// --- The rooms: how light each dot is, from 0 to 1 -----------------------------------------------------------------------------

const gear = (x, y, cx, cy, radius, teeth, turn = 0) => {
  const [dx, dy] = [x - cx, y - cy];
  const far = Math.hypot(dx, dy);
  const angle = Math.atan2(dy, dx) + turn;
  if (far > radius + 3) return -1;
  if (far > radius) return Math.cos(angle * teeth) > 0 ? 0.55 : -1;
  if (far > radius - 1) return 0.9;
  if (far > radius - 5) return dy < dx * -0.6 ? 0.6 : 0.35;
  if (far > radius - 6) return 0;
  if (far < 3) return far < 1.5 ? 0 : 0.9;
  if (far < 5) return 0.4;
  return Math.abs(Math.sin(angle * 2)) * far < 2.2 ? 0.5 : -1;
};
const books = (x, y) => {
  // the shelf is 24 dots high, and the books stand on its board
  const level = Math.floor(y / 24);
  const down = y % 24;
  if (down === 21) return 0.9;
  if (down > 21) return down === 22 ? 0.4 : 0;
  let at = 0;
  for (let i = 0; at < 34; i++) {
    const wide = 3 + Math.floor(hash(level + 3, i) * 3);
    if (x < at + wide) {
      const tall = 11 + Math.floor(hash(level + 7, i) * 7);
      if (hash(level + 11, i) < 0.12 || 20 - down >= tall) return 0;
      const across = x - at;
      if (across === wide - 1) return 0;
      const band = 20 - down === tall - 3 || 20 - down === 3;
      return band ? 1 : across === 0 ? 0.75 : [0.2, 0.45, 0.32][Math.floor(hash(level + 5, i) * 3)];
    }
    at += wide;
  }
  return 0;
};

const ROOMS = [
  // The gate, and the castle in the light of the moon
  (x, y) => {
    if (y >= 108)
      return y === 108
        ? 1
        : y === 109
          ? 0.5
          : y === 110 || y === 119
            ? 0
            : Math.hypot((x % 10) - 4.5, y - 114.5) < 3.4
              ? 0
              : 0.35;
    const inside = pointed(x - 59.5, y, 50, 66, 1.22);
    if (inside < -7) return wall(x, y);
    if (inside < 0) return MOULDING[Math.min(6, Math.floor(-inside))];
    const here = castle(x - 52, y - 92);
    if (here >= 0) return here === 2 ? 0 : here;
    if (y > 100) return 0;
    const shine = moon(x, y, 86, 44, 13);
    if (shine) return shine;
    const drift = cloud(x, y);
    return drift > 1 && Math.abs(x - 52) > 30 - Math.max(0, 50 - y) ? 0.5 : hash(x, y) > 0.994 && y < 60 ? 1 : 0;
  },
  // Three tall windows with candles between them
  (x, y) => {
    const across = (x % 40) - 19.5;
    if (y >= 108) return [0.9, 0.5, 0][y - 108] ?? wall(x, y);
    if (y < 4) return [0.5, 0.9, 0.4, 0][y];
    const flame = Math.hypot(((x + 20) % 40) - 19.5, (y - 62) * 0.7);
    if (flame < 1.6) return 1;
    if (Math.abs(((x + 20) % 40) - 19.5) < 1 && y > 63 && y < 69) return 0.8;
    if (y === 69 && Math.abs(((x + 20) % 40) - 19.5) < 3) return 0.8;
    const inside = pointed(across, y, 14, 38, 1.7);
    if (y > 100 && inside > -4) return y < 103 ? 0.9 : y < 105 ? 0.4 : 0;
    if (inside < -4) return flame < 7 ? 0.5 - flame / 16 : wall(x, y);
    if (inside < 0) return [0, 1, 0, 1][Math.floor(-inside)];
    // tracery: a ring above two smaller arches
    const ring = Math.abs(Math.hypot(across, y - 32) - 6);
    const small = pointed(Math.abs(across) - 7, y, 6, 52, 1.6);
    if (ring < 0.9 || (small < 0 && small > -1.4 && y > 38)) return 0.85;
    if (small < 0 && Math.hypot(across, y - 32) > 6) return 0;
    if ((y - 52) % 12 === 0 && y > 60) return 0.4;
    const hills = 84 - 9 * Math.abs(Math.sin(x / 7.6)) - 5 * Math.sin(x / 13);
    if (y > hills) return y < hills + 1.2 ? 1 : 0.25;
    return cloud(x, y * 0.8) > 1 ? 0.5 : 0;
  },
  // The rose window
  (x, y) => {
    const [dx, dy] = [x - 59.5, y - 56.5];
    const far = Math.hypot(dx, dy);
    if (far > 53) return y > 114 ? [0.9, 0.5, 0, 0.2, 0.2][y - 115] : wall(x, y);
    if (far > 46) return MOULDING[Math.min(6, Math.floor(53 - far))];
    const angle = Math.atan2(dy, dx) / (Math.PI / 6);
    const petal = Math.abs(angle - Math.round(angle)) * (Math.PI / 6) * far;
    if (far < 11)
      return far > 9.6 ? 0.9 : far < 3 ? 1 : Math.abs(Math.sin(angle * Math.PI * 0.5)) * far < 1.6 ? 0 : 0.55;
    // twelve petals with a round end, and small rounds between them
    const half = Math.min(1.6 + far * 0.14, 7);
    const end = far > 32 ? Math.hypot(petal, far - 32) : petal;
    if (end < half)
      return end > half - 1.2
        ? 0.95
        : Math.round(angle) & 1
          ? (x + y) % 5 === 0
            ? 0
            : 0.5
          : (x - y + 120) % 5 === 0
            ? 0
            : 0.2;
    const between = Math.hypot(Math.abs(angle - Math.floor(angle) - 0.5) * (Math.PI / 6) * far, far - 41.5);
    if (between < 3.2) return between > 2 ? 0.8 : 0;
    return 0;
  },
  // The library
  (x, y) => {
    if (x >= 40 && x < 80) {
      const across = x - 59.5;
      const inside = pointed(across, y, 16, 32, 1.6);
      if (y >= 117) return [0.9, 0.4, 0][y - 117];
      if (inside < -3.5) return wall(x, y);
      if (inside < 0) return [0, 0.9, 0.45, 0][Math.floor(-inside)];
      // a candlestick with three arms
      const [u, v] = [Math.abs(across), y - 44];
      if (v > -7 && v < -1 && (u < 1.6 || Math.abs(u - 9) < 1.6)) return v < -3 || u % 9 < 1 ? 1 : 0.6;
      if (v >= -1 && v < 7 && (u < 1 || Math.abs(u - 9) < 1)) return 0.8;
      if (v >= 7 && v < 14 && Math.abs(Math.hypot(u, v - 5) - 9) < 1.1) return 0.7;
      if (v >= 7 && v < 62 && u < 1) return v % 14 < 2 ? 0 : 0.7;
      if (v >= 62 && v < 70 && u < (v - 60) * 1.1) return v & 1 ? 0.7 : 0.3;
      const glow = Math.min(Math.hypot(u, v + 5), Math.hypot(u - 9, v + 5));
      return glow < 11 ? 0.45 - glow / 26 : 0;
    }
    const u = x < 40 ? x : x - 80;
    if (u < 3 || u > 36) return u === 0 || u === 37 ? 0.8 : u === 39 || u === 2 ? 0 : 0.35;
    return books(u - 3 + (x < 40 ? 0 : 0), (y + (x < 40 ? 0 : 0)) % SIZE);
  },
  // The clockwork
  (x, y) => {
    const [dx, dy] = [x - 59.5, y - 45.5];
    const far = Math.hypot(dx, dy);
    if (far < 38) {
      if (far > 33) return [0, 0.45, 0.9, 0.45, 0][Math.floor(far - 33)];
      const angle = (Math.atan2(dy, dx) / Math.PI) * 6;
      const off = Math.abs(angle - Math.round(angle)) * (Math.PI / 6) * far;
      if (far > 24 && far < 31 && off < (Math.round(angle) % 3 === 0 ? 1.6 : 0.8)) return 1;
      // five to twelve
      const hand = (turn, length, wide) => {
        const [along, side] = [
          dx * Math.sin(turn) - dy * Math.cos(turn),
          Math.abs(dx * Math.cos(turn) + dy * Math.sin(turn)),
        ];
        return along > -4 && along < length && side < wide * (1 - along / length / 1.6);
      };
      if (far < 2.4 || hand(-Math.PI / 6, 22, 1.5) || hand(-Math.PI / 72, 15, 2.2)) return 1;
      return far < 21 && far > 20 ? 0.5 : 0;
    }
    if (Math.abs(dx) < 1 && y > 82 && y < 100) return 0.7; // the pendulum
    if (Math.hypot(dx, y - 104) < 8)
      return Math.hypot(dx + 2, y - 102) < 3 ? 1 : Math.hypot(dx, y - 104) > 6.8 ? 1 : 0.4;
    for (const [cx, cy, radius, teeth, turn] of [
      [8, 98, 24, 16, 0],
      [108, 92, 18, 12, 0.1],
      [6, 8, 15, 11, 0],
      [114, 6, 19, 13, 0.2],
      [40, 112, 9, 8, 0.2],
      [84, 114, 8, 7, 0],
    ]) {
      const here = gear(x, y, cx, cy, radius, teeth, turn);
      if (here >= 0) return here * 0.85;
    }
    return wall(x, y);
  },
  // The battlements, and nothing but the night above them
  (x, y) => {
    if (y >= 96) {
      if (y < 98) return y === 96 ? 0.9 : 0.4;
      return wall(x, y - 98);
    }
    if (y >= 86 && (x + 4) % 20 < 12) return y === 86 ? 1 : (x + 4) % 20 === 0 ? 1 : 0.12;
    for (const [cx, half, top, roof] of [
      [14, 9, 58, 38],
      [104, 8, 66, 30],
      [36, 5, 76, 22],
    ]) {
      const across = x - cx;
      const spread = y < top ? ((y - top + roof) / roof) * (half + 2) : half;
      if (y < top - roof || Math.abs(across) > spread) continue;
      if (y >= top && y < top + 2) return 0.9;
      if (y > top + 5 && y < top + 14 && pointed(across, y, 2.2, top + 9) > 0) return 1;
      const lit = across > spread * 0.4 ? 0.62 : across > -spread * 0.2 ? 0.34 : 0.14;
      return y < top && (y - top + 60) % 5 === 0 ? 0 : lit;
    }
    if (
      isBat(x, y, [
        [36, 30],
        [97, 50],
        [28, 6],
      ])
    )
      return 1;
    const shine = moon(x, y, 69, 34, 23);
    if (shine) return cloud(x, y + 2) > 1.45 ? 0.35 : shine;
    if (cloud(x, y * 1.1 + 6) > 1.1 && y < 74) return 0.32;
    return hash(x, y) > 0.993 ? 1 : 0;
  },
];

/** Each as a canvas with the two light shades */
export const rooms = ROOMS.map((at) =>
  new Canvas(SIZE, SIZE).fill(0, 0, SIZE, SIZE, (x, y) => (at(x, y) > bay(x, y) ? 0 : 1)),
);

// --- The title ----------------------------------------------------------------------------------------------------------------------

const STARS = [
  [3, 20],
  [28, 1],
  [88, 1],
  [118, 1],
  [156, 38],
  [152, 12],
  [14, 57],
  [10, 46],
  [147, 47],
  [152, 66],
  [120, 45],
  [106, 74],
];
/** What is behind the logo: the castle on its crag, and the moon. */
export function drawCastle(canvas, ground) {
  canvas.fill(0, 0, canvas.width, canvas.height, 3);
  canvas.fill(0, 0, canvas.width, ground, (x, y) => {
    const here = castle((x - 62) / 1.05, (y - ground + 16) / 1.05);
    if (here >= 0)
      return here === 2 ? 0 : here === 1 ? 1 : here === 0.5 ? 2 : here === 0.25 ? ((x + y) & 1 ? 3 : 2) : 3;
    const hills = ground - 7 - 3 * Math.abs(Math.sin((x * Math.PI) / 16));
    if (y > hills) return y < hills + 1 ? 2 : 3;
    if (
      isBat(x, y, [
        [97, 82],
        [14, 84],
      ])
    )
      return x > 90 ? 1 : 2;
    const shine = moon(x, y, 126, 95, 16);
    if (shine) return shine === 1 ? 0 : 1;
    if (y < 78) return STARS.some(([a, b]) => x === a && y === b) ? 1 : 3;
    // clouds in the light of the moon
    const drift = Math.sin((x * Math.PI) / 8) * 0.9; // it repeats every two tiles, because there is only room for 256
    for (const [line, thick] of [
      [84, 2],
      [92, 3],
      [101, 2.5],
    ]) {
      const off = Math.abs(y - line - drift * (line & 1 ? -0.7 : 0.7));
      if (off < thick) return off < thick - 1.5 && Math.abs(x - 126) < 34 ? 1 : 2;
    }
    return 3;
  });
  canvas.fill(0, ground, canvas.width, 1, 1);
}

// --- The panel: a castle of 30 floors, 16 x 64 dots -------------------------------------------------------------------------------

const outline = (y) => (y < 14 ? 1 + y * 0.28 : y < 16 ? 6 : y < 30 ? 4 : y < 32 ? 7 : 5);
/** Two lines for each floor, from the bottom: one with the windows, which are lit or not, and one of stone. */
export function drawKeep(lit) {
  return new Canvas(16, 64, -1).fill(0, 0, 16, 64, (x, y) => {
    const across = Math.abs(x - 7.5);
    const wide = outline(y);
    const turret = y >= 34 && across > 5 && (y < 42 ? Math.abs(across - 6.5) < (y - 33) * 0.2 : true);
    if (across > wide && !turret) return -1;
    const edge = turret ? across > 7 || across < 6 || y < 42 : across > wide - 1;
    if (edge || !(y & 1) || (y > 13 && y < 16) || (y > 29 && y < 32)) return 3;
    return lit ? 0 : 2;
  });
}
