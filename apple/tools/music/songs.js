/**
 * The music of Snake Summit: ten worlds, and in each of them an old piece, played by a game console that has learned to dance. The
 * players are in studio.js.
 *
 * The tunes are much older than any copyright. What is written here are their notes only, and everything around them, the chords, the
 * rhythms and the rest of the band, belongs to this game.
 */

import { read, SECTIONS } from '../../../megadrive/tools/score.js';
import * as play from './studio.js';

const { Dice, Mix, RATE } = play;

// --- Notes ---------------------------------------------------------------------------------------------------------------------

const NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
const noteOf = (name) => {
  const [, letter, octave] = /^([A-G]#?)(\d)$/.exec(name) ?? [];
  if (!letter) throw new Error(`not a note: ${name}`);
  return Number(octave) * 12 + NAMES.indexOf(letter);
};

/** "B5:3 G#5:3 r:2 | ..." with 16 steps in each bar, as [{ note, step, length }] */
function tune(text) {
  const notes = [];
  text.trim().split('|').forEach((bar, i) => {
    let step = 0;
    for (const word of bar.trim().split(/\s+/)) {
      const [name, length] = word.split(':');
      if (name !== 'r') notes.push({ note: noteOf(name), step: i * 16 + step, length: Number(length) });
      step += Number(length);
    }
    if (step !== 16) throw new Error(`bar ${i + 1} has ${step} steps: ${bar}`);
  });
  return notes;
}
const upBy = (notes, steps) => notes.map((one) => ({ ...one, note: one.note + steps }));
/** Only what begins in these bars, from the first one on */
const barsOf = (notes, from, until) => notes.filter(({ step }) => step >= from * 16 && step < until * 16).map((one) => ({ ...one, step: one.step - from * 16 }));

const KINDS = { '': [0, 4, 7], m: [0, 3, 7], dim: [0, 3, 6], 7: [0, 4, 7, 10], m7: [0, 3, 7, 10], maj7: [0, 4, 7, 11], add9: [0, 4, 7, 14], maj9: [0, 4, 7, 11, 14], m9: [0, 3, 7, 10, 14], sus: [0, 5, 7], 6: [0, 4, 7, 9] };
/** "Eadd9 Amaj9 G#m7,A" is a chord for each bar, or two with a comma: [{ root, steps, step, length }] */
function chordsOf(text) {
  return text.trim().split(/\s+/).flatMap((bar, i) => {
    const row = bar.split(',');
    return row.map((name, n) => {
      const [, letter, kind] = /^([A-G]#?)(.*)$/.exec(name);
      if (!KINDS[kind]) throw new Error(`not a chord: ${name}`);
      return { root: NAMES.indexOf(letter), steps: KINDS[kind], step: i * 16 + (n * 16) / row.length, length: 16 / row.length };
    });
  });
}
/** The chords from this bar on */
const later = (chords, bar) => chords.filter(({ step }) => step >= bar * 16).map((chord) => ({ ...chord, step: chord.step - bar * 16 }));
const above = (tone, lowest) => lowest + ((((tone - lowest) % 12) + 12) % 12);
/** The notes of a chord, close together, from `lowest` on */
const close = ({ root, steps }, lowest) => [...new Set(steps.map((step) => above(root + step, lowest)))].sort((a, b) => a - b);

// --- A song --------------------------------------------------------------------------------------------------------------------

const ROOMS = { hall: { seconds: 1.4, dark: 8000, before: 0.015 }, room: { seconds: 0.4, dark: 8000, before: 0.004, size: 0.5 } };
/** The drums that everything else makes way for */
const KICKS = ['chipkick', 'punch'];

class Song {
  /** `tempo` is [[how many bars, beats in a minute], ...]. */
  constructor({ tempo, rooms = ROOMS, echo = 3, seed = 1 }) {
    this.starts = [];
    let at = 0;
    for (const [bars, bpm] of tempo) {
      const step = 60 / bpm / 4;
      for (let i = 0; i < bars * 16; i++) this.starts.push(at + step * i);
      at += bars * 16 * step;
    }
    this.seconds = at;
    this.starts.push(at);
    this.last = this.starts.at(-1) - this.starts.at(-2);
    this.mix = new Mix(at, { ...rooms, echo: { seconds: echo * (this.starts[1] - this.starts[0]), again: 0.4, dark: 3800 } });
    this.dice = new Dice(seed + 77);
    this.kicks = [];
    this.tracks = {};
    this.count = seed * 100;
  }

  time(step) {
    const whole = Math.floor(step);
    const start = (n) => this.starts[Math.min(n, this.starts.length - 1)] + Math.max(0, n - this.starts.length + 1) * this.last;
    const long = start(whole + 1) - start(whole);
    return start(whole) + (step - whole) * long;
  }

  track(name) {
    return (this.tracks[name] ??= this.mix.track(++this.count));
  }

  /** Has a player play these notes from a bar on. `loose` is how many seconds a hand is early or late, `hold` how much of a note sounds. */
  line(name, player, notes, { bar = 0, up = 0, loud = 1, loose = 0.004, hold = 0.92, ...how } = {}) {
    for (const { note, step, length, loud: own = 1 } of notes) {
      const at = this.time(bar * 16 + step);
      const until = this.time(bar * 16 + step + length);
      const accent = step % 16 === 0 ? 1 : step % 4 === 0 ? 0.94 : step % 2 === 0 ? 0.86 : 0.8;
      player(this.track(name), {
        note: note + up, at: Math.max(0, at + this.dice.both() * loose), length: (until - at) * hold, loud: loud * own * accent * (0.94 + 0.12 * this.dice.next()),
        ...how,
      });
    }
  }

  /**
   * Drums as rows of sixteenths that come again and again: X is a loud hit, x one, o a soft one. `bars` is from where to where.
   * A row that begins with - leaves out its last bar for a fill.
   */
  drums(name, rows, [from, until], { loud = 1, pan = 0, loose = 0.002, grow } = {}) {
    for (const [what, row] of Object.entries(rows)) {
      const steps = row.replaceAll(' ', '');
      const total = (until - from) * 16;
      for (let i = 0; i < total; i++) {
        const strength = { X: 1, x: 0.7, o: 0.36 }[steps[i % steps.length]];
        if (!strength) continue;
        const at = this.time(from * 16 + i) + (KICKS.includes(what) || what === 'taiko' ? 0 : this.dice.both() * loose);
        const more = grow ? grow[0] + ((grow[1] - grow[0]) * i) / total : 1;
        play.drum(this.track(name), what, Math.max(0, at), strength * loud * more * (0.93 + 0.14 * this.dice.next()), pan);
        if (KICKS.includes(what)) this.kicks.push(at);
      }
    }
  }

  /** Calls `each` for every chord between two bars, from the first chord on. */
  chords(chords, [from, until], each) {
    const long = Math.max(...chords.map(({ step, length }) => step + length));
    for (let start = from * 16; start < until * 16; start += long) {
      for (const chord of chords) {
        const step = start + chord.step;
        if (step < until * 16) each(chord, step, Math.min(chord.length, until * 16 - step));
      }
    }
  }

  /** A row of [step, which note of the chord, how long, how loud] in every bar */
  figure(name, player, chords, bars, row, { lowest, loud = 1, loose = 0.004, ...how }) {
    this.chords(chords, bars, (chord, step, length) => {
      const notes = close(chord, lowest);
      const inBar = step % 16;
      for (const [at, which, long, own = 1] of row) {
        if (at < inBar || at >= inBar + length) continue;
        const note = notes[((which % notes.length) + notes.length) % notes.length] + 12 * Math.floor(which / notes.length);
        const start = this.time(step - inBar + at);
        player(this.track(name), { note, at: Math.max(0, start + this.dice.both() * loose), length: this.time(step - inBar + at + long) - start, loud: loud * own * (0.92 + 0.16 * this.dice.next()), ...how });
      }
    });
  }

  /** The bass plays the root of each chord at these steps of a bar: [step, how long, how many semitones above it] */
  bass(name, chords, bars, row, { lowest = 28, loud = 1, player = play.fat, ...how } = {}) {
    this.chords(chords, bars, (chord, step, length) => {
      const inBar = step % 16;
      for (const [at, long, up = 0, own = 1] of row) {
        if (at < inBar || at >= inBar + length) continue;
        const start = this.time(step - inBar + at);
        player(this.track(name), { note: above(chord.root, lowest) + up, at: start, length: this.time(step - inBar + at + long) - start - 0.012, loud: loud * own, ...how });
      }
    });
  }

  /** `levels` are { name: { db, pump, hall, room, echo } } */
  finish(levels, { db = -17 } = {}) {
    for (const [name, { pump, thin, ...how }] of Object.entries(levels)) {
      const track = this.tracks[name];
      if (!track) throw new Error(`nobody plays ${name}`);
      if (thin) play.cut(track, { below: thin });
      if (pump) play.pump(track, this.kicks, { depth: pump });
      this.mix.add(track, how);
    }
    for (const name of Object.keys(this.tracks)) if (!levels[name]) throw new Error(`nobody mixes ${name}`);
    return this.mix.finish({ db });
  }
}

// --- The band --------------------------------------------------------------------------------------------------------------------

/** How loud everybody is, unless a song says otherwise */
const LEVELS = {
  lead: { db: -20, echo: 0.22, hall: 0.14 }, second: { db: -25, echo: 0.3, hall: 0.18 }, extra: { db: -25, echo: 0.3, hall: 0.35 }, arps: { db: -28.5, pump: 0.45, echo: 0.2, hall: 0.2 },
  bass: { db: -17, pump: 0.42 }, under: { db: -28.5, pump: 0.85 }, pad: { db: -29.5, pump: 0.65, hall: 0.3, thin: 200 },
  kick: { db: -17 }, snare: { db: -25, room: 0.25 }, hat: { db: -34 }, hands: { db: -27, room: 0.3 }, sticks: { db: -33, room: 0.3, hall: 0.2 }, fall: { db: -27, hall: 0.2 }, wind: { db: -34, hall: 0.3 },
};
const levels = (song, own = {}) => Object.fromEntries(Object.keys(song.tracks).map((name) => [name, { ...LEVELS[name], ...own[name] }]));

/** The tune, on square waves: `width` is the colour of the tone, from thin (0.125) to hollow (0.5). */
const lead = (song, notes, bar, how = {}) => song.line('lead', play.chip, notes, { bar, width: 0.25, fade: 0.4, loose: 0, ...how });
const second = (song, notes, bar, how = {}) => song.line('second', play.chip, notes, { bar, width: 0.5, fade: 0.25, loose: 0, loud: 0.8, ...how });
const SINGING = { fade: 0.5, tremble: 1 };

/** A chord as a console plays it: one voice that runs through its notes so fast that they become one */
function arpeggios(song, chords, bars, row, { lowest = 64, loud = 1, width = 0.25, length = 1.7, fade = 0.12 } = {}) {
  song.chords(chords, bars, (chord, step, long) => {
    const [a, b, c] = close(chord, lowest);
    for (const at of row) {
      const inside = at - (step % 16);
      if (inside < 0 || inside >= long) continue;
      const start = song.time(step + inside);
      play.chip(song.track('arps'), { note: a, arp: [0, b - a, c - a, 12], at: start, length: song.time(step + inside + length) - start, loud, width, fade, pan: at % 4 === 2 ? 0.4 : -0.4 });
    }
  });
}
const wash = (song, chords, bars, open, { lowest = 52, loud = 1 } = {}) =>
  song.chords(chords, bars, (chord, step, length) => play.pad(song.track('pad'), { notes: close(chord, lowest), at: song.time(step), length: song.time(step + length) - song.time(step), open, loud, attack: 0.05, release: 0.15 }));

/** The same for several parts of a song, each of which begins with the first chord */
const each = (parts, does) => parts.forEach(([from, until]) => does([from, until]));

const EIGHTHS = [0, 2, 4, 6, 8, 10, 12, 14];
const OFF = [2, 6, 10, 14];
/** What the bass does in a bar: [step, how long, how far above the root, how loud] */
const BASS = {
  octaves: EIGHTHS.map((step, i) => [step, 1.6, i % 2 ? 12 : 0]),
  // three and three and two, as on the islands
  sway: [[0, 2.6], [3, 2.6], [6, 1.7, 12, 0.85], [8, 2.6], [11, 2.6], [14, 1.7, 12, 0.85]],
  gallop: [[0, 1.6], [2, 0.9], [3, 0.9], [4, 1.6], [6, 0.9, 12, 0.85], [7, 0.9], [8, 1.6], [10, 0.9], [11, 0.9], [12, 1.6], [14, 0.9, 12, 0.85], [15, 0.9]],
  walk: [[0, 3], [4, 3, 7, 0.85], [8, 3, 12, 0.9], [12, 3, 7, 0.85]],
  bounce: [[0, 1.6], [3, 1.4], [6, 1.6, 12, 0.85], [8, 1.6], [10, 1.4, 7, 0.8], [11, 1.4], [14, 1.6, 12, 0.85]],
  long: [[0, 15]],
};
/** The deep tone an octave below the bass, which leaves room for each kick. It is felt more than it is heard. */
const floor = (song, chords, bars, { lowest = 16, loud = 1, row = [[0, 3.6], [4, 3.6], [8, 3.6], [12, 3.6]] } = {}) => song.bass('under', chords, bars, row, { lowest, loud, player: play.sub, growl: 0.12 });

/** Everybody holds their breath: the wind rises and the snare runs until `bar`, and there it all comes down. */
function drop(song, bar, { bars = 2, snare = 'X...X...X...X...X.X.X.X.XXXXXXXX' } = {}) {
  play.sweep(song.track('wind'), { at: song.time((bar - bars) * 16), length: song.time(bar * 16) - song.time((bar - bars) * 16) });
  song.drums('snare', { chipsnare: snare }, [bar - snare.length / 16, bar], { grow: [0.3, 0.95] });
  fall(song, bar);
}
function fall(song, bar, loud = 1) {
  play.drum(song.track('fall'), 'boom', song.time(bar * 16), loud);
  play.drum(song.track('fall'), 'crash', song.time(bar * 16), 0.35 * loud, 0.2);
}
/** Four on the floor, and what belongs to it */
function dance(song, bars, { snare = '....X.......X..o', hat = 'xoXoxoXoxoXoxoXo' } = {}) {
  song.drums('kick', { punch: 'X...X...X...X...' }, bars);
  song.drums('snare', { chipsnare: snare, clap: '....X.......X...' }, bars);
  song.drums('hat', { chiphat: hat, open: '..X...X...X...X.' }, bars);
}

// --- 1 Meadow: Morning Mood, from Peer Gynt, Edvard Grieg, 1875 --------------------------------------------------------------------

/**
 * The score has six quavers in a bar, three and three. Here they become 3 + 3 + 2 steps, which is the rhythm of the Caribbean, and so the
 * tune walks over a beat of four without losing a note.
 */
const MORNING = tune(`
  B5:3 G#5:3 F#5:2 E5:3 F#5:3 G#5:2 | B5:3 G#5:3 F#5:2 E5:4 F#5:1 G#5:1 F#5:1 G#5:1 |
  B5:3 G#5:3 B5:2 C#6:3 G#5:3 C#6:2 | B5:3 G#5:3 F#5:2 E5:8 |
  B5:3 G#5:3 F#5:2 E5:3 F#5:3 G#5:2 | B5:3 G#5:3 F#5:2 E5:4 F#5:1 G#5:1 F#5:1 G#5:1 |
  B5:3 G#5:3 B5:2 C#6:3 G#5:3 C#6:2 | B5:3 G#5:3 F#5:2 E5:4 D#5:4`);
/** The same, with holes in it to dance through */
const MORNING_HOOK = tune(`
  B5:2 r:1 G#5:2 r:1 F#5:2 E5:2 r:1 F#5:2 r:1 G#5:2 | B5:1 r:1 B5:1 G#5:2 r:1 F#5:1 r:1 E5:2 r:1 E6:2 r:1 B5:2 |
  B5:2 r:1 G#5:2 r:1 B5:2 C#6:2 r:1 G#5:2 r:1 C#6:2 | B5:2 r:1 G#5:2 r:1 F#5:2 E5:3 r:5 |
  B5:2 r:1 G#5:2 r:1 F#5:2 E5:2 r:1 F#5:2 r:1 G#5:2 | B5:1 r:1 B5:1 G#5:2 r:1 F#5:1 r:1 E5:2 r:1 E6:2 r:1 B5:2 |
  B5:2 r:1 G#5:2 r:1 B5:2 C#6:2 r:1 E6:2 r:1 C#6:2 | B5:2 r:1 G#5:2 r:1 F#5:2 E5:4 D#5:4`);
/** What somebody else says in the pauses */
const MORNING_ANSWER = tune(`
  r:16 | r:16 | r:16 | r:8 G#5:1 B5:1 C#6:2 E6:4 | r:16 | r:16 | r:16 | r:8 F#5:1 G#5:1 B5:2 F#6:4`);

function meadow() {
  const song = new Song({ tempo: [[28, 122]], seed: 3 });
  const chords = chordsOf('Eadd9 Amaj7 C#m7 G#m7,Aadd9 Eadd9 Amaj7 C#m7 F#m7,F#m7,A,B');
  const last = later(chords, 4);
  arpeggios(song, chords, [0, 4], [0, 3, 6, 8, 11, 14], { loud: 0.7, width: 0.125 });
  arpeggios(song, chords, [4, 12], OFF, { loud: 0.9 });
  arpeggios(song, chords, [12, 16], EIGHTHS, { loud: 0.6, width: 0.5 });
  arpeggios(song, chords, [16, 24], [0, 3, 6, 10, 13]);
  arpeggios(song, last, [24, 28], [0, 3, 6, 10, 13]);
  lead(song, barsOf(MORNING, 0, 4), 0, { width: 0.5, ...SINGING });
  lead(song, MORNING, 4, SINGING);
  second(song, MORNING_ANSWER, 4, { width: 0.125, fade: 0.3, loud: 1 });
  lead(song, barsOf(MORNING, 0, 4), 12, { up: -12, width: 0.5, ...SINGING });
  lead(song, MORNING_HOOK, 16);
  second(song, MORNING_HOOK, 16, { up: -12 });
  second(song, MORNING_ANSWER, 16, { width: 0.125, fade: 0.3, loud: 1 });
  lead(song, barsOf(MORNING, 4, 8), 24, SINGING);
  second(song, barsOf(MORNING, 4, 8), 24, { up: -12 });
  song.bass('bass', chords, [4, 12], [[0, 2], [3, 2], [6, 2], [8, 2], [11, 2], [14, 1.6, 12]], { growl: 0.3 });
  song.bass('bass', chords, [12, 15], BASS.long, { growl: 0.15, loud: 0.8 });
  song.bass('bass', chords, [16, 24], BASS.octaves, { growl: 0.6 });
  song.bass('bass', last, [24, 28], BASS.octaves, { growl: 0.65 });
  floor(song, chords, [16, 24]);
  floor(song, last, [24, 28]);
  each([[0, 4], [4, 12], [12, 16]], (bars) => wash(song, chords, bars, [900, 1100]));
  wash(song, chords, [16, 24], [2400, 1500]);
  wash(song, last, [24, 28], [2600, 1500]);
  song.drums('kick', { chipkick: 'X...X...X...X...' }, [4, 12], { loud: 0.8 });
  song.drums('snare', { chipsnare: '....X.......X...' }, [4, 12]);
  song.drums('hat', { chiphat: 'x.X.x.X.x.X.x.Xo' }, [2, 14]);
  dance(song, [16, 28]);
  drop(song, 16);
  return song.finish(levels(song));
}

// --- 2 Tropical island: Habanera, from Carmen, Georges Bizet, 1875 ------------------------------------------------------------------

/** Her song comes from Havana, and so does its rhythm. One bar of it is as long as one bar here. */
const HABANERA = tune(`
  C5:3 C5:3 C5:2 B4:4 A#4:4 | A4:4 A4:2 A4:2 G#4:4 G4:4 | F4:2 G4:1 F4:1 E4:2 F4:2 G4:4 F4:4 | E4:7 r:1 D5:4 C#5:4 |
  C5:3 C5:3 C5:2 B4:4 A#4:4 | A4:4 A4:2 A4:2 G4:4 F4:4 | E4:2 F4:1 E4:1 D4:2 E4:2 F4:4 E4:4 | D4:7 r:1 D5:4 C#5:4`);
/** Twice as fast */
const HABANERA_HOOK = tune(`
  C6:2 C6:1 C6:1 B5:2 A#5:2 A5:2 A5:1 A5:1 G#5:2 G5:2 | F5:1 G5:1 E5:1 F5:1 G5:2 F5:2 E5:3 r:1 D6:2 C#6:2 |
  C6:2 C6:1 C6:1 B5:2 A#5:2 A5:2 A5:1 A5:1 G5:2 F5:2 | E5:1 F5:1 D5:1 E5:1 F5:2 E5:2 D5:3 r:1 D6:2 C#6:2`);
/** Somebody sings along from the water. */
const HABANERA_CALL = tune('A5:3 r:3 C6:2 A5:2 r:6 | G5:3 r:3 F5:2 E5:4 r:4 | A5:3 r:3 C6:2 D6:2 r:6 | C6:3 r:3 A5:2 G5:4 r:4');

function island() {
  const song = new Song({ tempo: [[32, 118]], seed: 6 });
  const slow = chordsOf('Dm7 Fadd9 A#maj7 C,A Dm7 Fadd9 C A#add9,A');
  const quick = chordsOf('Dm7 A#maj7,A Fadd9 C,A');
  // long, short, and two more: the bass of the score
  const habanera = [[0, 5], [6, 1.7, 7, 0.85], [8, 3.4, 12, 0.9], [12, 3.4, 7, 0.9]];
  song.bass('bass', slow, [0, 16], habanera, { lowest: 29, growl: 0.3 });
  song.bass('bass', slow, [16, 19], BASS.long, { lowest: 29, growl: 0.15, loud: 0.8 });
  song.bass('bass', quick, [20, 32], BASS.sway, { lowest: 29, growl: 0.6 });
  floor(song, slow, [8, 16], { loud: 0.6 });
  floor(song, quick, [20, 32]);
  lead(song, HABANERA, 0, { width: 0.5, ...SINGING });
  lead(song, HABANERA, 8, { up: 12, ...SINGING });
  second(song, HABANERA, 8, { fade: 0.35 });
  lead(song, barsOf(HABANERA, 0, 4), 16, { width: 0.125, fade: 0.7, tremble: 1 });
  for (const bar of [20, 24]) {
    lead(song, HABANERA_HOOK, bar, { fade: 0.35 });
    second(song, HABANERA_HOOK, bar, { up: -12 });
  }
  song.line('extra', play.steelpan, HABANERA_CALL, { bar: 24 });
  song.line('extra', play.steelpan, HABANERA_CALL, { bar: 28 });
  lead(song, tune('r:16 | r:16 | r:16 | r:8 D5:4 C#5:4'), 28, { width: 0.5, fade: 0.5 });
  arpeggios(song, slow, [0, 8], [2, 6, 10, 13], { loud: 0.75, width: 0.125 });
  arpeggios(song, slow, [8, 16], [2, 6, 10, 13], { loud: 0.95 });
  arpeggios(song, slow, [16, 20], EIGHTHS, { loud: 0.6, width: 0.5 });
  arpeggios(song, quick, [20, 32], [0, 3, 6, 10, 13]);
  wash(song, slow, [4, 16], [900, 1100]);
  wash(song, slow, [16, 20], [900, 2800]);
  wash(song, quick, [20, 32], [2400, 1500]);
  const hands = { tumba: 'x......xx.....ox', conga: '...x..x....x..x.', slap: '....x.......x...' };
  song.drums('hands', hands, [4, 16], { pan: -0.35 });
  song.drums('hands', hands, [20, 32], { pan: -0.35 });
  song.drums('sticks', { clave: 'X..X..X...X.X...' }, [0, 32], { pan: 0.5 });
  song.drums('kick', { chipkick: 'X.....x.X...x...' }, [2, 8], { loud: 0.8 });
  song.drums('kick', { chipkick: 'X...X...X...X...' }, [8, 16], { loud: 0.85 });
  song.drums('snare', { chipsnare: '....X.......X...' }, [8, 16]);
  song.drums('hat', { chiphat: 'x.X.x.X.x.X.x.Xo' }, [4, 18]);
  dance(song, [20, 32], { snare: '...X..X....X..X.' });
  drop(song, 20);
  return song.finish(levels(song, { extra: { db: -23.5 } }));
}

// --- 3 Flower garden: Waltz of the Flowers, from The Nutcracker, Pyotr Tchaikovsky, 1892 ------------------------------------------------

/** The horns. Three beats become 3 + 3 + 2 steps here as well, so two bars of the waltz are one of these. The last two bars are not his. */
const HORNS = tune(`
  A4:3 D5:3 F#5:2 G5:7 F#5:1 | F#5:14 r:2 | A4:3 D5:3 F#5:2 G5:3 F#5:4 E5:1 | A5:6 D5:2 r:4 A4:1 B4:1 C#5:1 D5:1 |
  D#5:2 F#5:1 D#5:2 F#5:1 E5:2 r:4 C5:1 D5:1 D#5:1 E5:1 | F#5:2 A5:1 F#5:2 A5:1 G5:2 r:4 E5:1 F#5:1 G5:1 A5:1 |
  B5:3 A5:3 G5:2 F#5:3 E5:3 D5:2 | E5:6 F#5:2 E5:4 r:4`);
/** The strings, and the flutes that laugh at them */
const STRINGS = tune(`
  F#5:5 r:1 C#5:2 E5:5 r:1 B4:2 | D5:5 r:1 G4:2 C#6:1 D6:1 C#6:1 D6:1 C#6:1 C6:1 C#6:2 |
  G5:5 r:1 D5:2 F#5:5 r:1 C#5:2 | E5:5 r:1 A4:2 D6:1 E6:1 D6:1 E6:1 D6:1 C#6:1 D6:2 |
  F#5:5 r:1 C#5:2 E5:5 r:1 B4:2 | D5:5 r:1 G4:2 C#6:1 D6:1 C#6:1 D6:1 C#6:1 C6:1 C#6:2 |
  G5:5 r:1 D5:2 B5:5 r:1 G5:2 | F#5:5 r:1 E5:2 D5:5 r:3`);

function garden() {
  const song = new Song({ tempo: [[32, 124]], seed: 8 });
  const horns = chordsOf('D,G D D,A7 D B7,Em D7,G G,D A7');
  const strings = chordsOf('D,F#m7 Em7,A7 G,A7 Dmaj7,D D,F#m7 Em7,A7 G,Em7 A7,D');
  // before the gate is open
  lead(song, barsOf(HORNS, 0, 4), 0, { width: 0.5, ...SINGING });
  song.line('extra', play.glockenspiel, barsOf(STRINGS, 0, 4).filter(({ step }) => step % 32 >= 24), { bar: 0, up: 12, loud: 0.8 });
  arpeggios(song, horns, [0, 4], [0, 3, 6, 8, 11, 14], { loud: 0.7, width: 0.125 });
  lead(song, HORNS, 4, SINGING);
  second(song, HORNS, 4, { up: -12, width: 0.25 });
  arpeggios(song, horns, [4, 12], [3, 6, 11, 14], { loud: 0.9 });
  song.bass('bass', horns, [4, 12], BASS.sway, { growl: 0.3 });
  // somebody has a music box
  song.line('extra', play.glockenspiel, barsOf(STRINGS, 0, 4), { bar: 12, up: 12 });
  second(song, barsOf(STRINGS, 0, 4), 12, { up: 0, fade: 0.5, tremble: 1 });
  arpeggios(song, strings, [12, 16], EIGHTHS, { loud: 0.55, width: 0.5 });
  song.bass('bass', strings, [12, 15], [[0, 7], [8, 7]], { growl: 0.15, loud: 0.8 });
  // everything is in flower
  lead(song, STRINGS, 16);
  second(song, STRINGS, 16, { up: -12 });
  lead(song, HORNS, 24, { fade: 0.45 });
  second(song, HORNS, 24, { up: -12 });
  song.line('extra', play.glockenspiel, tune(`
    r:12 A5:1 D6:1 F#6:2 | r:4 A5:2 r:1 F#5:2 r:1 A5:2 D6:4 | r:12 A5:1 C#6:1 E6:2 | r:8 C#6:2 r:1 A5:2 r:3 |
    r:8 B5:1 E6:1 G6:2 r:4 | r:8 B5:1 D6:1 G6:2 r:4 | r:16 | r:4 C#6:2 r:1 E6:2 r:1 G6:2 A6:4`), { bar: 24 });
  arpeggios(song, strings, [16, 24], [0, 3, 6, 8, 11, 14]);
  arpeggios(song, horns, [24, 32], [0, 3, 6, 8, 11, 14]);
  song.bass('bass', strings, [16, 24], BASS.octaves, { growl: 0.6 });
  song.bass('bass', horns, [24, 32], BASS.sway, { growl: 0.65 });
  floor(song, strings, [16, 24]);
  floor(song, horns, [24, 32]);
  each([[0, 4], [4, 12]], (bars) => wash(song, horns, bars, [900, 1200]));
  wash(song, strings, [12, 16], [900, 2600]);
  wash(song, strings, [16, 24], [2400, 1500]);
  wash(song, horns, [24, 32], [2600, 1500]);
  song.drums('kick', { chipkick: 'X...X...X...X...' }, [4, 12], { loud: 0.85 });
  song.drums('snare', { chipsnare: '....X.......X...' }, [4, 12]);
  song.drums('hat', { chiphat: 'x..x..x.x..x..x.' }, [2, 14]);
  dance(song, [16, 32]);
  drop(song, 16);
  fall(song, 24, 0.6);
  return song.finish(levels(song, { extra: { db: -26 } }));
}

// --- 4 Desert: Rondo alla Turca, Wolfgang Amadeus Mozart, about 1783 -------------------------------------------------------------------

/** Each of these begins a beat before its bar. */
const TURKISH = tune(`
  B4:1 A4:1 G#4:1 A4:1 C5:2 r:2 D5:1 C5:1 B4:1 C5:1 E5:2 r:2 | F5:1 E5:1 D#5:1 E5:1 B5:1 A5:1 G#5:1 A5:1 B5:1 A5:1 G#5:1 A5:1 C6:4 |
  A5:2 C6:2 B5:2 A5:2 G5:2 A5:2 B5:2 A5:2 | G5:2 A5:2 B5:2 A5:2 G5:2 F#5:2 E5:4`);
const TURKISH_SECOND = tune(`
  E5:2 F5:2 G5:2 G5:2 A5:1 G5:1 F5:1 E5:1 D5:4 | E5:2 F5:2 G5:2 G5:2 A5:1 G5:1 F5:1 E5:1 D5:4 |
  C5:2 D5:2 E5:2 E5:2 F5:1 E5:1 D5:1 C5:1 B4:4 | C5:2 D5:2 E5:2 E5:2 F5:1 E5:1 D5:1 C5:1 B4:4`);
/** The janissaries come round the corner. In the score this is in A major; here it is in C, which has the same notes as the rest. */
const TURKISH_BAND = tune(`
  C5:2 D5:2 E5:4 C5:2 D5:2 E5:2 D5:2 | C5:2 B4:2 A4:2 B4:2 C5:2 D5:2 B4:2 G4:2 |
  C5:2 D5:2 E5:4 C5:2 D5:2 E5:2 D5:2 | C5:2 B4:2 A4:2 D5:2 B4:2 G4:2 C5:4`);

function desert() {
  const song = new Song({ tempo: [[32, 126]], seed: 9 });
  const march = chordsOf('Am Am Em Em,E7');
  const turn = chordsOf('C,G C,G Am,E Am,E');
  const band = chordsOf('C F,G C F,G,C,C');
  const EARLY = -0.25;
  // a caravan, far away
  lead(song, TURKISH.slice(4), EARLY, { width: 0.125, fade: 0.25 });
  lead(song, TURKISH, 4 + EARLY, { fade: 0.25 });
  second(song, TURKISH, 4 + EARLY, { up: -12, fade: 0.2 });
  lead(song, TURKISH_SECOND, 8 + EARLY, { fade: 0.3 });
  second(song, TURKISH_SECOND, 8 + EARLY, { up: -12 });
  // the heat stands still
  lead(song, TURKISH, 12 + EARLY, { up: -12, width: 0.5, fade: 0.3 });
  // and there they are
  for (const [bar, up] of [[16, 0], [20, 12], [28, 12]]) {
    lead(song, TURKISH_BAND, bar + EARLY, { up, fade: 0.35 });
    second(song, TURKISH_BAND, bar + EARLY, { up: up - 12 });
  }
  second(song, TURKISH_BAND, 16 + EARLY, { up: 12, width: 0.125, loud: 0.6 });
  lead(song, TURKISH_SECOND, 24 + EARLY, { fade: 0.3 });
  second(song, TURKISH_SECOND, 24 + EARLY, { up: 12, width: 0.125, loud: 0.6 });
  // the end leads into the beginning
  lead(song, TURKISH.slice(0, 4), 31 + 0.75, { width: 0.125, fade: 0.25 });

  arpeggios(song, march, [4, 8], OFF, { loud: 0.8, lowest: 60 });
  arpeggios(song, turn, [8, 12], OFF, { loud: 0.9, lowest: 60 });
  arpeggios(song, march, [12, 16], EIGHTHS, { loud: 0.55, width: 0.5, lowest: 60 });
  for (const bar of [16, 20, 28]) arpeggios(song, band, [bar, bar + 4], [2, 3, 6, 10, 11, 14]);
  arpeggios(song, turn, [24, 28], [2, 3, 6, 10, 11, 14]);
  // one, and then three quick ones, as the left hand has it
  const left = [[0, 1.6], [2, 1.4, 12, 0.7], [4, 1.4, 12, 0.7], [6, 1.4, 12, 0.7], [8, 1.6], [10, 1.4, 12, 0.7], [12, 1.4, 12, 0.7], [14, 1.4, 12, 0.7]];
  song.bass('bass', march, [0, 8], left, { growl: 0.25 });
  song.bass('bass', turn, [8, 12], BASS.octaves, { growl: 0.35 });
  song.bass('bass', march, [12, 15], BASS.long, { growl: 0.15, loud: 0.8 });
  for (const bar of [16, 20, 28]) song.bass('bass', band, [bar, bar + 4], BASS.gallop, { growl: 0.6 });
  song.bass('bass', turn, [24, 28], BASS.octaves, { growl: 0.65 });
  for (const bar of [16, 20, 28]) floor(song, band, [bar, bar + 4]);
  floor(song, turn, [24, 28]);
  wash(song, march, [0, 8], [500, 900], { lowest: 48 });
  wash(song, turn, [8, 12], [900, 1400]);
  wash(song, march, [12, 16], [500, 2600], { lowest: 48 });
  for (const bar of [16, 20, 28]) wash(song, band, [bar, bar + 4], [2400, 1500]);
  wash(song, turn, [24, 28], [2200, 1500]);

  // dum, tek, tek, dum, tek
  const hands = { tumba: 'X.....o.X.....o.', slap: '..x...x.o...x..o', conga: '...o.o...o.o..o.' };
  song.drums('hands', hands, [0, 16], { pan: -0.3 });
  song.drums('hands', hands, [16, 32], { pan: -0.3 });
  song.drums('sticks', { ding: 'x...x...x...x.x.' }, [4, 12], { pan: 0.5 });
  song.drums('sticks', { ding: 'x.x.x.x.x.x.x.x.' }, [16, 32], { pan: 0.5 });
  song.drums('kick', { chipkick: 'X.......X.....x.' }, [4, 8], { loud: 0.85 });
  song.drums('kick', { chipkick: 'X...X...X...X...' }, [8, 12], { loud: 0.85 });
  song.drums('snare', { chipsnare: '....X.......X.xx' }, [8, 12]);
  song.drums('hat', { chiphat: 'x.X.x.X.x.X.x.Xo' }, [4, 14]);
  dance(song, [16, 32], { snare: '....X..o....X.xx' });
  drop(song, 16);
  for (const bar of [20, 28]) fall(song, bar, 0.6);
  return song.finish(levels(song, { sticks: { db: -35 }, hands: { db: -25.5 } }));
}

// --- 5 Lily lake: The Swan, from The Carnival of the Animals, Camille Saint-Saëns, 1886 --------------------------------------------------

/** Six beats in a bar of the cello, two times three. Bars 4, 7 and 8 are not his. */
const SWAN = tune(`
  G5:3 F#5:3 B4:2 E5:3 D5:3 G4:2 | A4:7 B4:1 C5:6 r:2 | E4:6 F#4:1 G4:1 A4:2 B4:1 C5:2 D5:1 E5:1 F#5:1 | B5:10 A5:2 G5:2 D5:2 |
  G5:3 F#5:3 B4:2 E5:3 D5:3 G4:2 | A4:7 B4:1 C5:6 E5:2 | D5:6 E5:1 F#5:1 G5:2 A5:1 B5:2 C6:1 B5:1 A5:1 | G5:12 r:4`);
const SWAN_HOOK = tune(`
  G5:2 r:1 F#5:2 r:1 B4:2 E5:2 r:1 D5:2 r:1 G4:2 | A4:2 r:1 A4:2 r:1 B4:2 C5:4 r:2 D5:2 |
  E5:2 r:1 E5:1 F#5:1 r:1 G5:2 A5:2 r:1 B5:2 r:1 F#5:2 | B5:4 r:2 A5:2 G5:4 r:2 D5:2 |
  G5:2 r:1 F#5:2 r:1 B4:2 E5:2 r:1 D5:2 r:1 G4:2 | A4:2 r:1 A4:2 r:1 B4:2 C5:4 r:2 D5:2 |
  E5:2 r:1 E5:1 F#5:1 r:1 G5:2 A5:2 r:1 B5:2 r:1 C6:2 | B5:2 r:1 A5:2 r:1 F#5:2 G5:4 r:4`);

function lake() {
  const song = new Song({ tempo: [[28, 110]], seed: 10 });
  const chords = chordsOf('G,Em7 Am7,D7 C,D7 G,Em7 G,Em7 Am7,D7 C,D7 G');
  // the water: the two pianos of the score
  const water = (step) => [[0, 0], [1, 1], [2, 3], [3, 2]].map(([at, which]) => [step + at, which, 2, at ? 0.75 : 1]);
  const ripples = [0, 4, 8, 12].flatMap(water);
  each([[0, 4], [4, 12], [12, 16]], (bars) => song.figure('water', play.pluck, chords, bars, ripples, { lowest: 59, bright: 0.22, fade: 0.1, wide: 0.5 }));
  song.figure('water', play.pluck, chords, [16, 28], ripples, { lowest: 59, bright: 0.4, fade: 0.08, wide: 0.5 });
  lead(song, barsOf(SWAN, 0, 4), 0, { width: 0.5, fade: 0.9, tremble: 1, hold: 0.98 });
  lead(song, SWAN, 4, { fade: 0.8, tremble: 1, hold: 0.98 });
  second(song, SWAN, 4, { up: -12, fade: 0.8, hold: 0.98 });
  lead(song, barsOf(SWAN, 0, 4), 12, { width: 0.125, fade: 0.9, tremble: 1, hold: 0.98 });
  lead(song, SWAN_HOOK, 16);
  second(song, SWAN_HOOK, 16, { up: -12 });
  lead(song, barsOf(SWAN, 4, 8), 24, { fade: 0.7, tremble: 1, hold: 0.98 });
  second(song, barsOf(SWAN_HOOK, 4, 8), 24, { up: 0, width: 0.125, loud: 0.8 });
  song.line('extra', play.kalimba, tune('r:16 | r:8 E6:2 r:1 D6:2 r:3 | r:16 | r:8 B5:1 D6:1 G6:2 r:4'), { bar: 4 });
  song.line('extra', play.kalimba, tune('r:16 | r:8 E6:2 r:1 D6:2 r:3 | r:16 | r:8 B5:1 D6:1 G6:2 r:4'), { bar: 16 });
  song.line('extra', play.kalimba, tune('r:16 | r:8 E6:2 r:1 D6:2 r:3 | r:16 | r:8 D6:1 G6:1 B6:2 r:4'), { bar: 20 });
  arpeggios(song, chords, [16, 28], [3, 6, 11, 14], { loud: 0.9 });
  song.bass('bass', chords, [4, 12], [[0, 5], [6, 1.7, 12, 0.8], [8, 5], [14, 1.7, 12, 0.8]], { growl: 0.25 });
  song.bass('bass', chords, [12, 15], [[0, 7], [8, 7]], { growl: 0.12, loud: 0.8 });
  song.bass('bass', chords, [16, 28], BASS.sway, { growl: 0.55 });
  floor(song, chords, [8, 12], { loud: 0.6 });
  floor(song, chords, [16, 28]);
  each([[0, 4], [4, 12]], (bars) => wash(song, chords, bars, [700, 1100]));
  wash(song, chords, [12, 16], [900, 2600]);
  wash(song, chords, [16, 28], [2300, 1500]);
  song.drums('kick', { chipkick: 'X...X...X...X...' }, [4, 12], { loud: 0.75 });
  song.drums('snare', { snap: '....X.......X...' }, [4, 12]);
  song.drums('hat', { chiphat: '..x...x...x...xo' }, [6, 14]);
  dance(song, [16, 28]);
  drop(song, 16);
  return song.finish(levels(song, { water: { db: -26, pump: 0.4, echo: 0.25, hall: 0.35, thin: 160 }, extra: { db: -26 }, lead: { echo: 0.28, hall: 0.22 } }));
}

// --- 6 Autumn forest: Autumn, from The Four Seasons, Antonio Vivaldi, 1725 --------------------------------------------------------------

/** The farmers dance after the harvest. He gives them phrases of three bars; the fourth one belongs to those who answer. */
const AUTUMN = tune(`
  A5:2 A5:2 A5:2 A#5:2 A5:4 A5:2 A#5:2 | A5:2 A5:2 A5:2 A5:2 A#5:4 A5:2 A#5:2 | A5:2 G5:1 A5:1 A#5:2 A5:2 G5:4 r:4 | r:16 |
  A5:2 A5:2 A5:2 C6:2 D5:4 D5:2 D5:2 | G5:2 G5:2 G5:2 A#5:2 C5:4 C5:2 F5:2 | A5:2 A5:2 A5:2 A#5:2 A5:2 A5:2 A5:2 A#5:2 | A5:2 A5:2 A5:2 A#5:2 A5:2 G5:1 A5:1 A#5:2 G5:2`);
/** The second violin */
const AUTUMN_BELOW = tune(`
  F5:2 F5:2 F5:2 G5:2 F5:4 F5:2 G5:2 | F5:2 F5:2 F5:2 F5:2 G5:4 F5:2 G5:2 | F5:2 E5:1 F5:1 G5:2 F5:2 E5:4 r:4 | A4:2 G4:1 A4:1 A#4:2 A4:2 G4:2 C5:2 E5:2 G5:2 |
  F5:2 F5:2 F5:2 A5:2 A#4:4 A#4:2 A#4:2 | E5:2 E5:2 E5:2 G5:2 A4:4 A4:2 C5:2 | F5:2 F5:2 F5:2 G5:2 F5:2 F5:2 F5:2 G5:2 | F5:2 F5:2 F5:2 G5:2 F5:2 E5:1 F5:1 G5:2 E5:2`);
const AUTUMN_HOOK = tune(`
  A5:2 r:1 A5:2 r:1 A#5:2 A5:2 r:1 A5:2 r:1 A#5:2 | A5:2 r:1 A5:2 r:1 A5:2 A#5:2 r:1 A5:2 r:1 A#5:2 |
  A5:1 G5:1 A5:1 r:1 A#5:2 A5:2 G5:3 r:1 C6:2 r:2 | r:2 C6:1 r:1 D6:2 C6:2 A#5:2 A5:2 G5:2 E5:2 |
  A5:2 r:1 A5:2 r:1 C6:2 D5:2 r:1 D5:2 r:1 D5:2 | G5:2 r:1 G5:2 r:1 A#5:2 C5:2 r:1 C5:2 r:1 F5:2 |
  A5:2 r:1 A5:2 r:1 A#5:2 A5:2 r:1 A5:2 r:1 A#5:2 | A5:1 G5:1 A5:1 r:1 A#5:2 G5:2 F5:4 r:4`);

function autumn() {
  const song = new Song({ tempo: [[32, 122]], seed: 11 });
  const chords = chordsOf('F F,A# F,C C7 F,A# C7,F F F,C7');
  const hook = chordsOf('Dm7 A#maj7 F C Dm7,A# C7,F A#maj7 C7,F');
  lead(song, AUTUMN, 0, { width: 0.5, fade: 0.25 });
  lead(song, AUTUMN, 8, { fade: 0.28 });
  second(song, AUTUMN_BELOW, 8, { fade: 0.2, loud: 1 });
  second(song, barsOf(AUTUMN_BELOW, 3, 4), 3, { fade: 0.2, loud: 0.9 });
  lead(song, barsOf(AUTUMN_HOOK, 0, 4), 16, { up: -12, width: 0.5, fade: 0.35 });
  lead(song, AUTUMN_HOOK, 20, { fade: 0.35 });
  second(song, AUTUMN_HOOK, 20, { up: -12 });
  lead(song, barsOf(AUTUMN, 4, 8), 28, { fade: 0.3 });
  second(song, barsOf(AUTUMN_BELOW, 4, 8), 28, { fade: 0.2, loud: 1 });
  // leaves come down in the pauses
  song.line('extra', play.kalimba, tune('r:16 | r:16 | r:8 r:2 G6:1 E6:1 C6:2 A5:2 | r:16 | r:16 | r:16 | r:16 | r:8 r:2 C6:1 A5:1 G5:2 F5:2'), { bar: 20 });
  arpeggios(song, chords, [8, 16], OFF, { loud: 0.9 });
  arpeggios(song, hook, [16, 20], EIGHTHS, { loud: 0.55, width: 0.5 });
  arpeggios(song, hook, [20, 28], [0, 3, 6, 10, 13]);
  const last = later(chords, 4);
  arpeggios(song, last, [28, 32], OFF);
  // the boots of the farmers: root and fifth
  const boots = [[0, 1.8], [4, 1.6, 7, 0.85], [8, 1.8], [12, 1.6, 7, 0.85], [14, 1.4, 12, 0.7]];
  song.bass('bass', chords, [0, 8], boots, { growl: 0.3 });
  song.bass('bass', chords, [8, 16], [[0, 1.7], [2, 1.5, 12, 0.75], [4, 1.7, 7], [6, 1.5, 12, 0.75], [8, 1.7], [10, 1.5, 12, 0.75], [12, 1.7, 7], [14, 1.5, 12, 0.75]], { growl: 0.4 });
  song.bass('bass', hook, [16, 19], BASS.long, { growl: 0.15, loud: 0.8 });
  song.bass('bass', hook, [20, 28], BASS.bounce, { growl: 0.65 });
  song.bass('bass', last, [28, 32], BASS.octaves, { growl: 0.65 });
  floor(song, chords, [8, 16], { loud: 0.6 });
  floor(song, hook, [20, 28]);
  floor(song, last, [28, 32]);
  wash(song, chords, [0, 16], [900, 1200]);
  wash(song, hook, [16, 20], [800, 2600]);
  wash(song, hook, [20, 28], [2400, 1500]);
  wash(song, last, [28, 32], [2600, 1600]);
  song.drums('hands', { clap: '....X.......X.x.', low: 'x..x..x...x..x..' }, [2, 16], { pan: 0.15 });
  song.drums('hands', { clap: '....X.......X.x.', low: 'x..x..x...x..x..' }, [20, 32], { pan: 0.15 });
  song.drums('kick', { chipkick: 'X.......X.......' }, [0, 8], { loud: 0.85 });
  song.drums('kick', { chipkick: 'X...X...X...X...' }, [8, 16], { loud: 0.85 });
  song.drums('snare', { chipsnare: '....X.......X...' }, [8, 16]);
  song.drums('hat', { chiphat: '..X...X...X...Xo' }, [2, 8]);
  song.drums('hat', { chiphat: 'x.Xox.Xox.Xox.Xo' }, [8, 18]);
  dance(song, [20, 32]);
  drop(song, 20);
  fall(song, 28, 0.6);
  return song.finish(levels(song, { extra: { db: -27 } }));
}

// --- 7 Volcano: In the Hall of the Mountain King, from Peer Gynt, Edvard Grieg, 1875 ------------------------------------------------------

/** One section of the score as notes with a step */
function section(name, voice = 'melody') {
  const score = read(name, SECTIONS[name]);
  let step = 0;
  const notes = [];
  for (const [note, length] of score[voice]) {
    if (note) notes.push({ note, step, length });
    step += length;
  }
  return notes;
}

/** The last level of an old game: on tiptoe first, and then you run. It gets faster every eight bars, as Grieg wanted it. */
function volcano() {
  const song = new Song({ tempo: [[8, 120], [8, 130], [8, 140], [8, 150], [4, 154]], seed: 7, echo: 2 });
  const low = chordsOf('Am Am Am C Am Am Am C');
  const high = chordsOf('E E E E E E E E');
  const end = chordsOf('Am Am E Am');
  lead(song, section('creep'), 0, { up: -12, width: 0.5, fade: 0.1, hold: 0.6 });
  second(song, section('creep').filter(({ step }) => step >= 64), 0, { width: 0.125, fade: 0.07, hold: 0.5, loud: 0.5 });
  lead(song, section('higher'), 8, { fade: 0.12, hold: 0.7 });
  second(song, section('higher', 'second'), 8, { fade: 0.1, hold: 0.7, loud: 1 });
  for (const bar of [16, 24]) {
    lead(song, section('wild'), bar, { fade: 0.25, hold: 0.85 });
    second(song, section('wild', 'second'), bar, { fade: 0.2, hold: 0.85, loud: 1 });
  }
  second(song, section('wild'), 24, { up: -12, fade: 0.2, hold: 0.85 });
  lead(song, section('strokes'), 32, { fade: 0.3, hold: 0.85 });
  second(song, section('strokes', 'second'), 32, { hold: 0.85, loud: 1 });
  arpeggios(song, high, [8, 16], OFF, { loud: 0.7, width: 0.125, lowest: 60 });
  arpeggios(song, low, [16, 24], OFF, { loud: 0.9, lowest: 60 });
  arpeggios(song, low, [24, 32], EIGHTHS, { lowest: 60 });
  song.bass('bass', low, [0, 8], [[0, 1.4], [8, 1.4]], { lowest: 33, growl: 0.3 });
  song.bass('bass', high, [8, 16], [[0, 1.5], [4, 1.5], [8, 1.5], [12, 1.5]], { growl: 0.4 });
  song.bass('bass', low, [16, 24], BASS.octaves, { growl: 0.65 });
  song.bass('bass', low, [24, 32], BASS.gallop, { growl: 0.75 });
  song.bass('bass', end, [32, 34], [[0, 3], [8, 1.5], [12, 1.5]], { growl: 0.8 });
  song.bass('bass', end, [34, 35], EIGHTHS.map((step) => [step, 1.4]), { growl: 0.8 });
  song.bass('bass', end, [35, 36], [[0, 3], [8, 4]], { lowest: 33, growl: 0.8 });
  floor(song, low, [16, 32]);
  wash(song, low, [0, 8], [300, 500], { lowest: 45, loud: 0.8 });
  wash(song, high, [8, 16], [500, 1100], { lowest: 45 });
  wash(song, low, [16, 24], [1100, 1700], { lowest: 45 });
  wash(song, low, [24, 32], [1800, 2800], { lowest: 45 });
  song.drums('taiko', { taiko: 'X.......o.......X...........o.o.' }, [0, 8], { loud: 0.8 });
  song.drums('taiko', { taiko: 'X.....x...x.....' }, [8, 32]);
  song.drums('kick', { chipkick: 'X...X...X...X...' }, [8, 15], { loud: 0.85 });
  song.drums('snare', { chipsnare: '....X.......X...' }, [12, 15]);
  song.drums('hat', { chiphat: 'x...x...x...x.x.' }, [4, 8]);
  song.drums('hat', { chiphat: 'x.X.x.X.x.X.x.Xo' }, [8, 16]);
  dance(song, [16, 32]);
  song.drums('kick', { punch: 'X...X...X...X...X...X...X...X...X.X.X.X.X.X.X.X.X.......X.......' }, [32, 36]);
  song.drums('snare', { chipsnare: '....X.......X.......X.......X...X.X.X.X.XXXXXXXXX.......X.......' }, [32, 36]);
  drop(song, 16, { bars: 1.5, snare: 'X...X...X.X.XXXX' });
  drop(song, 32, { bars: 1.5, snare: 'X.X.X.X.XXXXXXXX' });
  fall(song, 24, 0.6);
  return song.finish(levels(song, { lead: { echo: 0.18 }, arps: { echo: 0.15 }, pad: { db: -29, thin: 130 }, taiko: { db: -25, hall: 0.25 } }));
}

// --- 8 Snow and ice: Dance of the Sugar Plum Fairy, from The Nutcracker, Pyotr Tchaikovsky, 1892 --------------------------------------------

const SUGAR = tune(`
  r:4 G5:2 E5:2 G5:4 F#5:4 | D#5:4 E5:4 D5:2 D5:2 D5:4 | C#5:2 C#5:2 C#5:4 C5:2 C5:2 C5:4 | B4:2 E5:2 C5:2 E5:2 B4:4 r:4 |
  r:4 G4:2 E4:2 G4:4 F#4:4 | C5:4 B4:4 G5:2 G5:2 G5:4 | F#5:2 F#5:2 F#5:4 E5:2 E5:2 E5:4 | D#5:2 F#5:2 E5:2 F#5:2 D#5:4 r:4`);
/** The bass clarinet, who tumbles down the stairs whenever she stops */
const SUGAR_STAIRS = tune(`
  E3:2 r:14 | r:16 | r:16 | r:12 E3:1 D3:1 C3:1 B2:1 | A#2:3 r:13 | r:16 | r:16 | r:12 B2:1 A2:1 G2:1 F#2:1`);
const SUGAR_SECOND = tune(`
  r:4 E5:2 C#5:2 E5:4 D#5:4 | r:4 D5:2 B4:2 D5:4 C#5:4 | r:4 C5:2 A4:2 C5:4 B4:4 | r:4 B4:1 D#5:1 F#5:1 B5:1 E5:2 r:2 B4:4 |
  C#4:2 C#5:2 D#4:2 D#5:2 E4:2 E5:2 F#4:2 F#5:2 | G4:2 G5:2 E4:2 E5:2 D#4:2 D#5:2 r:4 |
  C#4:2 C#5:2 D#4:2 D#5:2 E4:2 E5:2 F#4:2 F#5:2 | G4:2 G5:2 A4:2 A5:2 B4:2 B5:2 r:4`);
/** As fast as she can */
const SUGAR_HOOK = tune(`
  r:2 G5:1 E5:1 G5:2 F#5:2 D#5:2 E5:2 D5:1 D5:1 D5:2 | C#5:1 C#5:1 C#5:2 C5:1 C5:1 C5:2 B4:1 E5:1 C5:1 E5:1 B4:2 r:2 |
  r:2 G4:1 E4:1 G4:2 F#4:2 C5:2 B4:2 G5:1 G5:1 G5:2 | F#5:1 F#5:1 F#5:2 E5:1 E5:1 E5:2 D#5:1 F#5:1 E5:1 F#5:1 D#5:2 r:2`);

function snow() {
  const song = new Song({ tempo: [[32, 120]], seed: 12 });
  const chords = chordsOf('Em,Em,Em,B7 B7,Em,G,G A,C Em C,C,C,D Am,Em,Em,Em D,C B7');
  const other = chordsOf('F#7,F#7,F#7,B E7,E7,E7,A D7,D7,D7,G B7,B7,Em,B7 A,B,C,D Em,C,B7,B7 A,B,C,D Em,C,B7,B7');
  const quick = chordsOf('Em,Em,B7,G A,C,Em,Em C,C,Am,Em D,C,B7,B7');
  lead(song, SUGAR, 0, { width: 0.5, fade: 0.14, hold: 0.7 });
  song.line('extra', play.glockenspiel, SUGAR, { bar: 0, up: 12 });
  song.line('stairs', play.chip, SUGAR_STAIRS, { bar: 0, width: 0.25, fade: 0.2, loose: 0 });
  lead(song, SUGAR_SECOND, 8, { fade: 0.2 });
  second(song, SUGAR_SECOND, 8, { up: -12, fade: 0.15 });
  song.line('extra', play.glockenspiel, SUGAR_SECOND, { bar: 8, up: 12, loud: 0.7 });
  // nobody but her
  song.line('extra', play.glockenspiel, barsOf(SUGAR, 0, 4), { bar: 16, up: 12 });
  second(song, barsOf(SUGAR, 0, 4), 16, { width: 0.125, fade: 0.1, hold: 0.5 });
  song.line('stairs', play.chip, barsOf(SUGAR_STAIRS, 0, 4), { bar: 16, width: 0.25, fade: 0.2, loose: 0 });
  for (const bar of [20, 24]) {
    lead(song, SUGAR_HOOK, bar, { fade: 0.22 });
    second(song, SUGAR_HOOK, bar, { up: -12, fade: 0.18 });
    song.line('extra', play.glockenspiel, SUGAR_HOOK, { bar, up: 12, loud: bar === 24 ? 0.9 : 0.6 });
  }
  lead(song, barsOf(SUGAR_SECOND, 4, 8), 28, { fade: 0.25 });
  second(song, barsOf(SUGAR_SECOND, 4, 8), 28, { up: 12, width: 0.125, fade: 0.2 });
  arpeggios(song, chords, [4, 8], OFF, { loud: 0.7, width: 0.125 });
  arpeggios(song, other, [8, 16], OFF, { loud: 0.85 });
  arpeggios(song, chords, [16, 20], EIGHTHS, { loud: 0.5, width: 0.5 });
  arpeggios(song, quick, [20, 28], [0, 3, 6, 10, 13]);
  const rise = later(other, 4);
  arpeggios(song, rise, [28, 32], EIGHTHS, { loud: 0.9 });
  // on the tips of the toes
  song.bass('bass', chords, [0, 8], [[0, 1.4], [4, 1.2, 12, 0.7], [8, 1.4], [12, 1.2, 12, 0.7]], { growl: 0.25 });
  song.bass('bass', other, [8, 16], [[0, 1.6], [2, 1.2, 12, 0.7], [4, 1.6], [6, 1.2, 12, 0.7], [8, 1.6], [10, 1.2, 12, 0.7], [12, 1.6], [14, 1.2, 12, 0.7]], { growl: 0.4 });
  song.bass('bass', chords, [16, 19], [[0, 7], [8, 7]], { growl: 0.12, loud: 0.8 });
  song.bass('bass', quick, [20, 28], BASS.bounce, { growl: 0.65 });
  song.bass('bass', rise, [28, 32], BASS.octaves, { growl: 0.7 });
  floor(song, other, [8, 16], { loud: 0.6 });
  floor(song, quick, [20, 28]);
  floor(song, rise, [28, 32]);
  wash(song, chords, [0, 8], [600, 900]);
  wash(song, other, [8, 16], [1000, 1400]);
  wash(song, chords, [16, 20], [700, 2600]);
  wash(song, quick, [20, 28], [2400, 1500]);
  wash(song, rise, [28, 32], [1600, 2800]);
  song.drums('sticks', { bells: 'X.x.X.x.X.x.X.xx' }, [4, 32], { pan: 0.35 });
  song.drums('kick', { chipkick: 'X.......X.......' }, [4, 8], { loud: 0.8 });
  song.drums('kick', { chipkick: 'X...X...X...X...' }, [8, 16], { loud: 0.85 });
  song.drums('snare', { chipsnare: '....X.......X...' }, [8, 16]);
  song.drums('hat', { chiphat: 'x.X.x.X.x.X.x.Xo' }, [8, 16]);
  dance(song, [20, 32]);
  drop(song, 20);
  fall(song, 28, 0.6);
  return song.finish(levels(song, { extra: { db: -24, echo: 0.3, hall: 0.3 }, stairs: { db: -27, room: 0.3 }, sticks: { db: -35 } }));
}

// --- 9 Crystal cave: Aquarium, from The Carnival of the Animals, Camille Saint-Saëns, 1886 --------------------------------------------------

const AQUARIUM = tune(`
  E5:4 D#5:4 E5:4 D#5:4 | E5:4 A4:12 | E5:4 D#5:4 E5:4 D#5:4 | E5:4 A4:12 |
  E5:4 D#5:4 E5:4 F5:4 | D5:4 C#5:4 D5:4 E5:4 | C5:4 B4:4 C5:4 D5:4 | B4:14 r:2`);
/** Twice as fast, and it stumbles on purpose */
const AQUARIUM_HOOK = tune(`
  E5:2 r:1 D#5:2 r:1 E5:1 D#5:1 E5:3 r:1 A4:3 r:1 | E5:2 r:1 D#5:2 r:1 E5:1 D#5:1 E5:3 r:1 C5:3 r:1 |
  E5:2 D#5:2 E5:2 F5:2 D5:2 C#5:2 D5:2 E5:2 | C5:2 B4:2 C5:2 D5:2 B4:4 r:4`);

function cave() {
  const song = new Song({ tempo: [[32, 116]], seed: 13, rooms: { hall: { seconds: 2.6, dark: 7500, before: 0.022 }, room: ROOMS.room } });
  const chords = chordsOf('Am,D#dim,Am,D#dim Am,F Am,D#dim,Am,D#dim Am,F Am,D#dim,Am,Dm Dm,A7,Dm,A7 Am,E,Am,Dm E7');
  // the deep ones are too heavy to follow every step
  const roots = chordsOf('Am Am,F Am Am,F Am,Dm Dm,A7 Am,Dm E7');
  const quick = chordsOf('Am Am,F Am,Dm,Dm,A7 Am,Dm,E7,E7');
  const last = later(chords, 4);
  // light on wet stone: up and down, never the same way
  const glitter = [0, 2, 4, 5, 3, 1, 4, 6, 2, 5, 3, 7, 4, 2, 5, 1].map((which, step) => [step, which, 2, step % 4 ? 0.6 : 0.95]);
  song.figure('extra', play.kalimba, chords, [0, 8], glitter, { lowest: 57, pan: 0.25 });
  song.figure('extra', play.glockenspiel, chords, [8, 16], glitter.filter(([step]) => step % 2 === 0), { lowest: 69, pan: -0.25, loud: 0.6 });
  song.figure('extra', play.kalimba, chords, [16, 20], glitter, { lowest: 57, pan: 0.25 });
  song.figure('extra', play.glockenspiel, quick, [20, 28], glitter.filter(([step]) => step % 2 === 0), { lowest: 69, pan: -0.25, loud: 0.5 });
  song.figure('extra', play.kalimba, last, [28, 32], glitter, { lowest: 57, pan: 0.25 });
  lead(song, AQUARIUM, 0, { width: 0.5, fade: 0.7, tremble: 1, up: 0 });
  lead(song, AQUARIUM, 8, { up: 12, width: 0.5, fade: 0.5, tremble: 1, loud: 0.85 });
  second(song, AQUARIUM, 8, { up: 0, fade: 0.5, width: 0.25, loud: 1 });
  second(song, barsOf(AQUARIUM, 0, 4), 16, { width: 0.125, fade: 0.7, tremble: 1 });
  for (const bar of [20, 24]) {
    lead(song, AQUARIUM_HOOK, bar, { up: 12, fade: 0.3 });
    second(song, AQUARIUM_HOOK, bar, { up: 0 });
  }
  lead(song, barsOf(AQUARIUM, 4, 8), 28, { up: 12, width: 0.25, ...SINGING });
  second(song, barsOf(AQUARIUM, 4, 8), 28, { up: 0, fade: 0.4 });
  arpeggios(song, chords, [8, 16], [3, 6, 11, 14], { loud: 0.8, width: 0.125 });
  arpeggios(song, quick, [20, 28], [0, 3, 6, 10, 13], { lowest: 60 });
  arpeggios(song, last, [28, 32], [0, 3, 6, 10, 13], { lowest: 60 });
  song.bass('bass', roots, [0, 8], [[0, 7], [8, 7, 0, 0.9]], { lowest: 33, growl: 0.12, loud: 0.8 });
  song.bass('bass', roots, [8, 16], [[0, 3.4], [6, 1.6, 12, 0.8], [8, 3.4], [14, 1.6, 12, 0.8]], { growl: 0.35 });
  song.bass('bass', roots, [16, 19], BASS.long, { growl: 0.12, loud: 0.8 });
  song.bass('bass', quick, [20, 28], BASS.octaves, { growl: 0.65 });
  song.bass('bass', later(roots, 4), [28, 32], BASS.octaves, { growl: 0.65 });
  floor(song, roots, [8, 16], { loud: 0.6 });
  floor(song, quick, [20, 28]);
  floor(song, later(roots, 4), [28, 32]);
  wash(song, chords, [0, 8], [500, 900]);
  wash(song, chords, [8, 16], [900, 1300]);
  wash(song, chords, [16, 20], [700, 2800]);
  wash(song, quick, [20, 28], [2300, 1500]);
  wash(song, last, [28, 32], [2300, 1400]);
  song.drums('kick', { chipkick: 'X.....x...x.....' }, [4, 8], { loud: 0.7 });
  song.drums('kick', { chipkick: 'X...X...X...X...' }, [8, 16], { loud: 0.85 });
  song.drums('snare', { snap: '....X.......X...' }, [4, 8]);
  song.drums('snare', { chipsnare: '....X.......X...' }, [8, 16]);
  song.drums('hat', { chiphat: '..x...x...x...xo' }, [8, 18]);
  // drops from the ceiling
  song.drums('sticks', { clave: '......x.......................o.' }, [0, 20], { pan: 0.6 });
  dance(song, [20, 32]);
  drop(song, 20);
  fall(song, 28, 0.6);
  return song.finish(levels(song, { extra: { db: -26, echo: 0.35, hall: 0.45 }, lead: { echo: 0.3, hall: 0.3 }, second: { hall: 0.3 }, sticks: { db: -36, hall: 0.8, echo: 0.5 } }));
}

// --- 10 Castle at night: Danse macabre, Camille Saint-Saëns, 1874 ----------------------------------------------------------------------------

/** Death plays the violin, and the skeletons waltz. The last note of each part already belongs to the next one. The seventh bar and the eighth are not his. */
const MACABRE = tune(`
  G5:5 r:1 G5:2 F5:5 r:1 F5:2 | E5:5 r:1 E5:2 D#5:5 r:1 D#5:2 | D5:3 E5:3 G5:2 F#5:3 E5:3 D5:2 | E5:5 r:1 E5:2 F#5:4 r:2 D5:2 |
  G5:5 r:1 G5:2 F5:5 r:1 F5:2 | E5:5 r:1 E5:2 D#5:5 r:1 D#5:2 | D5:3 C5:3 A#4:2 C5:3 A#4:3 A4:2 | A4:3 F#4:3 A4:2 G4:4 r:2 D5:2`);
const MACABRE_HOOK = tune(`
  G5:2 r:1 G5:1 r:2 G5:2 F5:2 r:1 F5:1 r:2 F5:2 | E5:2 r:1 E5:1 r:2 E5:2 D#5:2 r:1 D#5:1 r:2 D#5:2 |
  D5:2 E5:1 G5:2 F#5:1 E5:1 D5:1 E5:2 F#5:1 G5:2 A5:1 A#5:1 A5:1 | G5:2 F#5:1 E5:2 D#5:1 D5:2 F#5:4 r:2 D5:2`);

function castle() {
  const song = new Song({ tempo: [[32, 134]], seed: 14 });
  const chords = chordsOf('Gm,A# C,D# Gm,D7 A7,D7 Gm,A# C,D# Gm,Cm D7,Gm');
  const quick = chordsOf('Gm,A# C,D# Gm,A#,C,Gm C,D7,D7,D7');
  // midnight
  for (let stroke = 0; stroke < 12; stroke++) play.knell(song.track('bell'), { note: noteOf('D4'), at: song.time(stroke * 4), loud: stroke % 4 ? 0.8 : 1, pan: -0.2 });
  // and he tunes his fiddle, but one string is wrong
  const fiddle = 'D#5:3 r:1 D#5:3 r:1 D#5:1 r:1 D#5:1 r:1 D#5:2 r:2';
  lead(song, tune(`r:16 | r:16 | ${fiddle} | D#5:2 r:2 D#5:2 r:2 D#5:4 r:2 D5:2`), 0, { fade: 0.2 });
  second(song, tune(`r:16 | r:16 | ${fiddle} | D#5:2 r:2 D#5:2 r:2 D#5:4 r:4`), 0, { up: -6, width: 0.25, fade: 0.2, loud: 1 });
  lead(song, MACABRE, 4, { fade: 0.35 });
  second(song, MACABRE, 4, { up: -12 });
  // the bones alone
  song.line('bones', play.marimba, barsOf(MACABRE, 0, 4), { bar: 12, up: 12, hard: 1 });
  song.line('bones', play.marimba, barsOf(MACABRE, 0, 4), { bar: 12, hard: 0.9 });
  for (const bar of [16, 20]) {
    lead(song, MACABRE_HOOK, bar, { fade: 0.3 });
    second(song, MACABRE_HOOK, bar, { up: -12 });
    song.line('bones', play.marimba, MACABRE_HOOK, { bar, up: 12, hard: 1 });
  }
  lead(song, MACABRE, 24, { up: 0, fade: 0.4, tremble: 1 });
  second(song, MACABRE, 24, { up: 12, width: 0.125, loud: 0.7 });
  // they rattle in the pauses
  const rattle = tune('r:3 D6:1 G5:1 A#5:1 D6:1 r:4 C6:1 F5:1 A#5:1 C6:1 r:1 | r:3 C6:1 E5:1 G5:1 C6:1 r:4 A#5:1 D#5:1 G5:1 A#5:1 r:1 | r:16 | r:16');
  song.line('bones', play.marimba, rattle, { bar: 24, up: 12, hard: 1, loud: 0.8 });
  song.line('bones', play.marimba, rattle, { bar: 28, up: 12, hard: 1, loud: 0.8 });
  arpeggios(song, chords, [4, 12], OFF, { loud: 0.85, lowest: 62 });
  arpeggios(song, chords, [12, 16], EIGHTHS, { loud: 0.45, width: 0.5, lowest: 62 });
  arpeggios(song, quick, [16, 24], [2, 3, 6, 10, 11, 14], { lowest: 62 });
  arpeggios(song, chords, [24, 32], EIGHTHS, { loud: 0.9, lowest: 62 });
  song.bass('bass', chords, [4, 12], [[0, 3], [4, 1.6, 12, 0.8], [6, 1.4], [8, 3], [12, 1.6, 12, 0.8], [14, 1.4]], { growl: 0.4 });
  song.bass('bass', chords, [12, 15], [[0, 7], [8, 7]], { growl: 0.15, loud: 0.8 });
  song.bass('bass', quick, [16, 24], BASS.gallop, { growl: 0.7 });
  song.bass('bass', chords, [24, 32], BASS.octaves, { growl: 0.7 });
  floor(song, chords, [4, 12], { loud: 0.6 });
  floor(song, quick, [16, 24]);
  floor(song, chords, [24, 32]);
  wash(song, chordsOf('Gm Gm D#dim D#dim'), [0, 4], [250, 700], { lowest: 43, loud: 0.8 });
  wash(song, chords, [4, 12], [800, 1200], { lowest: 50 });
  wash(song, chords, [12, 16], [500, 2600], { lowest: 50 });
  wash(song, quick, [16, 24], [2300, 1500], { lowest: 50 });
  wash(song, chords, [24, 32], [2500, 1500], { lowest: 50 });
  song.drums('kick', { chipkick: 'X...X...X...X...' }, [4, 12], { loud: 0.85 });
  song.drums('snare', { chipsnare: '....X.......X...' }, [4, 12]);
  song.drums('hat', { chiphat: 'x.X.x.X.x.X.x.Xo' }, [2, 14]);
  song.drums('sticks', { block: '..x..x....x..x..', low: 'x.......x.......' }, [4, 16], { pan: 0.4 });
  song.drums('sticks', { block: 'x.xx.x..x.xx.x..' }, [16, 32], { pan: 0.4 });
  dance(song, [16, 32]);
  drop(song, 16);
  fall(song, 4, 0.5);
  fall(song, 24, 0.6);
  return song.finish(levels(song, { bell: { db: -25, hall: 0.5 }, bones: { db: -24.5, room: 0.4, hall: 0.2 } }));
}

export const SONGS = { meadow, island, garden, desert, lake, autumn, volcano, snow, cave, castle };
export { RATE };
