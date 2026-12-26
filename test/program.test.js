import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { DISK, decode } from '../site/js/program.js';
import { translate } from '../site/js/translation.js';
import { machineAt, playUntil, screenOf } from './helpers.js';
import { ADDRESS, peek, startGame } from '../tools/autopilot.js';

const original = (name) => readFileSync(new URL(`../original/${name}`, import.meta.url));
const md5 = (bytes) => createHash('md5').update(bytes).digest('hex');

test('the page carries the original files, unmodified', () => {
  assert.equal(md5(original('SNAKE.EXE')), 'bae93680b4b72e8d2806040204d72812');
  assert.deepEqual(Buffer.from(decode(DISK.exe)), original('SNAKE.EXE'));
  assert.deepEqual(Buffer.from(decode(DISK.chr)), original('SNAKE.CHR'));
});

test('three mazes run exactly as they always have', () => {
  // The digest was taken from the version whose feel was approved against memories of the real machine. It covers
  // every screen along the way and the clock count. If a change alters it on purpose, update it here.
  const machine = machineAt(9, 15, 30);
  const digest = createHash('sha256');
  startGame(machine);
  playUntil(
    machine,
    () => peek(machine, ADDRESS.maze) === 4,
    (step) => step % 10 || digest.update(screenOf(machine)),
  );
  assert.equal(`${digest.digest('hex').slice(0, 16)} ${machine.cpu.cycles}`, 'f3f96cdd66385d7b 443531198');
});

test('switching to English and back leaves no trace', () => {
  const machine = machineAt(9, 15, 30);
  while (!machine.waiting) machine.run(20000);
  assert.match(machine.text(), /S P I E L A N L E I T U N G/);
  const before = machine.mem.slice();
  translate(machine, 'en');
  assert.match(machine.text(), /H O W {3}T O {3}P L A Y/);
  assert.doesNotMatch(machine.text(), /Schlange|Aepfel|Bild|gefressen|Kopf/);
  translate(machine, 'de');
  assert.ok(Buffer.from(before).equals(Buffer.from(machine.mem)));
});
