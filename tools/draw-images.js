/**
 * Draws the diagrams in the README as SVG, one for GitHub's light theme and one for the dark.
 *
 * Nothing is drawn by hand: the characters come from original/SNAKE.CHR, and the mazes from the running program.
 *
 *   npm run images
 */

import { readFileSync, writeFileSync } from 'node:fs';
import { ADDRESS, CELL, cellAddress, peek, poke, startGame } from './autopilot.js';
import { Machine } from '../site/js/machine.js';
import { DISK, decode } from '../site/js/program.js';

const CHARACTERS = readFileSync(new URL('../original/SNAKE.CHR', import.meta.url)).subarray(128);
const DOT_HEIGHT = 1.6; // the Apricot's dots were taller than wide: 150 x 120 mm for 800 x 400

const THEMES = {
  light: { ink: '#116329', text: '#1f2328', muted: '#59636e', rule: '#d1d9e0', soft: '#aceebb', alarm: '#8250df' },
  dark: { ink: '#4dff7a', text: '#f0f6fc', muted: '#9198a1', rule: '#3d444d', soft: '#04432e', alarm: '#d2a8ff' },
};
const SANS = `-apple-system,BlinkMacSystemFont,'Segoe UI','Noto Sans',Helvetica,Arial,sans-serif`;

const round = (value) => Math.round(value * 100) / 100;

/** Character shapes as path data, one rectangle per run of dots. */
function dots(codes, x, y, scale) {
  let path = '';
  codes.forEach((code, i) => {
    for (let row = 0; row < 16; row++) {
      const word = CHARACTERS.readUInt16LE(code * 32 + row * 2);
      for (let from = 0; from < 10; from++) {
        if (!((word >> from) & 1)) continue;
        let to = from;
        while (to < 10 && (word >> to) & 1) to++;
        const width = round((to - from) * scale);
        const height = round(DOT_HEIGHT * scale);
        path += `M${round(x + (i * 10 + from) * scale)} ${round(y + row * height)}h${width}v${height}h-${width}z`;
        from = to;
      }
    }
  });
  return path;
}

const codesOf = (text) => [...text].map((character) => character.charCodeAt(0));
const picture = (code) => [code, code + 1];
const shape = (path, fill) => `<path fill="${fill}" d="${path}"/>`;
const label = (x, y, text, fill, { size = 13, anchor = 'middle', weight = 400 } = {}) =>
  `<text x="${x}" y="${y}" fill="${fill}" font-size="${size}" text-anchor="${anchor}" font-weight="${weight}">${text}</text>`;

function save(name, width, height, title, draw) {
  for (const [theme, colours] of Object.entries(THEMES)) {
    const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${height}" width="${width}" height="${height}" font-family="${SANS}" role="img"><title>${title}</title>${draw(colours)}</svg>\n`;
    writeFileSync(new URL(`../docs/images/${name}-${theme}.svg`, import.meta.url), svg);
  }
}

// --- The characters ------------------------------------------------------------------------------------------

const APPLE = 162;
const PLUM = 164;
const GATE_POST = 186;
const BRICKS = [168, 170, 172, 174, 176, 166];
const HEADS = { up: 188, left: 190, down: 192, right: 194 };
const TAILS = { up: 196, left: 198, down: 200, right: 202 };
const CORNERS = {
  'right up': 206,
  'down left': 206,
  'right down': 216,
  'up left': 216,
  'up right': 226,
  'left down': 226,
  'down right': 210,
  'left up': 210,
};
const STEP = { up: [0, -1], left: [-1, 0], down: [0, 1], right: [1, 0] };

/** A snake along a path such as "5 right, 2 down", drawn the way the game would. */
function snake(path, x, y, scale) {
  const moves = path.split(', ').flatMap((part) => Array(parseInt(part, 10)).fill(part.split(' ')[1]));
  const width = 20 * scale;
  const height = 16 * DOT_HEIGHT * scale;
  let result = '';
  moves.forEach((move, i) => {
    const next = moves[i + 1];
    let code = move === 'up' || move === 'down' ? 208 : 218;
    if (i === 0) code = TAILS[move];
    else if (!next) code = HEADS[move];
    else if (next !== move) code = CORNERS[`${move} ${next}`];
    result += dots(picture(code), x, y, scale);
    const [dx, dy] = STEP[next || move];
    x += dx * width;
    y += dy * height;
  });
  return result;
}

