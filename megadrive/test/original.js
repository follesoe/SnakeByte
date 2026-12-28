/** Plays the original program and writes down what happens, to compare the Mega Drive version with. */

import { CS, SP, SS } from '../../site/js/cpu.js';
import { SCREEN } from '../../site/js/machine.js';
import { ADDRESS, Autopilot, cellAddress, peek } from '../../tools/autopilot.js';
import { machineAt } from '../../test/helpers.js';

/** Procedures in Jakobs' code, and the rest of his variables. */
const CODE = 0x1010;
const LOOK_FOR_KEY = 0x001c;
const COUNT = 0x0380;
const NEW_GAME = 0x317a;
const AFTER_GAME = 0x35ab;
const DATA = 0x18930;
const MORE = {
  direction: 0xe3c6,
  tailDirection: 0xe3ca,
  extra: 0xe414,
  timer: 0xe41e,
  firstDelay: 0xe422,
  seed: 0xe43e,
  gameOver: 0xe442,
  mazeOver: 0xe444,
  allEaten: 0xe446,
  dead: 0xe448,
  flawless: 0xe44c,
};
const EMPTY_PICTURE = 160;
const PAUSE = 30000;
const LONGEST_WORK = 5e6; // instructions between two pauses

const hex = (value) => value.toString(16).padStart(8, '0');
const add = (hash, value) => (Math.imul(hash, 31) + value) >>> 0;

/** The drawing in a cell, by its character. */
function shown(machine, x, y) {
  const code = (machine.readWord(SCREEN + ((y - 1) * 80 + 2 * x - 1) * 2) & 0x7ff) - machine.fontBase;
  return code === EMPTY_PICTURE || code === 32 ? 0 : code;
}

const pictureOf = (machine) =>
  Array.from({ length: 24 }, (_, y) => Array.from({ length: 30 }, (_, x) => shown(machine, x + 1, y + 1)));

/** Everything the game knows, in the words of host.c. */
function describe(machine, rounds) {
  const word = (name) => peek(machine, ADDRESS[name] ?? MORE[name]);
  const byte = (name) => machine.mem[DATA + MORE[name]];
  const long = (address) => (peek(machine, address) | (peek(machine, address + 2) << 16)) >> 0;
  let field = 0;
  let picture = 0;
  for (let x = 1; x <= 30; x++) {
    for (let y = 1; y <= 24; y++) {
      field = add(field, machine.mem[cellAddress(x, y)]);
      picture = add(picture, shown(machine, x, y));
    }
  }
  for (let y = 11; y <= 19; y++) picture = add(picture, shown(machine, 32, y));
  const signed = (value) => (value << 16) >> 16;
  return (
    `${rounds} head ${word('headX')},${word('headY')},${byte('direction')} ` +
    `tail ${word('tailX')},${word('tailY')},${byte('tailDirection')} apples ${word('apples')}+${word('extra')} ` +
    `maze ${word('maze')} stage ${word('stage')} lives ${word('lives')} growing ${word('growing')} ` +
    `timer ${signed(word('timer'))} delay ${word('delay')}/${word('firstDelay')} score ${long(ADDRESS.score)} ` +
    `flags ${['allEaten', 'mazeOver', 'dead', 'gameOver', 'flawless'].map(byte).join('')} seed ${long(MORE.seed)} ` +
    `field ${hex(field)} picture ${hex(picture)}`
  );
}

/**
 * Plays one game, or a part of it.
 *
 * @param {object} game
 * @param {[number, number]} game.time minute and second of the start
 * @param {number[]} [game.first] keys to begin with, one for each step
 * @param {(random: number, step: number) => number | undefined} [game.meddle] a key instead of the autopilot's
 * @param {(line: string, step: number) => boolean} game.until stops when this says so
 * @returns {object} keys: the answer to each look at the keyboard. typed: the same for steering only, with the number
 *   of the pause that follows. lines: the state at each pause. cycles: the processor's clock at each pause, without the
 *   time spent counting. pictures: the drawings in the field during the long pauses
 */
export function record({ time, first = [], meddle = () => undefined, until }) {
  const machine = machineAt(9, ...time);
  const { cpu } = machine;
  const pilot = new Autopilot(machine);
  const waitingKeys = [...first];
  const keys = [];
  const lines = [];
  const cycles = [];
  const typed = [];
  const pictures = {};
  let playing = false;
  let accept = false;
  let idle = 0;
  let chance = time[0] * 60 + time[1] + 1;
  const random = () => (chance = (chance * 48271) % 2147483647) / 2147483647;

  machine.keys.push(32); // past the instructions
  for (;;) {
    if (machine.waiting && !machine.keys.length) machine.keys.push(32);
    if (cpu.segs[CS] === CODE) {
      const stack = (i) => machine.readWord((cpu.segs[SS] << 4) + ((cpu.regs[SP] + i * 2) & 0xffff));
      if (cpu.ip === COUNT) {
        const rounds = stack(1);
        if (playing) {
          lines.push(describe(machine, rounds));
          cycles.push(cpu.cycles);
          if (rounds === PAUSE) pictures[lines.length - 1] = pictureOf(machine);
          if (until(lines.at(-1), lines.length)) break;
        }
        idle = 0;
        // skip the counting itself: it takes nearly all the time and changes nothing
        cpu.ip = stack(0);
        cpu.regs[SP] += 4;
        continue;
      }
      if (cpu.ip === NEW_GAME) playing = true;
      if (cpu.ip === AFTER_GAME) break;
      if (cpu.ip === LOOK_FOR_KEY) {
        if (!playing)
          machine.keys = (accept = !accept) ? [13] : []; // the standard keys, and room to empty the keyboard
        else {
          // the game looks once for each step, and when it empties the keyboard or waits to go on
          const steering = stack(0) === 0x1b65;
          machine.keys.length = 0;
          if (steering) {
            pilot.look();
            const other = waitingKeys.length ? waitingKeys.shift() : meddle(random(), lines.length);
            if (other !== undefined) machine.keys = other ? [other] : [];
            typed.push([lines.length, machine.keys[0] ?? 0]);
          } else if (keys.at(-1) === 0) machine.keys = [32];
          keys.push(machine.keys[0] ?? 0);
        }
      }
    }
    if (++idle > LONGEST_WORK) throw new Error('The original program is stuck');
    machine.waiting = false;
    cpu.step();
  }
  return { keys, typed, lines, cycles, pictures };
}
