/** What the README says about the program, checked against the running program. */

import assert from 'node:assert/strict';
import { test } from 'node:test';
import { STRETCH } from '../site/js/machine.js';
import { ADDRESS, CELL, cellAddress, peek, poke } from '../tools/autopilot.js';
import { SECOND, gameAt, key, moveTime, playUntil } from './helpers.js';

const CTRL_Q = 17;
const CTRL_I = 9;
const ENTER = 13;

function firstApple(machine) {
  for (let x = 1; x <= 30; x++) {
    for (let y = 1; y <= 24; y++) if (machine.mem[cellAddress(x, y)] === CELL.apple) return [x, y];
  }
  return null;
}

function predictedApple(minutes, seconds) {
  let seed = 54328 + 100 * minutes + seconds;
  const random = (n) => {
    seed = (seed * 9749) % 131072;
    return Math.trunc((seed / 131072) * n) + 1;
  };
  return [random(28) + 1, random(22) + 1];
}

test('the first apple follows from the minute and second of the start', () => {
  for (const [minutes, seconds] of [
    [15, 30],
    [15, 31],
    [0, 0],
    [59, 59],
    [42, 7],
  ]) {
    assert.deepEqual(firstApple(gameAt(9, minutes, seconds)), predictedApple(minutes, seconds));
  }
  assert.deepEqual(firstApple(gameAt(17, 15, 30, 20)), predictedApple(15, 30));
});

test('the snake gets faster with every step, down to a fixed limit', () => {
  const machine = gameAt(9, 15, 30);
  machine.run(4e6);
  for (const [delay, milliseconds] of [
    [5000, 98],
    [4000, 80],
    [3000, 61],
    [2000, 43],
    [1000, 24],
  ]) {
    poke(machine, ADDRESS.delay, delay);
    assert.ok(Math.abs(moveTime(machine, STRETCH) - milliseconds) < 1.5, `${delay}`);
  }
  assert.ok(peek(machine, ADDRESS.delay) >= 997);
  poke(machine, ADDRESS.delay, 4000);
  moveTime(machine, STRETCH);
  assert.ok(peek(machine, ADDRESS.delay) < 4000);
});

test('Enter pauses the game until the next key', () => {
  const machine = gameAt(9, 15, 30);
  machine.run(4e6);
  key(machine, ENTER);
  machine.run(SECOND / 5);
  const row = peek(machine, ADDRESS.headY);
  machine.run(4 * SECOND);
  assert.equal(peek(machine, ADDRESS.headY), row);
  key(machine, ' ');
  machine.run(SECOND / 2);
  assert.ok(peek(machine, ADDRESS.headY) < row);
});

test('Ctrl+I raises the stage and keeps the score, Ctrl+Q skips a maze and wipes it', () => {
  const machine = gameAt(9, 15, 30);
  machine.run(4e6);
  poke(machine, ADDRESS.score, 500);
  key(machine, CTRL_I);
  machine.run(SECOND / 5);
  assert.deepEqual([peek(machine, ADDRESS.stage), peek(machine, ADDRESS.score)], [2, 500]);
  key(machine, CTRL_Q);
  machine.run(SECOND);
  assert.deepEqual([peek(machine, ADDRESS.maze), peek(machine, ADDRESS.score)], [2, 0]);
});

test('a flawless maze is worth 120 points times its number', () => {
  const machine = gameAt(9, 15, 30);
  playUntil(machine, () => peek(machine, ADDRESS.maze) === 3);
  assert.equal(peek(machine, ADDRESS.score), 120 + 240);
});

test('after maze 30 comes maze 1 at the next stage', () => {
  const machine = gameAt(9, 15, 30);
  machine.run(4e6);
  poke(machine, ADDRESS.maze, 30);
  playUntil(machine, () => peek(machine, ADDRESS.maze) !== 30);
  assert.deepEqual([peek(machine, ADDRESS.maze), peek(machine, ADDRESS.stage)], [1, 2]);
});

test('three more apples appear when 70 steps pass without eating', () => {
  const machine = gameAt(9, 15, 30);
  const apples = () => {
    let count = 0;
    for (let x = 1; x <= 30; x++) {
      for (let y = 1; y <= 24; y++) if (machine.mem[cellAddress(x, y)] === CELL.apple) count++;
    }
    return count;
  };
  // walk in a square, away from the apple
  const before = apples();
  let steps = 0;
  let last = '';
  let turn = 0;
  let leg = -6; // first away from the bottom wall
  while (apples() === before && steps < 100) {
    machine.run(20000);
    const at = `${peek(machine, ADDRESS.headX)},${peek(machine, ADDRESS.headY)}`;
    if (at === last) continue;
    last = at;
    steps++;
    if (++leg === 4) {
      leg = 0;
      key(machine, 'jmki'[turn++ % 4]);
    }
  }
  machine.run(SECOND / 50); // they are placed one by one
  assert.equal(apples(), before + 3);
  assert.ok(steps >= 69 && steps <= 72, `${steps} steps`);
});

test('the unused plum would cost a life', () => {
  const machine = gameAt(9, 15, 30);
  machine.run(4e6);
  const plum = cellAddress(peek(machine, ADDRESS.headX), peek(machine, ADDRESS.headY) - 4);
  assert.equal(machine.mem[plum], CELL.empty);
  machine.mem[plum] = CELL.deadly;
  machine.run(SECOND);
  assert.equal(peek(machine, ADDRESS.lives), 2);
});
