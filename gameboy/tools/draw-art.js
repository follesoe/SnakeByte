// Turns the pictures into tiles for the Game Boy. Makes src/art.c and src/art.h.
//
// The memory for tiles has three blocks of 128. In a game the first and the last hold the field, dot by dot, and everything
// else has to fit in the one in the middle, which the panel, the tower and the sprites share.

import { readFileSync, writeFileSync } from 'node:fs';
import { Canvas } from './canvas.js';
import * as colour from './colour.js';
import * as ending from './ending.js';
import { numbers, page, small, write } from './letters.js';
import * as pictures from './pictures.js';
import { drawKeep, rooms } from './rooms.js';
import * as superior from './super.js';

const src = (name) => new URL(`../src/${name}`, import.meta.url);
const HEADER = '/* Made by tools/draw-art.js. Do not edit. */\n\n';
const SHARED = 128;

const hex = (value) => `0x${value.toString(16).padStart(2, '0')}`;
const rows = (values, width = 16) => {
  const lines = [];
  for (let i = 0; i < values.length; i += width) lines.push(`    ${values.slice(i, i + width).join(', ')},\n`);
  return lines.join('');
};
let code = `${HEADER}#include "art.h"\n\n`;
let header = `${HEADER}#ifndef ART_H\n#define ART_H\n\n#include <stdint.h>\n\n`;
/** The parts of the cartridge that are switched in when they are needed: src/pictures.c and src/colours.c */
const far = { pictures: `${HEADER}#include "art.h"\n\n`, colours: `${HEADER}#include "art.h"\n\n` };
function table(name, size, values, comment, width, file, type = 'uint8_t') {
  if (comment) header += `/* ${comment} */\n`;
  header += `extern const ${type} ${name}${size};\n`;
  const nested = size.includes('][') && !String(values[0]).startsWith('{');
  const text = rows(values, width);
  const all = `const ${type} ${name}${size} = {\n${nested ? text.replace(/^( +)(.*),$/gm, '$1{$2},') : text}};\n\n`;
  if (file) far[file] += all;
  else code += all;
}
const inBraces = (bytes) => `{${bytes.map(hex).join(', ')}}`;

/** A set of tiles without doubles. */
class Tiles {
  constructor(first) {
    this.first = first;
    this.tiles = [];
    this.places = new Map();
  }
  /** Room for a tile that the game draws itself, or that has to be next to others. */
  add(bytes) {
    this.tiles.push(bytes);
    return this.first + this.tiles.length - 1;
  }
  find(bytes) {
    const key = bytes.join();
    if (!this.places.has(key)) this.places.set(key, this.add(bytes));
    return this.places.get(key);
  }
  /** All tiles of a picture, row by row. */
  map(canvas) {
    const map = [];
    for (let y = 0; y < canvas.height; y += 8)
      for (let x = 0; x < canvas.width; x += 8) map.push(this.find(canvas.tile(x, y)));
    return map;
  }
}

// --- The field: 4 x 5 dots for each of the original's characters, from 160 --------------------------------------------------------

const same = (picture) => picture;
function drawCells({ empty, apple, brick, snake }) {
  const cells = [];
  const cell = (character, picture) => {
    cells[(character - 160) / 2] = Array.from({ length: pictures.CELL_HEIGHT }, (_, y) => {
      let low = 0;
      let high = 0;
      for (let x = 0; x < pictures.CELL_WIDTH; x++) {
        low |= (picture.get(x, y) & 1) << (3 - x);
        high |= (picture.get(x, y) >> 1) << (3 - x);
      }
      return hex((low << 4) | high);
    });
  };
  cell(160, empty);
  cell(162, apple);
  pictures.bricks.forEach((picture, i) => cell(166 + 2 * i, brick(picture)));
  for (let i = 0; i < 4; i++) cell(188 + 2 * i, empty);
  pictures.tail.forEach((picture, i) => cell(196 + 2 * i, snake(picture)));
  pictures.body.forEach((picture, i) => cell(204 + 2 * i, snake(picture)));
  return Array.from(cells, (bytes) => `{${(bytes ?? Array(pictures.CELL_HEIGHT).fill('0x00')).join(', ')}}`);
}
const looks = [{ empty: pictures.empty, apple: pictures.apple, brick: same, snake: same }, colour.cells].map(drawCells);
header += `#define PICTURES ${looks[0].length}
/* There are two looks: the light one of the first Game Boy, and a dark one for consoles with colours. SIMPLE_LOOK is the
   dark one with fewer colours, for the Super Game Boy. */
enum { LIGHT_LOOK, DARK_LOOK, SIMPLE_LOOK, LOOKS };
`;
table(
  'cell_pictures',
  `[2][PICTURES][${pictures.CELL_HEIGHT}]`,
  looks.map((cells) => `{\n${rows(cells, 4)}}`),
  'The cells of the field, by the original character for them: (character - 160) / 2. Each row of 4 dots is a byte: the low bits, then the high bits',
  1,
);

