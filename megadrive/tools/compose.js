// The arrangement for the Mega Drive: who plays the notes in score.js, with which drums and how fast.
// Makes src/tune.c and src/tune.h.

import { writeFileSync } from 'node:fs';
import { follow, noteOf, read, REST, SECTIONS } from './score.js';

/** How the bass follows the chords, if the score has nothing for it. */
const LOWEST = noteOf('E2');
const BASSES = {
  // it prowls, and creeps up to the next chord by a semitone
  prowl: (note, next) => [
    [note, 3],
    [REST, 1],
    [note, 2],
    [note, 2],
    [note, 3],
    [REST, 1],
    [note + 7, 2],
    [next === note ? note + 7 : next > note ? next - 1 : next + 1, 2],
  ],
  march: (note) =>
    [0, 7, 0, 7].flatMap((up) => [
      [note + up, 2],
      [REST, 2],
    ]),
  halves: (note, next, second) => [
    [note, 7],
    [REST, 1],
    [second, 7],
    [REST, 1],
  ],
};
function bassOf(chords, style) {
  const low = ({ root }) => LOWEST + ((root - (LOWEST % 12) + 12) % 12);
  return chords.flatMap(([first, second], i) =>
    BASSES[style](low(first), low(chords[(i + 1) % chords.length][0]), low(second)),
  );
}

/** One character for each sixteenth: Kick, Snare, hat and open hat. A capital has a hat with it. */
const DRUMS = {
  '-': '................',
  t: 'h...h...h...h.h.', // ticking
  a: 'K.h.S.h.h.K.S.h.',
  b: 'K.h.S.hkh.K.S.ho',
  c: 'K...h...S...h...',
  d: 'K...h...h...h...',
  f: 'K.h.S.h.K.sssSss', // a fill
  m: 'K...h...K...h...', // marching
  q: 'K.h.h.k.S.h.h.k.', // half as fast as a, but it pushes
  p: 'k.......k.......', // in procession
  x: 'ssssS...K...S...', // the strokes at the end
  r: 'ssssssssssssssss', // a roll
  e: 'S.......K.......',
  o: 'k...............',
  6: '............', // nothing, in six eighths
};
const HIT = { '.': 0, k: 1, s: 2, h: 4, o: 8, K: 5, S: 6 };
const drumsOf = (text) => [...text].flatMap((bar) => [...DRUMS[bar]].map((hit) => HIT[hit]));

/** Who plays a section, with what bass and which drums: a letter for each bar. */
const ARRANGEMENT = {
  slither: { bass: 'prowl', drums: 'qqqqqqqa' },
  wheel: { bass: 'prowl', drums: 'qqqqqqqf' },
  stairs: { drums: 'cccccccq' },
  coil: { bass: 'prowl', drums: 'aaaaabaf' },
  creep: { players: 'CREEPING', bass: 'march', drums: '----tttt', struck: true },
  higher: { players: 'CLIMBING', bass: 'march', drums: 'mmmmmmma', struck: true },
  wild: { players: 'WILD', bass: 'march', drums: 'aaaaabaf', struck: true },
  strokes: { players: 'WILD', drums: 'xxre', struck: true },
  // Every time the subject comes back there is more behind it
  subject: { players: 'EQUALS', drums: '-----tttttt' },
  pursuit: { players: 'EQUALS', drums: 'dddddccccc' },
  descent: { players: 'EQUALS', drums: 'ttttcccccca' },
  daylight: { players: 'EQUALS', drums: 'ccccccccababc' },
  shadows: { players: 'EQUALS', drums: 'cccccccca' },
  return: { players: 'EQUALS', drums: 'ttttccccababao' },
  toccata: { players: 'ORGANIST', drums: '--------' },
  troubadour: { players: 'TROUBADOUR', drums: '66666666666' },
  farther: { players: 'TROUBADOUR', drums: '66666666666' },
  memory: { players: 'TROUBADOUR', drums: '666666666' },
  gate: { players: 'PROCESSION', bass: 'halves', drums: 'ooooooooppppppppppppr' },
  funeral: { players: 'MOURNERS', bass: 'halves', drums: 'pppp' },
};

/**
 * Beats per minute, and the key as semitones above A minor. A number after a section is its own speed.
 * Songs for the game have no key of their own: each part of the castle has one.
 */
const SONGS = {
  TITLE: { bpm: 99, key: 5, order: 'toccata:170 troubadour farther memory', again: 1 },
  SLITHER: { bpm: 120, order: 'slither wheel slither stairs wheel coil' },
  KING: { bpm: 108, order: 'creep:108 higher:114 wild:122 higher:130 wild:142 strokes:150' },
  FUGUE: { bpm: 104, order: 'subject pursuit descent daylight shadows return' },
  OVER: { bpm: 99, key: 0, order: 'funeral:72 troubadour farther memory', again: 1 },
  BEST: { bpm: 132, key: 3, order: 'gate' },
};

