// The arrangement for the Game Boy's four voices: who plays the notes in ../../megadrive/tools/score.js, with which drums and
// how fast. Makes src/tune.c, src/notes.c and src/tune.h.

import { writeFileSync } from 'node:fs';
import { follow, read, REST, SECTIONS } from '../../megadrive/tools/score.js';

const LOWEST = 24; // C2 is the lowest note the two square voices can play

/**
 * The bass, one character for each sixteenth: 1 is the root, 5 the fifth above it, . holds the note, - is a rest,
 * and c creeps to the root of the next bar by a semitone. If the score has notes for the bass, those are played instead.
 */
const BASSES = {
  prowl: '1..-1.1.1..-5.c.',
  march: '1.-.5.-.1.-.5.-.',
  halves: '1......-1......-',
};
const BASS_CODE = { '.': 0, '-': 1, 1: 2, 5: 3, c: 4 };

/** One character for each sixteenth: Kick, Snare, hat and open hat. */
const DRUMS = {
  none: '................',
  tick: 'h...h...h...h.h.',
  a: 'K.h.S.h.h.K.S.h.',
  b: 'K.h.S.hhh.K.S.ho',
  c: 'K...h...S...h...',
  d: 'K...h...h...h...',
  fill: 'K.h.S.h.K.SSSSSS',
  walk: 'K.......K.......',
  push: 'K.h.h.K.S.h.h.K.',
  roll: 'SSSSSSSSSSSSSSSS',
  once: 'K...............',
};
const DRUM_CODE = { '.': 0, h: 1, o: 2, K: 3, S: 4 };

/**
 * How each section is played. The first square voice has the second one of the score if there is `second`, and says how loud
 * it is. Otherwise it breaks the chords, unless it is to be silent. `three` finds the three voices of a fugue for four.
 */
const ARRANGEMENT = {
  slither: { bass: 'prowl', drums: 'push push push push push push push a' },
  wheel: { bass: 'prowl', drums: 'push push push push push push push fill', second: 6 },
  stairs: { drums: 'c c c c c c c push' },
  coil: { bass: 'prowl', drums: 'a a a a a b a fill', second: 6 },
  creep: { bass: 'march', drums: 'none none none none tick tick tick tick', silent: true },
  higher: { bass: 'march', drums: 'c c c c c c c a', silent: true },
  wild: { bass: 'march', drums: 'a a a a a b a fill', second: 6 },
  // Every time the subject comes back there is more behind it
  subject: { drums: 'none none none none none tick tick tick tick tick tick', second: 8 },
  pursuit: { drums: 'd d d d d c c c c c', three: true, second: 8 },
  descent: { drums: 'tick tick tick tick c c c c c c a', three: true, second: 8 },
  daylight: { drums: 'c c c c c c c c a b a b c', three: true, second: 8 },
  shadows: { drums: 'c c c c c c c c a', three: true, second: 8 },
  return: { drums: 'tick tick tick tick c c c c a b a b a once', three: true, second: 8 },
  toccata: { second: 8 },
  troubadour: { second: 5 },
  farther: { second: 5 },
  memory: { second: 5 },
  gate: { bass: 'halves', drums: `${'once '.repeat(8)}${'walk '.repeat(12)}roll`, second: 7 },
  funeral: { bass: 'halves', drums: 'walk walk walk walk', second: 5 },
};

/**
 * Beats per minute, and the key as semitones above A minor. A number after a section is its own speed.
 * Songs for the game have no key of their own: each part of the castle has one.
 */
const SONGS = {
  TITLE: { bpm: 99, key: 5, order: 'toccata:170 troubadour farther memory', again: 1 },
  A: { bpm: 120, order: 'slither wheel slither stairs wheel coil' },
  B: { bpm: 112, order: 'creep higher wild higher wild' },
  C: { bpm: 104, order: 'subject pursuit descent daylight shadows return' },
  OVER: { bpm: 99, key: 0, order: 'funeral:72 troubadour farther memory', again: 1 },
  BEST: { bpm: 132, key: 3, order: 'gate' },
};

// --- C -----------------------------------------------------------------------------------------------------------------------

const ROUND = 18.5; // microseconds, the clock of the game
const HEADER = '/* Made by tools/compose.js. Do not edit. */\n\n';
const list = (values) => {
  const lines = [];
  for (let i = 0; i < values.length; i += 24) lines.push(`    ${values.slice(i, i + 24).join(', ')},\n`);
  return lines.join('');
};
const table = (name, values) => `static const uint8_t ${name}[] = {\n${list(values)}};\n`;
const index = (list, name, where) => {
  const i = Object.keys(list).indexOf(name);
  if (i < 0) throw new Error(`${where}: there is no ${name}`);
  return i;
};
const words = (text) => text.trim().split(/\s+/);

/** The bass has the lowest voice, and the first square voice that one of the others which has more to say. */
function threeOf({ bars, meter, second, third, bass }) {
  const low = follow({ bars, meter }, [bass, third], ([a, b]) => (a >= 0 ? 0 : b >= 0 ? 1 : -1));
  const inner = follow({ bars, meter }, [second, third, bass], ([a, b, below]) => {
    const free = below >= 0 ? b : -1; // or it is the lowest one
    return a < 0 && free < 0 ? -1 : free > a ? 1 : 0;
  });
  return { bass: low, second: inner };
}