// --- What the panel, the tower and the sprites share --------------------------------------------------------------------------

const shared = new Tiles(SHARED);
const first = {};
const own = (name, canvases) => {
  first[name] = SHARED + shared.tiles.length;
  canvases.forEach((canvas) => shared.add(canvas.tile()));
};
const NUMBERS = '0123456789+';
const WORDS = 'PAUSEGMOVRFTCD!';
const sprite = (picture, x = 0, y = 0) => new Canvas(8, 8, -1).draw(picture, x, y);
own(
  'HEAD',
  pictures.heads.map((picture) => sprite(picture)),
);
own(
  'DAZED',
  pictures.dazed.map((picture) => sprite(picture)),
);
own(
  'TONGUE',
  pictures.tongues.map((picture) => sprite(picture)),
);
own(
  'SPARK',
  pictures.sparks.map((picture) => sprite(picture)),
);
own('BODY', [sprite(pictures.straight)]);
own('ARROW', [pictures.withEdge(pictures.arrow)]);
own(
  'DIGIT',
  [...NUMBERS].map((letter) => pictures.withEdge(numbers[letter])),
);
own(
  'WORD',
  [...WORDS].map((letter) => pictures.withEdge(page[letter])),
);
own(
  'GLASS',
  Array.from({ length: 9 }, (_, level) => pictures.drawGlass(level)),
);
const keeps = [false, true].map((lit) => drawKeep(lit));
const keepTiles = (keep) => Array.from({ length: 16 }, (_, i) => keep.cut((i & 1) * 8, (i >> 1) * 8, 8, 8));
own('FLOORS', keepTiles(keeps[0]));
own(
  'COUNTER',
  [
    [false, false],
    [false, true],
    [true, false],
    [true, true],
  ].map(([full, right]) => pictures.drawCounter(full, right)),
);

const panel = shared.map(pictures.drawPanel());
const slab = shared.map(pictures.drawSlab());
const stored = shared.tiles.length;

// the same tiles in the dark look. Sprites have palettes of their own, so most of them can stay as they are
const darkTiles = [...shared.tiles];
const darken = (name, canvases) =>
  canvases.forEach((canvas, i) => (darkTiles[first[name] - SHARED + i] = canvas.tile()));
const darkenAll = (map, canvas, tiles = darkTiles) => {
  const known = new Map();
  map.forEach((tile, i) => {
    const columns = canvas.width / 8;
    const bytes = canvas.tile((i % columns) * 8, Math.floor(i / columns) * 8);
    if ((known.get(tile) ?? bytes).join() !== bytes.join())
      throw new Error(`tile ${tile} would have to be two different ones`);
    known.set(tile, bytes);
    tiles[tile - SHARED] = bytes;
  });
};
const darkKeeps = keeps.map(colour.drawKeep);
darken(
  'HEAD',
  colour.heads.map((picture) => sprite(picture)),
);
darken(
  'DAZED',
  colour.dazed.map((picture) => sprite(picture)),
);
darken(
  'GLASS',
  Array.from({ length: 9 }, (_, level) => colour.drawGlass(level)),
);
darken('FLOORS', keepTiles(darkKeeps[0]));
darken(
  'COUNTER',
  [
    [false, false],
    [false, true],
    [true, false],
    [true, true],
  ].map(([full, right]) => colour.drawCounter(full, right)),
);
darkenAll(panel, colour.drawPanel());
darkenAll(slab, colour.drawSlab());
const simpleTiles = [...darkTiles];
darkenAll(slab, colour.drawSimpleSlab(), simpleTiles);
[0, 1, 2, 3].forEach((i) => {
  const counter = colour.drawCounter(i > 1, i & 1);
  simpleTiles[first.COUNTER - SHARED + i] = colour.simpleCounter(counter).tile();
});
const LIVE = ['SCORE', 'BEST', 'MAZE', 'LIVES', 'STAGE'];
const live = SHARED + stored;
const total = stored + LIVE.length * 5;
if (total > 128) throw new Error(`${total} tiles, and there is only room for 128`);

