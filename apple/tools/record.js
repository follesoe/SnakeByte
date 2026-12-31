/**
 * Lets the original program play, and writes down what it did for the tests: record.js. Each file has the minute and the
 * second when the game was started, and then a line for each key it looked for and each pause it made. A pause is everything
 * the original knew at that moment, as one number.
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { fileURLToPath } from 'node:url';
import { isMainThread, parentPort, Worker, workerData } from 'node:worker_threads';
import { record } from '../../megadrive/test/original.js';

const CTRL_E = 5;
const CTRL_I = 9;
const ENTER = 13;
const CTRL_Q = 17;
const STEER = ['i', 'j', 'm', 'k', '1', '3'].map((key) => key.charCodeAt(0));
const number = (line, name) => Number(line.match(new RegExp(`${name} (\\d+)`))[1]);

/** The autopilot goes from the first step in a maze to the next maze. */
function finished(maze) {
  const stage = (maze % 4) + 1;
  const next = maze === 30 ? 1 : maze + 1;
  const first = [...Array(stage - 1).fill(CTRL_I), ...Array(maze - 1).fill(CTRL_Q)];
  const done = (line) => line.startsWith('30000 head 16,24') && number(line, 'maze') === next;
  for (let attempt = 0; ; attempt++) {
    const time = [maze + attempt, (maze * 7) % 60];
    const until = (line, count) => count > first.length * 2 + 2 && (done(line) || number(line, 'lives') < 3);
    const game = { time, ...record({ time, first, until }) };
    // now and then it locks itself in
    if (done(game.lines.at(-1)) || attempt > 20) return game;
  }
}

/** Somebody who presses anything now and then, until the last life is lost. */
function careless(run) {
  const special = [ENTER, CTRL_I, CTRL_Q];
  const care = 0.01 + (run % 5) * 0.02;
  const time = [run * 2, 59 - run];
  const meddle = (random, step) => {
    if (step > 1500) return CTRL_E;
    if (random < care) return STEER[Math.floor((random / care) * STEER.length)];
    if (random > 0.997) return special[Math.floor(((random - 0.997) / 0.003) * special.length)];
    return undefined;
  };
  return { time, ...record({ time, meddle, until: () => false }) };
}

/** Walks in circles until more apples come, and more. */
function late() {
  const time = [12, 34];
  const meddle = (random, step) => (step < 420 ? (step % 4 ? 0 : 'jmki'.charCodeAt((step / 4) % 4)) : undefined);
  const until = (line, count) => count > 8000 || number(line, 'maze') === 2 || number(line, 'lives') < 3;
  return { time, ...record({ time, first: Array(6).fill(0), meddle, until }) };
}

const JOBS = [
  ...Array.from({ length: 30 }, (_, i) => [`maze-${String(i + 1).padStart(2, '0')}`, () => finished(i + 1)]),
  ...Array.from({ length: 12 }, (_, i) => [`careless-${String(i + 1).padStart(2, '0')}`, () => careless(i + 1)]),
  ['late', late],
];

function numberOf(text) {
  let sum = 2166136261;
  for (const byte of Buffer.from(text)) sum = Math.imul(sum ^ byte, 16777619) >>> 0;
  return sum;
}

if (isMainThread) {
  mkdirSync(new URL('../SnakeByteKit/Tests/SnakeByteKitTests/Recordings/', import.meta.url), { recursive: true });
  const threads = Math.max(1, cpus().length - 2);
  let pauses = 0;
  await Promise.all(
    Array.from({ length: threads }, (_, thread) => {
      const worker = new Worker(fileURLToPath(import.meta.url), { workerData: { thread, threads } });
      worker.on('message', (count) => (pauses += count));
      return new Promise((done, failed) => worker.on('exit', done).on('error', failed));
    }),
  );
  console.log(`${JOBS.length} games, ${pauses} pauses`);
} else {
  const { thread, threads } = workerData;
  JOBS.forEach(([name, play], i) => {
    if (i % threads !== thread) return;
    const { time, keys, lines } = play();
    const rows = [time.join(' ')];
    // the original looks for a key more often than it pauses, or less often
    for (let j = 0; j < Math.max(keys.length, lines.length); j++) {
      rows.push(`${keys[j] ?? '-'} ${j < lines.length ? numberOf(lines[j]).toString(16) : '-'}`);
    }
    writeFileSync(new URL(`../SnakeByteKit/Tests/SnakeByteKitTests/Recordings/${name}.txt`, import.meta.url), `${rows.join('\n')}\n`);
    parentPort.postMessage(lines.length);
  });
}
