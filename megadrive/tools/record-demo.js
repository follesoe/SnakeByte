// The game that a console plays while nobody else does. It is played on the original program, by tools/autopilot.js.
// Makes demo.c and demo.h: record-demo.js FOLDER MAZE

import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { record } from '../test/original.js';

const CTRL_Q = 17; // skips a maze
const STEPS_AFTERWARDS = 30; // in the next maze, before it fades out
const KEYS = [...'ijmk'].map((key) => key.charCodeAt(0)); // up, left, down, right: numbered as the directions are
const [folder, maze] = [process.argv[2], Number(process.argv[3])];
const number = (line, name) => Number(line.match(new RegExp(`${name} (\\d+)`))[1]);
const direction = (line) => Number(line.match(/head \d+,\d+,(\d)/)[1]);
const entered = (wanted) => (line) => number(line, 'maze') === wanted && line.startsWith('30000 head 16,24');

let best;
for (let attempt = 0; attempt < 12; attempt++) {
  let end = Infinity;
  const until = (line, count) => {
    if (entered(maze + 1)(line)) end = Math.min(end, count + STEPS_AFTERWARDS);
    return number(line, 'lives') < 3 || count >= end;
  };
  const game = record({ time: [attempt * 5, attempt * 7], first: [0, ...Array(maze - 1).fill(CTRL_Q)], until });
  if (game.lines.some(entered(maze + 1)) && (!best || game.lines.length < best.lines.length)) best = game;
}
const { lines, typed } = best;
const start = lines.findIndex(entered(maze));
const seed = number(lines[start - 1], 'seed');

// The autopilot types a key for every step. Only those that make a difference are kept.
const pairs = [];
let last = 0;
for (const [pause, key] of typed) {
  const way = KEYS.indexOf(key);
  if (pause <= start || way < 0 || way === direction(lines[pause - 1])) continue;
  let wait = pause - start - last;
  if (wait > 255) throw new Error(`nothing happens for ${wait} steps`);
  pairs.push([wait, key]);
  last = pause - start;
}
pairs.push([lines.length - 1 - start - last, 0]);

const rows = [];
for (let i = 0; i < pairs.length; i += 12)
  rows.push(
    `    ${pairs
      .slice(i, i + 12)
      .map((pair) => pair.join(', '))
      .join(',  ')},\n`,
  );
const header = '/* Made by tools/record-demo.js. Do not edit. */\n\n';
writeFileSync(
  join(folder, 'demo.c'),
  `${header}#include "demo.h"\n\nconst uint8_t demo_keys[] = {\n${rows.join('')}};\n`,
);
writeFileSync(
  join(folder, 'demo.h'),
  `${header}#ifndef DEMO_H\n#define DEMO_H\n\n#include <stdint.h>\n\n#define DEMO_MAZE ${maze}\n#define DEMO_SEED ${seed}UL\n/* See start_demo in machine.h */\nextern const uint8_t demo_keys[];\n\n#endif\n`,
);
console.log(`maze ${maze}: ${lines.length - start} steps, ${pairs.length} keys`);
