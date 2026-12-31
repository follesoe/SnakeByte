/** Writes the 30 mazes as Swift: mazes.js > ../SnakeByteKit/Sources/SnakeByteKit/Mazes.swift */

import { readFileSync } from 'node:fs';

// which was made from the original program by ../../megadrive/tools/extract.js
const source = readFileSync(new URL('../../megadrive/src/mazes.c', import.meta.url), 'utf8');

const KINDS = {
  ACROSS: (brick, row, from, to) => `.across(row: ${row}, ${from}...${to}, brick: ${brick})`,
  DOWN: (brick, column, from, to) => `.down(column: ${column}, ${from}...${to}, brick: ${brick})`,
  BRICK: (brick, x, y) => `.brick(Cell(${x}, ${y}), brick: ${brick})`,
  GAP: (brick, x, y) => `.gap(Cell(${x}, ${y}))`,
};

function wallsOf(name) {
  const body = source.match(new RegExp(`const Wall ${name}\\[\\] = \\{([\\s\\S]*?)\\n\\};`))[1];
  return [...body.matchAll(/\{(\w+), (\d+), (\d+), (\d+), (\d+)\}/g)]
    .filter(([, kind]) => kind !== 'END')
    .map(([, kind, ...numbers]) => KINDS[kind](...numbers.map(Number)));
}

const list = (walls, space) => (walls.length ? `[\n${walls.map((wall) => `${space}    ${wall},\n`).join('')}${space}]` : '[]');
const mazes = Array.from({ length: 30 }, (_, i) => `        ${list(wallsOf(`maze${i + 1}`), '        ')},`);

console.log(`// Made by tools/mazes.js from the original program. Do not edit.

extension Maze {
    static let frame: [Wall] = ${list(wallsOf('frame'), '    ')}

    static let all: [[Wall]] = [
${mazes.join('\n')}
    ]
}`);