save(
  'characters',
  880,
  560,
  'The characters Roland Jakobs drew for Snake-Byte',
  ({ ink, text, muted, rule, alarm }) => {
    const line = (y) => `<path stroke="${rule}" d="M20 ${y}H860"/>`;
    const item = (code, centre, y, caption, colour = ink, words = muted) =>
      shape(dots(picture(code), centre - 25, y, 2.5), colour) + label(centre, y + 88, caption, words);

    let out = shape(
      snake('5 right, 2 up, 4 right, 2 down, 5 right, 2 up, 4 right, 2 down, 5 right, 1 up, 5 right', 38, 82, 1.35) +
        dots(picture(APPLE), 822, 47, 1.35),
      ink,
    );
    out += line(148);

    const heads = Object.entries(HEADS);
    out += item(APPLE, 70, 168, 'apple');
    out += item(PLUM, 170, 168, 'plum, never used', alarm, text);
    heads.forEach(([direction, code], i) => (out += item(code, 290 + i * 90, 168, i ? direction : 'head, up')));
    out += item(TAILS.right, 650, 168, 'tail');
    out += item(GATE_POST, 730, 168, 'gate post');
    out += item(204, 810, 168, '“not defined”');
    out += line(278);

    BRICKS.forEach((code, i) => {
      const wall = [0, 1, 2].map((n) => dots(picture(code), 36 + i * 88 + n * 20, 296, 1)).join('');
      out += shape(wall, ink);
      if (code !== 166)
        out += shape([0, 1, 2].map((n) => dots(picture(code), 36 + i * 88 + n * 20, 321.6, 1)).join(''), ink);
      else out += shape([0, 1, 2].map((n) => dots(picture(code), 36 + i * 88 + n * 20, 321.6, 1)).join(''), ink);
    });
    out += label(256, 370, 'the bricks: six kinds, used for the walls', muted);
    for (let i = 0; i < 8; i++) out += shape(dots(picture(238 + i * 2), 588 + i * 32, 309, 1.25), ink);
    out += label(710, 370, 'the time bar, two dots at a time', muted);
    out += line(388);

    const alphabet = ['ABCDEFGHIJKLMNOPQRSTUVWXYZ 0123456789', 'abcdefghijklmnopqrstuvwxyz .,:;!?+-*/=()'];
    alphabet.forEach((row, i) => (out += shape(dots(codesOf(row), 40, 406 + i * 58, 2), ink)));
    out += label(440, 542, 'SNAKE.CHR · 256 characters of 10 × 16 dots · signed R. J., 12 September 1983', muted);
    return out;
  },
);

save('apple-and-plum', 880, 250, 'The apple, and the plum that was never used', ({ ink, muted, text, alarm }) => {
  const grid = (code, x, colour) => shape(dots(picture(code), x, 14, 7), colour);
  return (
    grid(APPLE, 180, ink) +
    grid(PLUM, 560, alarm) +
    label(250, 218, 'The apple', text, { size: 16, weight: 600 }) +
    label(250, 240, 'placed by the program, worth points', muted) +
    label(630, 218, 'The plum', text, { size: 16, weight: 600 }) +
    label(630, 240, 'drawn, but never used', muted)
  );
});

// --- The mazes -----------------------------------------------------------------------------------------------

const disk = () => ({ exe: decode(DISK.exe), chr: decode(DISK.chr), top: decode(DISK.top) });
const newMachine = () =>
  new Machine(disk(), { glyphs: decode(DISK.chr).subarray(128, 128 + 127 * 32), now: () => new Date(2026, 0, 1) });

/** The walls of a maze, read from the program's own field: rows of 30 cells. */
function wallsOf(number) {
  const machine = newMachine();
  const code = (x, y) => machine.mem[cellAddress(x, y)];
  const cells = Array.from({ length: 24 }, (_, y) => Array.from({ length: 30 }, (_, x) => [x + 1, y + 1]));
  startGame(machine);
  if (number > 1) {
    machine.run(4e6);
    poke(machine, ADDRESS.maze, number - 1);
    machine.keys.push(17);
    while (peek(machine, ADDRESS.maze) !== number) machine.run(20000);
    // the field is cleared first; its walls are complete when the first apple is there
    const apple = () => cells.flat().some(([x, y]) => code(x, y) === CELL.apple);
    while (apple()) machine.run(5000);
    while (!apple()) machine.run(5000);
  }
  return cells.map((row) => row.map(([x, y]) => code(x, y) === CELL.deadly));
}

