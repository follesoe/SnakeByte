/**
 * Takes the mazes and the title out of the original program, and writes them as C.
 *
 * The walls are recorded while the 1983 program draws them on the emulated 8086. The title is read from its screen.
 *
 *   node megadrive/tools/extract.js [FOLDER]
 *
 * FOLDER is where the C goes, if not to megadrive/src.
 */

import { writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { CS, SP, SS } from '../../site/js/cpu.js';
import { ADDRESS, CELL, cellAddress, peek, poke } from '../../tools/autopilot.js';
import { SCREEN } from '../../site/js/machine.js';
import { gameAt, machineAt } from '../../test/helpers.js';

const folder = process.argv[2] ?? fileURLToPath(new URL('../src', import.meta.url));
const save = (name, text) => writeFileSync(resolve(folder, name), text);
const HEADER = '/* Made by tools/extract.js from the original program. Do not edit. */\n\n';

// --- The mazes -----------------------------------------------------------------------------------------------

const CODE = 0x1010; // the segment of Jakobs' own code, once loaded
const DRAW_MAZE = 0x1e3a;
const DRAW_MAZE_END = 0x30c1;
const PROCEDURES = {
  0x1d61: { name: 'ACROSS', arguments: 4 }, // brick, row, from column, to column
  0x1d9f: { name: 'DOWN', arguments: 4 }, // brick, column, from row, to row
  0x0724: { name: 'BRICK', arguments: 3 }, // brick, column, row
  0x059b: { name: 'GAP', arguments: 2 }, // column, row
};
const CTRL_Q = 17;
const FIRST_SNAKE = 188;
const LAST_SNAKE = 235;

/** The drawing instructions of a maze, in the order the program gives them. */
function wallsOf(number) {
  const machine = gameAt(9, 15, 30);
  const { cpu } = machine;
  machine.run(4e6);
  poke(machine, ADDRESS.maze, number === 1 ? 30 : number - 1);
  machine.keys.push(CTRL_Q);

  const walls = [];
  let drawing = 0; // maze 30 begins by drawing maze 25, so this can be 2
  let inside = -1; // where the current instruction returns to; what it calls in turn does not count
  for (;;) {
    if (cpu.segs[CS] === CODE) {
      const stack = (i) => machine.readWord((cpu.segs[SS] << 4) + ((cpu.regs[SP] + i * 2) & 0xffff));
      if (cpu.ip === DRAW_MAZE) drawing++;
      else if (drawing && cpu.ip === DRAW_MAZE_END && --drawing === 0) break;
      else if (cpu.ip === inside) inside = -1;
      const procedure = drawing && inside < 0 && PROCEDURES[cpu.ip];
      if (procedure) {
        // Pascal pushes arguments from left to right; the wall procedures have a link to their parent on top
        const last = procedure.arguments === 4 ? 2 : 1;
        const values = Array.from({ length: procedure.arguments }, (_, i) => stack(last + i)).reverse();
        walls.push([procedure.name, ...values]);
        inside = stack(0);
      }
    }
    cpu.step();
  }
  check(machine, number, walls);
  return walls;
}

/** The instructions must give exactly the field and the picture that the program has in memory. */
function check(machine, number, walls) {
  const cells = new Map();
  const set = (x, y, brick) => cells.set(`${x},${y}`, brick);
  for (const [name, ...v] of walls) {
    if (name === 'ACROSS') for (let x = v[2]; x <= v[3]; x++) set(x, v[1], v[0]);
    if (name === 'DOWN') for (let y = v[2]; y <= v[3]; y++) set(v[1], y, v[0]);
    if (name === 'BRICK') set(v[1], v[2], v[0]);
    if (name === 'GAP') cells.delete(`${v[0]},${v[1]}`);
  }
  for (let x = 1; x <= 30; x++) {
    for (let y = 1; y <= 24; y++) {
      const brick = cells.get(`${x},${y}`);
      const solid = machine.mem[cellAddress(x, y)] === CELL.deadly;
      const word = machine.readWord(SCREEN + ((y - 1) * 80 + 2 * x - 1) * 2);
      const shown = (word & 0x7ff) - machine.fontBase;
      if (solid !== (brick !== undefined) || (solid && shown !== 166 + 2 * brick)) {
        throw new Error(`Maze ${number} differs at ${x}, ${y}`);
      }
    }
  }
}

const mazes = Array.from({ length: 30 }, (_, i) => wallsOf(i + 1));
const FRAME = 4; // every maze starts with the same four outer walls
const frame = mazes[0].slice(0, FRAME);
let source = `${HEADER}#include "mazes.h"\n\n`;
const list = (walls) =>
  walls
    .map(([name, ...v]) => `    {${name}, ${(name === 'GAP' ? [0, ...v] : v).concat(0).slice(0, 4).join(', ')}},\n`)
    .join('');
source += `const Wall frame[] = {\n${list(frame)}    {END, 0, 0, 0, 0},\n};\n\n`;
mazes.forEach((walls, i) => {
  if (JSON.stringify(walls.slice(0, FRAME)) !== JSON.stringify(frame))
    throw new Error(`Maze ${i + 1} has another frame`);
  source += `static const Wall maze${i + 1}[] = {\n${list(walls.slice(FRAME))}    {END, 0, 0, 0, 0},\n};\n\n`;
});
source += `const Wall *const mazes[MAZES] = {\n${mazes.map((_, i) => `    maze${i + 1},\n`).join('')}};\n`;
// --- The name of the game, written with snakes ------------------------------------------------------------------

const COLUMNS = 80;
const LOGO_ROWS = 15;
const LOGO_COLUMNS = 30;
/** Where the two words are on the title screen: rows, first character, and the column they get here. */
const WORDS = [
  { from: 4, to: 11, first: 10, column: 0 },
  { from: 12, to: 19, first: 17, column: 3 },
];

const machine = machineAt(9, 15, 30);
while (!machine.text().includes('Copyrights 12.1983 by Roland Jakobs')) machine.run(20000);
const logo = Array.from({ length: LOGO_ROWS }, () => Array(LOGO_COLUMNS).fill(0));
for (const { from, to, first, column } of WORDS) {
  for (let y = from; y < to; y++) {
    for (let x = column; first + 2 * (x - column) < COLUMNS - 2 && x < LOGO_COLUMNS; x++) {
      const code = (machine.readWord(SCREEN + (y * COLUMNS + first + 2 * (x - column)) * 2) & 0x7ff) - machine.fontBase;
      if (code >= FIRST_SNAKE && code <= LAST_SNAKE) logo[y - 4][x] = code & ~1;
    }
  }
}
source += `\n/* The title screen: the snakes, by their characters in SNAKE.CHR */\n`;
source += `const uint8_t logo[LOGO_ROWS][LOGO_COLUMNS] = {\n${logo.map((row) => `    {${row.join(', ')}},\n`).join('')}};\n`;
save('mazes.c', source);

console.log(`${mazes.flat().length} drawing instructions for ${mazes.length} mazes`);