const KINDS = { '': 0, m: 16, o: 64, '-': 32 };
let code = `${HEADER}#include "tune.h"\n\n`;
let notes = `${HEADER}/* These are in a part of the cartridge of their own. notes_at() gets them from there. */\n#include "tune.h"\n\n`;
let declared = '';
const store = (name, values) => {
  if (values.some((value) => value > 255)) throw new Error(`${name}: a note is too long`);
  notes += table(name, values).replace('static ', '');
  declared += `extern const uint8_t ${name}[];\n`;
  return name;
};
const names = Object.keys(ARRANGEMENT);
const sections = names.map((name) => {
  const { bass: style, drums = '', second: loud = 0, silent, three } = ARRANGEMENT[name];
  const section = read(name, SECTIONS[name]);
  const { chords, bars, meter, melody } = section;
  const { bass, second } = three
    ? threeOf(section)
    : { ...section, bass: section.bass ?? (style ? undefined : [[REST, bars * meter]]) };
  const beats = drums ? words(drums) : Array(bars).fill('none');
  if (beats.length !== bars) throw new Error(`${name}: drums for ${beats.length} bars instead of ${bars}`);
  const each = chords.flatMap((halves, i) => [
    ...halves.map(({ root, kind }) => root + (silent ? 32 : KINDS[kind])),
    (style ? index(BASSES, style, name) * 16 : 0) + index(DRUMS, beats[i], name),
  ]);
  const pointers = [
    store(`${name}_melody`, melody.flat()),
    loud ? store(`${name}_second`, second.flat()) : 0,
    bass ? store(`${name}_bass`, bass.flat()) : 0,
    store(`${name}_bars`, each),
  ];
  notes += '\n';
  return `    {${pointers.join(', ')}, ${bars}, ${meter}, ${loud}},\n`;
});
code += `${declared}\n`;
const patterns = (list, codes) =>
  Object.values(list)
    .map((text) => {
      if (text.length !== 16) throw new Error(`${text}: ${text.length} sixteenths`);
      return `    {${[...text].map((hit) => codes[hit]).join(', ')}},\n`;
    })
    .join('');
code += `const uint8_t basses[][16] = {\n${patterns(BASSES, BASS_CODE)}};\n\n`;
code += `const uint8_t drums[][16] = {\n${patterns(DRUMS, DRUM_CODE)}};\n\n`;
code += `const Section sections[] = {\n${sections.join('')}};\n\n`;
const songs = Object.entries(SONGS).map(([name, { bpm, order, key = 0, again = 0 }]) => {
  const places = words(order).map((place) => {
    const [section, own = bpm] = place.split(':');
    return `{${index(ARRANGEMENT, section, name)}, ${Math.round(60e6 / own / 4 / ROUND)}}`;
  });
  return `    [SONG_${name}] = {${places.length}, ${again}, ${key}, {${places.join(', ')}}},\n`;
});
code += `const Tune tunes[SONGS] = {\n${songs.join('')}};\n\n`;
const pitches = Array.from({ length: 84 }, (_, i) => Math.round(2048 - 131072 / (440 * 2 ** ((LOWEST + i - 57) / 12))));
code += `/* What the voices need for each note from C2. The voice for the bass sounds an octave lower. */\nconst uint16_t pitches[${pitches.length}] = {\n${list(pitches)}};\n`;

const header = `${HEADER}#ifndef TUNE_H
#define TUNE_H

#include <stdint.h>

/* The voices are pairs: a note and how many sixteenths it lasts. A note counts semitones, 0 is a rest. */
typedef struct {
    const uint8_t *melody;
    const uint8_t *second; /* 0: chords instead */
    const uint8_t *bass;   /* 0: one of the basses below */
    const uint8_t *bars;   /* three bytes for each: the chord, the one from its middle on, and 16 times the bass and the drums */
    uint8_t count;
    uint8_t meter; /* sixteenths in a bar: 16 or 12 */
    uint8_t loud;  /* the second voice */
} Section;
#define CHORD_ROOT 15
#define CHORD_MINOR 16
#define CHORD_SILENT 32
#define CHORD_DIMINISHED 64
extern const Section sections[];

/* The notes are in another part of the cartridge. This gets two bytes from there. */
uint16_t notes_at(const uint8_t *at);

enum { BASS_HOLD, BASS_REST, BASS_ROOT, BASS_FIFTH, BASS_CREEP };
extern const uint8_t basses[][16];
enum { DRUM_NONE, DRUM_HAT, DRUM_OPEN_HAT, DRUM_KICK, DRUM_SNARE };
extern const uint8_t drums[][16];

typedef enum { SONG_NONE, ${Object.keys(SONGS)
  .map((name) => `SONG_${name}`)
  .join(', ')}, SONGS } Song;
typedef struct {
    uint8_t length, again; /* sections, and where it goes on after the last one */
    uint8_t key;           /* semitones above A minor. The songs for the game take that of the part of the castle instead */
    struct {
        uint8_t section;
        uint16_t sixteenth; /* in rounds of 18.5 microseconds */
    } order[6];
} Tune;
extern const Tune tunes[SONGS];

#define LOWEST_NOTE ${LOWEST}
#define PITCHES ${pitches.length}
extern const uint16_t pitches[PITCHES];

#endif
`;
writeFileSync(new URL('../src/tune.c', import.meta.url), code);
writeFileSync(new URL('../src/notes.c', import.meta.url), notes);
writeFileSync(new URL('../src/tune.h', import.meta.url), header);
