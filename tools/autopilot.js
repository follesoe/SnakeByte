/**
 * Plays Snake-Byte by looking straight into its memory. Used by the tests, and to film the pictures in the README.
 *
 * The addresses belong to version 2.41. They were found by reading the program; see docs/inside-the-program.md.
 */

const DATA = 0x18930; // the program's data segment, once loaded
const WIDTH = 30;
const HEIGHT = 24;

export const ADDRESS = {
  directions: 0xe097, // byte per cell: which way the snake left it
  field: 0xdd8b, // byte per cell, 26 to a column
  headX: 0xe40a,
  headY: 0xe40c,
  tailX: 0xe40e,
  tailY: 0xe410,
  apples: 0xe412,
  maze: 0xe416,
  stage: 0xe418,
  lives: 0xe41a,
  growing: 0xe41c,
  delay: 0xe420,
  score: 0xe43a,
};
export const CELL = { deadly: 0, apple: 1, empty: 2, exit: 3 };

/** Up, left, down and right, numbered as the game does, with their standard keys. */
const MOVES = [
  { x: 0, y: -1, key: 'i' },
  { x: -1, y: 0, key: 'j' },
  { x: 0, y: 1, key: 'm' },
  { x: 1, y: 0, key: 'k' },
];

export const peek = (machine, address) => machine.readWord(DATA + address);
export const poke = (machine, address, value) => machine.writeWord(DATA + address, value);
export const cellAddress = (x, y) => DATA + ADDRESS.field + 26 * x + y;

const index = (x, y) => x * 32 + y;

/** The cells of the snake, tail first. */
function snake(machine) {
  const head = index(peek(machine, ADDRESS.headX), peek(machine, ADDRESS.headY));
  const body = [];
  let x = peek(machine, ADDRESS.tailX);
  let y = peek(machine, ADDRESS.tailY);
  while (body.length < WIDTH * HEIGHT) {
    body.push(index(x, y));
    if (index(x, y) === head) break;
    const move = MOVES[machine.mem[DATA + ADDRESS.directions + 26 * x + y] & 3];
    x += move.x;
    y += move.y;
  }
  return body;
}

/** The shortest way from the head to a goal, counting on the tail to move out of the way. */
function route(machine, body, growing, isGoal) {
  const start = body[body.length - 1];
  const freeAfter = new Map(body.map((cell, i) => [cell, i + growing + 1]));
  const cameFrom = new Map([[start, null]]);
  let edge = [start];
  for (let steps = 1; edge.length; steps++) {
    const next = [];
    for (const from of edge) {
      for (const move of MOVES) {
        const x = (from >> 5) + move.x;
        const y = (from & 31) + move.y;
        const cell = index(x, y);
        if (x < 1 || x > WIDTH || y < 1 || y > HEIGHT || cameFrom.has(cell)) continue;
        const goal = isGoal(cell, x, y);
        const code = machine.mem[cellAddress(x, y)];
        const busy = freeAfter.has(cell) ? freeAfter.get(cell) > steps : code === CELL.deadly || code === CELL.exit;
        if (busy && !goal) continue;
        cameFrom.set(cell, from);
        if (goal) {
          const path = [];
          for (let at = cell; at !== start; at = cameFrom.get(at)) path.unshift(at);
          return path;
        }
        next.push(cell);
      }
    }
    edge = next;
  }
  return null;
}

const directionTo = (from, to) => MOVES.findIndex((move) => index((from >> 5) + move.x, (from & 31) + move.y) === to);

/** The key for the next move. */
function decide(machine) {
  const body = snake(machine);
  const head = body[body.length - 1];
  const growing = peek(machine, ADDRESS.growing);
  const code = (x, y) => machine.mem[cellAddress(x, y)];

  // to the exit if it is open, or to an apple if the way back to the tail stays open afterwards
  const exit = route(machine, body, growing, (cell, x, y) => code(x, y) === CELL.exit);
  if (exit) return MOVES[directionTo(head, exit[0])].key;
  const apple = route(machine, body, growing, (cell, x, y) => code(x, y) === CELL.apple);
  if (apple) {
    const after = [...body, ...apple].slice(Math.max(0, apple.length - growing));
    if (route(machine, after, growing + 6, (cell) => cell === after[0])) {
      return MOVES[directionTo(head, apple[0])].key;
    }
  }

  // otherwise stay alive: the step that leaves the longest way to the tail
  let best = null;
  let longest = -1;
  for (const move of MOVES) {
    const x = (head >> 5) + move.x;
    const y = (head & 31) + move.y;
    const cell = index(x, y);
    if (x < 2 || x >= WIDTH || y < 2 || y >= HEIGHT) continue;
    if (body.indexOf(cell) > 0 || (code(x, y) === CELL.deadly && cell !== body[0])) continue;
    const after = [...body, cell].slice(growing ? 0 : 1);
    const way = route(machine, after, growing, (goal) => goal === after[0]);
    if (way && way.length > longest) {
      longest = way.length;
      best = move;
    }
  }
  return best && best.key;
}

/** Call often while the machine runs: it types a key whenever the snake has moved and has to turn. */
export class Autopilot {
  constructor(machine) {
    this.machine = machine;
    this.position = '';
    this.moves = 0;
  }

  look() {
    const { machine } = this;
    const position = [ADDRESS.headX, ADDRESS.headY, ADDRESS.maze].map((address) => peek(machine, address)).join();
    if (position === this.position || peek(machine, ADDRESS.headY) <= 1) return;
    this.position = position;
    this.moves++;
    const key = decide(machine);
    if (key) machine.keys.push(key.charCodeAt(0));
  }
}

/** Runs from the DOS command to the first maze, accepting the standard keys. */
export function startGame(machine) {
  while (!machine.waiting) machine.run(20000);
  machine.keys.push(32);
  machine.run(4e6);
  for (let i = 0; i < 6; i++) {
    machine.keys.push(13);
    machine.run(2.5e6);
  }
}