header += `\n#define FIRST_SHARED ${SHARED}\n#define SHARED_TILES ${stored}\n`;
table(
  'shared_tiles',
  '[LOOKS][SHARED_TILES][16]',
  [shared.tiles, darkTiles, simpleTiles].map((tiles) => `{\n${rows(tiles.map(inBraces), 1)}}`),
  'In the part of the cartridge with the pictures',
  1,
  'pictures',
);
header += Object.entries(first)
  .map(([name, value]) => `#define TILE_${name} ${value}\n`)
  .join('');
header += `/* Five tiles for each row of the panel in which the game writes itself */\n${LIVE.map((name, i) => `#define LIVE_${name} ${live + i * 5}\n`).join('')}`;
header += `/* The letters of TILE_WORD */\n#define WORD_LETTERS "${WORDS}"\n`;
[1, 2, 4, 14, 16].forEach((row, i) => {
  for (let x = 0; x < 5; x++) panel[row * 5 + x] = live + i * 5 + x;
});
for (let i = 0; i < 16; i++) panel[(5 + (i >> 1)) * 5 + 1 + (i & 1)] = first.FLOORS + i;
table('panel_map', '[18][5]', panel, 'The panel', 5);
table(
  'castle_tiles',
  '[2][2][8 * 32]',
  [keeps, darkKeeps].map(
    (pair) =>
      `{\n${rows(
        pair.map((keep) => inBraces(keepTiles(keep).flatMap((tile) => tile.tile()))),
        1,
      )}}`,
  ),
  'The castle in the panel, dark and lit',
  1,
);
table('slab_map', '[3][15]', slab, 'The floor between two mazes', 15);

// --- Small letters, one bit for each dot ----------------------------------------------------------------------------------

const bits = (picture, height) =>
  Array.from({ length: height }, (_, y) => {
    let row = 0;
    for (let x = 0; x < 8; x++) row |= (picture.get(x, y) > 0) << (7 - x);
    return hex(row);
  });
table(
  'number_dots',
  '[11][7]',
  [...'0123456789x'].flatMap((letter) => bits(numbers[letter], 7)),
  'Numbers for the panel, and an x',
  7,
);
table(
  'small_dots',
  '[12][5]',
  [...'0123456789HI'].flatMap((letter) => bits(small[letter], 5)),
  'Smaller ones, and H and I',
  5,
);
table('chevron_dots', '[7]', bits(pictures.chevron, 7), '');

// --- The pages ----------------------------------------------------------------------------------------------------------------

const ALPHABET = Object.keys(page).sort().join('');
const FIRST_LETTER = ' '.charCodeAt(0);
const LAST_LETTER = Math.max(...[...ALPHABET].map((letter) => letter.charCodeAt(0)));
header += `\n#define LETTERS ${LAST_LETTER - FIRST_LETTER + 1}\n`;
table(
  'letter_dots',
  '[LETTERS][8]',
  Array.from(
    { length: LAST_LETTER - FIRST_LETTER + 1 },
    (_, i) => page[String.fromCharCode(FIRST_LETTER + i)] ?? new Canvas(8, 8),
  ).flatMap((picture) => bits(picture, 8)),
  'The letters from the space on, one bit for each dot',
  8,
);
const wall = pictures.drawPageTiles();
header += `#define PAGE_TILES ${wall.length}\n${Object.entries(pictures.PAGE_PARTS)
  .map(([name, i]) => `#define PAGE_${name} ${i}\n`)
  .join('')}`;
table(
  'page_tiles',
  '[PAGE_TILES][16]',
  wall.map((canvas) => `{${canvas.tile().map(hex).join(', ')}}`),
  '',
  1,
);

// --- The title ------------------------------------------------------------------------------------------------------------------

const source = readFileSync(src('mazes.c'), 'utf8').split('logo[LOGO_ROWS]')[1];
const logo = [...source.matchAll(/\{([\d, ]+)\}/g)].map((match) => match[1].split(',').map(Number));
const words = new Canvas(160, 144, -1);
const line = (row, text, shade) => write(words, page, text, (160 - text.length * 8) >> 1, row * 8, { step: 8, shade });
line(15, 'PUSH START', 0);
line(16, '@ 2026 CLAUDE', 1);
line(17, '& JONAS FOLLESOE', 1);
const canvas = pictures.drawTitle(logo).draw(words, 0, 0);
const title = new Tiles(0);
const titleMap = title.map(canvas);
// the row that blinks
const dark = title.find(new Canvas(8, 8, 3).tile());
header += `\n#define TITLE_TILES ${title.tiles.length}\n#define TITLE_DARK ${dark}\n`;
if (title.tiles.length > 256) throw new Error(`${title.tiles.length} tiles for the title`);
table('title_tiles', '[TITLE_TILES][16]', title.tiles.map(inBraces), 'Also there', 1, 'pictures');
table('title_map', '[18][20]', titleMap, '', 20, 'pictures');