const mazes = Array.from({ length: 30 }, (_, i) => wallsOf(i + 1));

save('mazes', 880, 846, 'All 30 mazes', ({ ink }) => {
  const [columns, cell, tall, stepX, stepY] = [6, 4, 5.12, 148, 169];
  let border = '';
  let walls = '';
  let numbers = '';
  mazes.forEach((maze, i) => {
    const left = 10 + (i % columns) * stepX;
    const top = 24 + Math.floor(i / columns) * stepY;
    numbers += dots(codesOf(String(i + 1)), left, top - 21, 0.75);
    maze.forEach((row, y) => {
      for (let x = 0; x < 30; x++) {
        if (!row[x]) continue;
        const edge = x === 0 || x === 29 || y === 0 || y === 23;
        let end = x;
        while (end < 30 && row[end] && (edge ? y === 0 || y === 23 || end === x : end < 29)) end++;
        const box = `M${left + x * cell} ${round(top + y * tall)}h${(end - x) * cell}v${tall}h-${(end - x) * cell}z`;
        if (edge) border += box;
        else walls += box;
        x = end - 1;
      }
    });
  });
  return `<g fill="${ink}"><path opacity=".4" d="${border}"/><path d="${walls}"/><path opacity=".75" d="${numbers}"/></g>`;
});

// --- How the snake speeds up ---------------------------------------------------------------------------------

save('speed', 880, 380, 'Milliseconds per step, by steps taken in a maze', ({ ink, text, muted, rule }) => {
  const plot = { left: 76, right: 850, top: 56, bottom: 320 };
  const steps = 1400;
  const milliseconds = (delay) => 5.8 + 0.01853 * delay; // fitted to the running game: 98 ms at 5000, 24 at 1000
  const x = (step) => round(plot.left + ((plot.right - plot.left) * step) / steps);
  const y = (ms) => round(plot.bottom - ((plot.bottom - plot.top) * ms) / 100);

  let out = label(plot.left, 24, 'Milliseconds per step', text, { size: 15, anchor: 'start', weight: 600 });
  for (let ms = 0; ms <= 100; ms += 25) {
    out += `<path stroke="${rule}" d="M${plot.left} ${y(ms)}H${plot.right}"/>`;
    out += label(plot.left - 10, y(ms) + 4, ms, muted, { anchor: 'end' });
  }
  for (let step = 0; step <= steps; step += 200) out += label(x(step), plot.bottom + 22, step, muted);
  out += label((plot.left + plot.right) / 2, plot.bottom + 46, 'steps taken in the same maze', muted);
  [5000, 4000, 3000, 2000].forEach((start, stage) => {
    const slowest = (start - 1000) / 3;
    out += `<path fill="none" stroke="${ink}" stroke-width="2" stroke-linejoin="round" d="M${x(0)} ${y(milliseconds(start))}L${x(slowest)} ${y(milliseconds(1000))}H${plot.right}"/>`;
    out += `<circle cx="${x(0)}" cy="${y(milliseconds(start))}" r="4" fill="${ink}"/>`;
    out += label(
      x(0) + 14,
      y(milliseconds(start)) - 9,
      `Stage ${stage + 1}: ${Math.round(milliseconds(start))} ms`,
      text,
      { anchor: 'start' },
    );
  });
  out += label(plot.right, y(milliseconds(1000)) + 20, 'as fast as it gets: 24 ms', text, { anchor: 'end' });
  return out;
});

// --- What the program is made of -----------------------------------------------------------------------------

save('anatomy', 880, 150, 'What SNAKE.EXE is made of', ({ ink, soft, rule, text, muted }) => {
  const parts = [
    ['His own code', 14496, ink, '55 procedures, all 30 mazes'],
    ['Microsoft’s Pascal library', 20352, soft, 'files, text, floating point'],
    ['Texts and data', 9928, rule, 'instructions, messages'],
    ['Header', 3072, muted, 'for DOS'],
  ];
  const total = parts.reduce((sum, [, size]) => sum + size, 0);
  let left = 10;
  return parts
    .map(([name, size, colour, about]) => {
      const width = (860 * size) / total;
      const kilobytes = `${(size / 1024).toFixed(1)} KB`;
      const at = round(left);
      left += width;
      return (
        `<rect x="${at}" y="14" width="${round(width - 2)}" height="56" rx="4" fill="${colour}"/>` +
        label(at, 94, name, text, { anchor: 'start', weight: 600 }) +
        label(at, 114, kilobytes, muted, { anchor: 'start' }) +
        label(at, 133, about, muted, { anchor: 'start' })
      );
    })
    .join('');
});

