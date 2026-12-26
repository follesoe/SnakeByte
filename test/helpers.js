import { Machine, SCREEN } from '../site/js/machine.js';
import { DISK, decode } from '../site/js/program.js';
import { ADDRESS, Autopilot, peek, startGame } from '../tools/autopilot.js';

export const SECOND = 5e6; // clocks

/** A machine with a stopped clock, so that every run is the same. */
export function machineAt(hours, minutes, seconds, day = 1) {
  const now = new Date(2026, 0, day, hours, minutes, seconds);
  const disk = { exe: decode(DISK.exe), chr: decode(DISK.chr), top: decode(DISK.top) };
  return new Machine(disk, { glyphs: decode(DISK.chr).subarray(128, 128 + 127 * 32), now: () => now });
}

/** The same, a moment into the first maze. */
export function gameAt(...time) {
  const machine = machineAt(...time);
  startGame(machine);
  return machine;
}

/** Lets the autopilot play until a maze is reached. */
export function playUntil(machine, reached, onStep = () => {}) {
  const pilot = new Autopilot(machine);
  for (let step = 0; !reached(); step++) {
    if (step > 200000 || !peek(machine, ADDRESS.lives)) throw new Error('The autopilot got lost');
    machine.run(20000);
    pilot.look();
    onStep(step);
  }
}

export const screenOf = (machine) => machine.mem.subarray(SCREEN, SCREEN + 4000);
export const key = (machine, code) => machine.keys.push(typeof code === 'string' ? code.charCodeAt(0) : code);

/** Milliseconds per move on the real machine, from the time between two steps of the head. */
export function moveTime(machine, stretch) {
  const head = () => `${peek(machine, ADDRESS.headX)},${peek(machine, ADDRESS.headY)}`;
  const next = () => {
    const before = head();
    while (head() === before) machine.run(500);
    return machine.cpu.cycles;
  };
  const start = next();
  return ((next() - start) * stretch) / (SECOND / 1000);
}