// --- C -----------------------------------------------------------------------------------------------------------------------

const HEADER = '/* Made by tools/compose.js. Do not edit. */\n\n';
const names = Object.keys(ARRANGEMENT);
const list = (values) => {
  const lines = [];
  for (let i = 0; i < values.length; i += 24) lines.push(`    ${values.slice(i, i + 24).join(', ')},\n`);
  if (values.some((value) => value > 255)) throw new Error('a note is too long');
  return lines.join('');
};
const table = (name, values) => `static const uint8_t ${name}[] = {\n${list(values)}};\n`;

let code = `${HEADER}#include "tune.h"\n\n`;
const KINDS = { '': 0, m: 16, o: 64, '-': 128 };
const sections = names.map((name) => {
  const { chords, bars, meter, melody, second, third, bass } = read(name, SECTIONS[name]);
  const { drums, bass: style, players = 'OF_THE_ZONE', struck } = ARRANGEMENT[name];
  if (drums.length !== bars) throw new Error(`${name}: drums for ${drums.length} bars instead of ${bars}`);
  // The deepest voice belongs to the bass guitar. While that one rests in a piece for four, the third voice goes there.
  const deep = (choose) => follow({ bars, meter }, [bass, third], ([a, b]) => choose(a >= 0, b >= 0));
  const low = third
    ? deep((a, b) => (a ? 0 : b ? 1 : -1))
    : (bass ?? (style ? bassOf(chords, style) : [[REST, bars * meter]]));
  const inner = third && deep((a, b) => (a && b ? 1 : -1));
  const voices = { melody, second, third: inner, bass: low };
  for (const [voice, notes] of Object.entries(voices)) if (notes) code += table(`${name}_${voice}`, notes.flat());
  code += table(
    `${name}_chords`,
    chords.flat().map(({ root, kind }) => root + KINDS[kind] + (struck ? 32 : 0)),
  );
  code += table(`${name}_drums`, drumsOf(drums)) + '\n';
  const pointers = Object.entries(voices).map(([voice, notes]) => (notes ? `${name}_${voice}` : '0'));
  return `    {${pointers.join(', ')}, ${name}_chords, ${name}_drums, ${bars}, ${meter}, ${players}},\n`;
});
code += `const Section sections[] = {\n${sections.join('')}};\n\n`;
const songs = Object.entries(SONGS).map(([name, { bpm, order, key = 0, again = 0 }]) => {
  const places = order.split(' ').map((place) => {
    const [section, own = bpm] = place.split(':');
    if (!names.includes(section)) throw new Error(`${name}: no section ${section}`);
    return `{${names.indexOf(section)}, ${Math.round(60e6 / own / 4)}}`;
  });
  return `    [SONG_${name}] = {${places.length}, ${again}, ${key}, {${places.join(', ')}}},\n`;
});
code += `const Tune tunes[SONGS] = {\n${songs.join('')}};\n`;

const header = `${HEADER}#ifndef TUNE_H
#define TUNE_H

#include <stdint.h>

/* The voices are pairs: a note and how many sixteenths it lasts. A note counts semitones, 0 is a rest. */
typedef struct {
    const uint8_t *melody;
    const uint8_t *second; /* 0: the melody again, as an echo */
    const uint8_t *third;  /* 0: the chords, broken */
    const uint8_t *bass;
    const uint8_t *chords; /* one for each half of a bar: its root, and these */
    const uint8_t *drums;  /* for each sixteenth */
    uint8_t bars;
    uint8_t meter;   /* sixteenths in a bar: 16 or 12 */
    uint8_t players; /* who plays it */
} Section;
#define CHORD_ROOT 15
#define CHORD_MINOR 16
#define CHORD_STRUCK 32
#define CHORD_DIMINISHED 64
#define CHORD_NONE 128
enum { OF_THE_ZONE, EQUALS, CREEPING, CLIMBING, WILD, ORGANIST, TROUBADOUR, PROCESSION, MOURNERS };
enum { KICK = 1, SNARE = 2, HAT = 4, OPEN_HAT = 8 };
extern const Section sections[];

typedef enum { SONG_NONE, ${Object.keys(SONGS)
  .map((name) => `SONG_${name}`)
  .join(', ')}, SONGS } Song;
typedef struct {
    uint8_t length, again; /* sections, and where it goes on after the last one */
    uint8_t key;           /* semitones above A minor. The songs for the game take that of the zone instead */
    struct {
        uint8_t section;
        uint32_t sixteenth; /* in microseconds */
    } order[6];
} Tune;
extern const Tune tunes[SONGS];

#endif
`;
writeFileSync(new URL('../src/tune.c', import.meta.url), code);
writeFileSync(new URL('../src/tune.h', import.meta.url), header);