// --- How the project works -----------------------------------------------------------------------------------

/** A wall of bricks around an area, with a gate wherever a snake passes through. */
function wall(top, rows, gates) {
  const [width, height, columns] = [12.5, 16, 70];
  let tiles = '';
  for (let row = 0; row < rows; row++) {
    const outer = row === 0 || row === rows - 1;
    for (let column = 0; column < columns; column += outer ? 1 : columns - 1) {
      const x = 2.5 + column * width;
      const passing = gates.filter((gate) => gate.row === row).map((gate) => Math.abs(x + width / 2 - gate.x));
      const away = Math.min(...passing);
      if (away >= 14) tiles += `<use href="#${away < 27 ? 'post' : 'brick'}" x="${x}" y="${top + row * height}"/>`;
    }
  }
  return tiles;
}

save('how-it-works', 880, 672, 'How the project works', ({ ink, muted }) => {
  const paper = ink === THEMES.dark.ink ? '#04260f' : '#ffffff';
  const [first, second, third] = [150, 440, 730]; // the middle of each column
  const write = (text, centre, y) => dots(codesOf(text), centre - text.length * 7.5, y, 1.5);

  const box = (centre, y, title, about, filled = false) =>
    `<rect x="${centre - 109}" y="${y}" width="218" height="98" rx="8" fill="${filled ? ink : 'none'}" stroke="${ink}" stroke-width="2"/>` +
    shape(write(title, centre, y + 13), filled ? paper : ink) +
    label(centre, y + 77, about, filled ? paper : muted, { size: 20 });

  const walls =
    wall(62, 13, [
      { row: 0, x: first },
      { row: 12, x: third },
    ]) +
    wall(326, 15, [
      { row: 0, x: first },
      { row: 14, x: third },
    ]);

  const snakes =
    snake('4 down', first - 10, 47, 1) +
    // the program asks, and DOS answers
    snake('3 right', 265, 174, 1) +
    snake('3 left', 305, 200, 1) +
    snake('3 right', 555, 187, 1) +
    snake('2 down, 29 left, 5 down', third - 10, 255, 1) +
    snake('3 right', 265, 475, 1) +
    snake('3 right', 555, 475, 1) +
    snake('3 down', third - 10, 542, 1);

  return (
    `<defs><path id="brick" d="${dots(picture(BRICKS[2]), 0, 0, 0.625)}"/>` +
    `<path id="post" d="${dots(picture(GATE_POST), 0, 0, 0.625)}"/></defs>` +
    `<g fill="${ink}" opacity=".5">${walls}</g>` +
    shape(snakes, ink) +
    shape(write('YOUR KEYS', first, 4) + write('YOUR SCREEN', third, 626), ink) +
    shape(write('THE APRICOT', third, 95) + write('THE MONITOR', third, 372), ink) +
    box(first, 151, 'DOS CALLS', 'machine.js') +
    box(second, 151, 'SNAKE.EXE', 'on an 8086 · cpu.js', true) +
    box(third, 151, 'SCREEN MEMORY', '80 × 25 characters') +
    box(first, 437, 'DOTS', '800 × 400 · tube.js') +
    box(second, 437, 'PHOSPHOR', 'P39 · shaders.js') +
    box(third, 437, 'GLASS', 'glow, lines and curve')
  );
});

// --- A button for the README ---------------------------------------------------------------------------------

save('play-button', 372, 64, 'Play Snake-Byte in your browser', ({ ink }) => {
  const paper = ink === THEMES.dark.ink ? '#04260f' : '#ffffff';
  const words = dots(codesOf('PLAY IN YOUR BROWSER'), 100, 16, 1.25);
  const pointer = dots([...picture(TAILS.right), ...picture(218), ...picture(HEADS.right)], 14, 16, 1.25);
  return `<rect width="372" height="64" rx="6" fill="${ink}"/><path fill="${paper}" d="${words}${pointer}"/>`;
});

// --- The page's icon -----------------------------------------------------------------------------------------

writeFileSync(
  new URL('../site/icon.svg', import.meta.url),
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><rect width="32" height="32" rx="6"/>${shape(dots(picture(APPLE), 6, 3, 1), '#4dff7a')}</svg>\n`,
);
