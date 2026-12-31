/**
 * Puts recordings of the original program into test/recordings, for the disc of `make test-iso`. The console plays them
 * and compares every pause of the game with the original: disc.js [MAZE...] plays these mazes a second time, with
 * pictures and at the speed of a game, and disc.js only MAZE... nothing else. 12:1 is maze 12 with camera 1.
 */

import { execFile } from 'node:child_process';
import { mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

const run = promisify(execFile);
const recorder = fileURLToPath(new URL('../../megadrive/test/recording.js', import.meta.url));
const folder = new URL('./recordings/', import.meta.url);
const MAZES = 30;

// The same as in ../src/machine.cpp
function numberOf(text) {
  let number = 2166136261;
  for (const byte of Buffer.from(text)) number = Math.imul(number ^ byte, 16777619) >>> 0;
  return number;
}

function fileOf({ time, keys, lines }, paced) {
  const rows = [`${time[0]} ${time[1]} ${paced}`];
  for (let i = 0; i < Math.max(keys.length, lines.length); i++) {
    // -1 and 0 when there are no more of them
    rows.push(`${keys[i] ?? -1} ${i < lines.length ? numberOf(lines[i]).toString(16) : 0}`);
  }
  return rows.join('\n') + '\n';
}

const recordings = [];
const waiting = Array.from({ length: MAZES }, (_, i) => i + 1);
async function work() {
  for (let maze = waiting.shift(); maze; maze = waiting.shift()) {
    const { stdout } = await run('node', [recorder, String(maze)], { maxBuffer: 1 << 26 });
    recordings[maze] = JSON.parse(stdout);
  }
}
await Promise.all(Array.from({ length: Math.max(1, cpus().length >> 1) }, work));

rmSync(folder, { recursive: true, force: true });
mkdirSync(folder, { recursive: true });
const only = process.argv[2] === 'only';
const again = process.argv.slice(only ? 3 : 2).map((place) => place.split(':').map(Number));
const files = [
  ...recordings.slice(only ? recordings.length : 1).map((recording) => fileOf(recording, 0)),
  ...again.map(([maze, camera = 0]) => fileOf(recordings[maze], camera + 1)),
];
files.forEach((file, i) => writeFileSync(new URL(`${String(i + 1).padStart(2, '0')}.txt`, folder), file));
console.log(`${files.length} recordings, ${recordings.reduce((sum, { lines }) => sum + lines.length, 0)} pauses`);
