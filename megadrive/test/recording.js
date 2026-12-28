/** Prints a recording of the original program as JSON, for test/play_in_console.py: recording.js MAZE */

import { record } from './original.js';

const CTRL_I = 9;
const CTRL_Q = 17;
const maze = Number(process.argv[2]);
const stage = (maze % 4) + 1;
const next = maze === 30 ? 1 : maze + 1;
// the first look finds nothing, because button B has to go down first
const first = [0, ...Array(stage - 1).fill(CTRL_I), ...Array(maze - 1).fill(CTRL_Q)];
const number = (line, name) => Number(line.match(new RegExp(`${name} (\\d+)`))[1]);
const finished = (line) => number(line, 'maze') === next && line.startsWith('30000 head 16,24');

for (let attempt = 0; ; attempt++) {
  const time = [4 + (maze % 8) + attempt, (maze * 13) % 60];
  const until = (line, count) => count > first.length * 2 + 2 && (finished(line) || number(line, 'lives') < 3);
  const game = record({ time, first, until });
  if (!finished(game.lines.at(-1)) && attempt < 20) continue;
  process.stdout.write(JSON.stringify({ time, ...game }));
  break;
}