// --- The rooms, in a part of the cartridge of their own. A bit for each dot: 1 is black, and 0 a shade lighter. Column by column ---

const ROOM = (bytes) => `{\n${rows(bytes.map(hex), 32)}}`;
header += `\n#define ROOMS ${rooms.length}\n/* 8 bytes are left over in each column, so that none of them crosses a page */\nextern const uint8_t rooms[ROOMS][15 * 128];\n`;
writeFileSync(
  src('rooms.c'),
  `${HEADER}#include "art.h"\n\nconst uint8_t rooms[ROOMS][15 * 128] = {\n${rooms
    .map((room) =>
      ROOM(
        Array.from({ length: 15 * 128 }, (_, i) => {
          let row = 0;
          for (let x = 0; x < 8; x++)
            row |= (i % 128 < 120 ? room.get(Math.floor(i / 128) * 8 + x, i % 128) & 1 : 0) << (7 - x);
          return row;
        }),
      ),
    )
    .join(',\n')}\n};\n`,
);

// --- What only the consoles with colours need, in a part of the cartridge of its own -----------------------------------------------------

const inWords = (palettes) => palettes.flat().map((one) => `0x${colour.word(one).toString(16).padStart(4, '0')}`);
header += `
/* All of these are in the part of the cartridge with the colours. */
#define PALETTES 8
/* Eight palettes for each room, and then for the other pictures */
enum { SCENE_PAGE = ROOMS, SCENE_TITLE, SCENE_ENDING, SCENES };
`;
table(
  'scene_colours',
  '[SCENES][PALETTES * 4]',
  colour.scenes.map((palettes) => `{${inWords(palettes).join(', ')}}`),
  '',
  1,
  'colours',
  'uint16_t',
);
header += `#define BLENDS ${colour.BLENDS}\n`;
table(
  'room_blends',
  '[ROOMS - 1][BLENDS][PALETTES * 4]',
  colour.blends.map(
    (steps) =>
      `{\n${rows(
        steps.map((palettes) => `{${inWords(palettes).join(', ')}}`),
        1,
      )}}`,
  ),
  'And what is between a room and the next one, on the way up',
  1,
  'colours',
  'uint16_t',
);
const spritePalettes = Object.entries(colour.SPRITE_PALETTES);
table(
  'sprite_colours',
  '[PALETTES * 4]',
  inWords(
    Array.from({ length: 8 }, (_, i) => [[0, 0, 0], ...(spritePalettes[i]?.[1] ?? [0, 0, 0].map(() => [0, 0, 0]))]),
  ),
  'And eight for the sprites, which are the same everywhere',
  4,
  'colours',
  'uint16_t',
);
// the other consoles have two sets of shades for the sprites, and one of them is for the heads
const isHead = (name) => name === 'HEAD' || name === 'CLIMBER';
header += spritePalettes.map(([name], i) => `#define OF_${name} ${i}${isHead(name) ? '' : ' | 0x10'}\n`).join('');
header = header.replace(/(#define OF_\w+) (\d \| 0x10)/g, '$1 ($2)');
table('apple_tile', '[16]', sprite(colour.apple).tile().map(hex), '');
table(
  'zone_maps',
  '[ROOMS][15][16]',
  colour.zoneMaps.map((map) => `{\n${rows(map).replace(/^( +)(.*),$/gm, '$1{$2},')}}`),
  'Which of its first three palettes a room has at each tile of the field',
  1,
  'colours',
);
table('panel_palettes', '[18][5]', colour.panelPalettes, '', 5, 'colours');

/** Tiles with a palette each. Some places may be taken already. */
class ColourTiles {
  constructor(taken = []) {
    this.tiles = taken;
    this.places = new Map();
    this.free = 0;
  }
  find(bytes) {
    const key = bytes.join();
    if (!this.places.has(key)) {
      while (this.tiles[this.free]) this.free++;
      if (this.free > 255) throw new Error('too many tiles');
      this.tiles[this.free] = bytes;
      this.places.set(key, this.free);
    }
    return this.places.get(key);
  }
  table(name) {
    const tiles = Array.from(this.tiles, (bytes) => inBraces(bytes ?? [0]));
    table(name, `[${tiles.length}][16]`, tiles, '', 1, 'colours');
  }
}
function colourMap(name, tiles, set) {
  const size = `[${tiles.length / 20}][20]`;
  const numbers = tiles.map(({ canvas }) => set.find(canvas.tile()));
  table(`${name}_map`, size, numbers, 'Which tile, and which palette', 20, 'colours');
  table(
    `${name}_palettes`,
    size,
    tiles.map(({ palette }) => palette),
    '',
    20,
    'colours',
  );
}
const nothing = new Canvas(8, 8).tile();
// what is beside the title has the same number in both looks
const colourTitle = new ColourTiles(Array.from({ length: dark + 1 }, (_, i) => (i === dark ? nothing : undefined)));
colourMap('colour_title', colour.paintTitle(logo, words), colourTitle);
colourTitle.table('colour_title_tiles');

// --- The ending, beside the notes. Here 0 is black and 3 is white, because sprites can be behind everything but 0 -------------------

const turnedOver = (canvas) => new Canvas(8, 8).fill(0, 0, 8, 8, (x, y) => 3 - canvas.get(x, y)).tile();
const TEXTS = {
  TITLE: 'CONGRATULATIONS',
  DONE_1: 'YOU HAVE CLIMBED',
  DONE_2: 'THE CASTLE',
  NEXT_1: 'NEW APPLES HAVE',
  NEXT_2: 'FALLEN AT THE GATE',
  PUSH: 'PUSH ',
  START: 'START',
  STAGE: 'STAGE',
};
// a letter's tile has the number of its character, and everything else goes between them
const letterTiles = new Map(
  [...new Set(`${Object.values(TEXTS).join('')}123456789`)].map((letter) => {
    const paper = new Canvas(8, 8, 3);
    write(paper, page, letter, 0, 0, { step: 8, shade: 0 });
    return [letter.charCodeAt(0), turnedOver(paper)];
  }),
);
const endingTiles = Array(256);
for (const [code, bytes] of letterTiles) endingTiles[code] = bytes;
let free = 0;
const place = (bytes) => {
  while (endingTiles[free]) free++;
  if (free > 255) throw new Error('too many tiles for the ending');
  endingTiles[free] = bytes;
  return free;
};
const quarters = (canvas) => [0, 1, 2, 3].map((i) => canvas.cut((i & 1) * 8, (i >> 1) * 8, 8, 8));
const endingSprites = {
  CLIMBER: ending.heads.flatMap(quarters),
  LICK: ending.tongues,
  BAT: ending.bats.flatMap((one) => [one.cut(0, 0, 8, 8), one.cut(8, 0, 8, 8)]),
};
const endingSpriteNumbers = [];
const endingFirst = Object.entries(endingSprites).map(([name, canvases]) => {
  const numbers = canvases.map((one) => place(one.tile()));
  endingSpriteNumbers.push(...numbers);
  return [name, numbers[0]];
});
const endingPlaces = new Map([[letterTiles.get(32).join(), 32]]);
const endingTile = (canvas, column, row) => {
  const bytes = turnedOver(canvas.cut(column * 8, row * 8, 8, 8));
  const key = bytes.join();
  if (!endingPlaces.has(key)) endingPlaces.set(key, place(bytes));
  return endingPlaces.get(key);
};
const endingMap = Array.from({ length: 32 * 20 }, (_, i) => endingTile(ending.bare, i % 20, Math.floor(i / 20)));
const climbSteps = ending.way.map(({ x, y, way, behind }) => [
  x,
  y,
  way | (behind ? 0x80 : 0),
  endingTile(ending.climbed, x, y),
]);
const used = endingTiles.filter(Boolean).length;

// and in colours, with the same letters and sprites
const spriteTiles = Object.values(endingSprites).flat();
const colourEnding = new ColourTiles(
  Array.from({ length: 256 }, (_, i) => letterTiles.get(i) ?? spriteTiles[endingSpriteNumbers.indexOf(i)]?.tile()),
);
colourMap('colour_ending', colour.paintEnding(false), colourEnding);
const colourWay = colour.paintEnding(true);
header += `#define CLIMB_STEPS ${climbSteps.length}\n`;
table(
  'colour_steps',
  '[CLIMB_STEPS][2]',
  ending.way.flatMap(({ x, y }) => {
    const { canvas, palette } = colourWay[y * 20 + x];
    return [colourEnding.find(canvas.tile()), palette];
  }),
  'For each step of the snake, instead of its tile: the tile and its palette',
  2,
  'colours',
);
colourEnding.table('colour_ending_tiles');
header += `#define ENDING_GOLD ${colour.GOLD_LETTERS}\n`;
header += `
/* In the part of the cartridge with the notes: the highest tower, a whole map high. Letters have the numbers of their
   characters. The other sprites are 2 x 2 tiles for the head on its way up, to the left, and with its eyes closed, a tongue
   for each way, and two pictures of a bat. */
${endingFirst.map(([name, value]) => `#define TILE_${name} ${value}\n`).join('')}extern const uint8_t ending_tiles[256][16];
extern const uint8_t ending_map[32][20];
/* The way of the snake: a cell, which way it leaves that, with BEHIND if that is behind the tower, and the tile for it */
#define BEHIND 0x80
typedef struct {
    uint8_t x, y, way, tile;
} Step;
extern const Step climb_steps[CLIMB_STEPS];
${Object.entries(TEXTS)
  .map(([name, text]) => `#define ENDING_${name} "${text}"\n`)
  .join('')}`;
writeFileSync(
  src('ending.c'),
  `${HEADER}#include "art.h"

const uint8_t ending_tiles[256][16] = {
${Array.from(endingTiles, (bytes) => `    {${bytes ? bytes.map(hex).join(', ') : '0'}},\n`).join('')}};

const uint8_t ending_map[32][20] = {
${Array.from({ length: 32 }, (_, y) => `    {${endingMap.slice(y * 20, y * 20 + 20).join(', ')}},\n`).join('')}};

const Step climb_steps[CLIMB_STEPS] = {
${rows(
  climbSteps.map((step) => `{${step.join(', ')}}`),
  8,
)}};
`,
);

// --- The Super Game Boy, in a part of the cartridge of its own. The layouts of the pages are for both ---------------------------------

const layouts = superior.makeLayouts(canvas, logo, words);
const border = superior.borderTiles();
far.super = `${HEADER}#include "art.h"\n\n`;
header += `
/* For the Super Game Boy: four palettes for each scene, and layouts with one of them for each tile of the screen. Four tiles
   are a byte. Those of the pages are for the Game Boy Color as well. */
enum { LAYOUT_PAGES = ROOMS, ${colour.pages.names.map((name, i) => `PAGE_${name}${i ? '' : ' = ROOMS'}`).join(', ')}, LAYOUT_TITLE, LAYOUT_ENDING, LAYOUT_CLIMB = LAYOUT_ENDING + ${superior.CLIMB_LAYOUTS}, LAYOUTS };
`;
table(
  'super_colours',
  '[SCENES][4 * 4]',
  superior.palettes.map((four) => `{${inWords(four).join(', ')}}`),
  '',
  1,
  'super',
  'uint16_t',
);
table(
  'layouts',
  '[LAYOUTS][90]',
  layouts.map((one) => inBraces(superior.pack(one))),
  '',
  1,
  'super',
);
header += `#define BORDER_TILES ${border.tiles.length}\n`;
table('border_tiles', '[BORDER_TILES][32]', border.tiles.map(inBraces), 'The picture around the screen', 1, 'super');
const inHex = (value) => `0x${value.toString(16).padStart(4, '0')}`;
table('border_map', '[28 * 32]', border.map.map(inHex), '', 16, 'super', 'uint16_t');
table('border_colours', '[16]', inWords([superior.borderColours]), '', 16, 'super', 'uint16_t');

header += '\n#endif\n';
writeFileSync(src('art.c'), code);
writeFileSync(src('pictures.c'), far.pictures);
writeFileSync(src('colours.c'), far.colours);
writeFileSync(src('super.c'), far.super);
writeFileSync(src('art.h'), header);
console.log(
  `${total} of 128 shared tiles, ${title.tiles.length} of 256 for the title, ${used} for the ending, ${border.tiles.length} for the border`,
);
