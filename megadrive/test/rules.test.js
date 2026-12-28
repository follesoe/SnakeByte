/** The rules of a version for a console, played side by side with the original program. VERSION is its folder. */

import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { after, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { record } from './original.js';

const here = (path) => fileURLToPath(new URL(path, import.meta.url));
const folder = mkdtempSync(join(tmpdir(), 'snake-byte-'));
const HOST = join(folder, 'host');
const version = resolve(process.env.VERSION ?? here('..'));
const sources = ['test/host.c', 'src/rules.c', 'src/mazes.c'].map((file) => join(version, file));
execFileSync('cc', ['-std=c11', '-Wall', '-Wextra', '-Werror', '-fsanitize=undefined,address', '-o', HOST, ...sources]);
after(() => rmSync(folder, { recursive: true }));

const CTRL_E = 5;
const CTRL_I = 9;
const CTRL_Q = 17;
const ENTER = 13;

/** Plays the same keys on both and compares every step. */
function compare(game) {
  const { keys, lines } = record(game);
  const input = keys.join('\n');
  const output = execFileSync(HOST, game.time.map(String), { input, maxBuffer: 1 << 28 })
    .toString()
    .split('\n');
  lines.forEach((line, i) => assert.equal(output[i], line, `pause ${i + 1}`));
  return lines;
}

const numbers = (line, name) =>
  line
    .match(new RegExp(`${name} ([-\\d,+/]+)`))[1]
    .split(/[,+/]/)
    .map(Number);
const field = (line, name) => numbers(line, name)[0];

// PART=1/4 to PART=4/4 are four parts that can run at the same time.
const [part, parts] = (process.env.PART || '1/1').split('/').map(Number);
const cases = [];
const add = (name, run) => cases.push([name, run]);

for (let maze = 1; maze <= 30; maze++) {
  const stage = (maze % 4) + 1;
  add(`maze ${maze} at stage ${stage}, from the first step to the next maze`, () => {
    const next = maze === 30 ? 1 : maze + 1;
    const first = [...Array(stage - 1).fill(CTRL_I), ...Array(maze - 1).fill(CTRL_Q)];
    const finished = (line) => field(line, 'maze') === next && line.startsWith('30000 head 16,24');
    // now and then the autopilot locks itself in; that game is compared too, and then it gets another try
    for (let attempt = 0; attempt < 10; attempt++) {
      const last = compare({
        time: [maze + attempt, (maze * 7) % 60],
        first,
        until: (line, count) => count > first.length * 2 + 2 && (finished(line) || field(line, 'lives') < 3),
      }).at(-1);
      if (!finished(last)) continue;
      assert.equal(field(last, 'lives'), 4);
      assert.ok(field(last, 'score') >= 120 * maze * ((stage + 1) / 2)); // more if extra apples came
      if (maze === 30) assert.equal(field(last, 'stage'), Math.min(4, stage + 1));
      return;
    }
    assert.fail('The autopilot never finished');
  });
}

const STEER = ['i', 'j', 'm', 'k', '1', '3'].map((key) => key.charCodeAt(0));
for (let run = 1; run <= 24; run++) {
  add(`careless game ${run}, until the last life is lost`, () => {
    const special = [ENTER, CTRL_I, CTRL_Q];
    const lines = compare({
      time: [run * 2, 59 - run],
      meddle(random, step) {
        const care = 0.01 + (run % 5) * 0.02;
        if (step > 6000) return CTRL_E;
        if (random < care) return STEER[Math.floor((random / care) * STEER.length)];
        if (random > 0.997) return special[Math.floor(((random - 0.997) / 0.003) * special.length)];
        return undefined;
      },
      until: () => false,
    });
    assert.ok(lines.at(-1).includes('maze'));
  });
}

add('more apples come when time runs out, again and again', () => {
  const square = 'jmki';
  const lines = compare({
    time: [12, 34],
    first: Array(6).fill(0),
    // walk in circles for a while, then let the autopilot clean up
    meddle: (random, step) => (step < 420 ? (step % 4 ? 0 : square.charCodeAt((step / 4) % 4)) : undefined),
    until: (line, count) => count > 8000 || field(line, 'maze') === 2 || field(line, 'lives') < 3,
  });
  assert.ok(lines.some((line) => numbers(line, 'apples')[1] >= 6));
});

cases.forEach(([name, run], i) => {
  if (i % parts === part - 1) test(name, run);
});
