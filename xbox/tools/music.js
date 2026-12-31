/**
 * The music of the Xbox: who plays which notes, how fast, and how loud. The notes are in scores.js here and in
 * ../../megadrive/tools/score.js, and the players are in band.js.
 *
 * All of the notes are free: Grieg, Bach, Vivaldi, Beethoven and Dvořák have been dead for long enough, and Slither belongs to this
 * game. It is the band that makes them sound like one tower.
 */

import { REST, read, SECTIONS } from '../../megadrive/tools/score.js';
import * as band from './band.js';
import { SCORES } from './scores.js';

const { Mix } = band;

// --- Time

/**
 * A tune as a row of parts: [{ name, bpm, look, harmony }]. `harmony` are other chords than those in the score, `swing` is how
 * late every second sixteenth comes, and `steps` is how many of the score's steps make a beat.
 */
class Song {
  constructor(parts, { key = 0, swing = 0, steps = 4 } = {}) {
    this.key = key;
    this.swing = swing;
    this.beatSteps = steps;
    let from = 0;
    this.parts = parts.map((part) => {
      const section = SCORES[part.name] ?? SECTIONS[part.name];
      const score = read(part.name, { ...section, chords: part.harmony ?? section.chords });
      const step = 60 / part.bpm / steps;
      const now = { ...score, ...part, from, step, length: score.bars * score.meter };
      from += now.length * step;
      return now;
    });
    this.seconds = from;
    this.shake = 1;
  }

  /** When a sixteenth of a part comes. */
  time(part, count) {
    return part.from + (count + (count % 2 === 1 ? this.swing : 0)) * part.step;
  }

  /** Calls `play` for each note between two bars. The first ones in a bar are a little louder, as people do it. */
  each(part, notes, play, { bars = [0, part.bars], up = 0 } = {}) {
    if (!notes) return;
    const beat = this.beatSteps;
    let count = 0;
    notes.forEach(([note, steps], i) => {
      const bar = count / part.meter;
      if (note !== REST && bar >= bars[0] && bar < bars[1]) {
        const at = this.time(part, count);
        const accent = count % part.meter === 0 ? 1 : count % (beat * 2) === 0 ? 0.93 : count % beat === 0 ? 0.87 : 0.76;
        this.shake = (this.shake * 16807) % 2147483647;
        play({
          note: note + this.key + up,
          at: Math.max(0, at + (this.shake / 2147483647 - 0.5) * 0.005),
          length: this.time(part, count + steps) - at,
          steps,
          accent,
          count,
          bar,
          i,
        });
      }
      count += steps;
    });
  }

  /** The chords, two in each bar, with the same ones after each other put together. */
  chords(part, play, { bars = [0, part.bars] } = {}) {
    const half = part.meter / 2;
    const row = part.chords.flat();
    for (let i = bars[0] * 2; i < bars[1] * 2; ) {
      let until = i + 1;
      while (until < bars[1] * 2 && row[until].root === row[i].root && row[until].kind === row[i].kind) until++;
      const { root, kind } = row[i];
      if (kind !== '-') {
        const at = this.time(part, i * half);
        play({ root: root + this.key, third: kind === '' ? 4 : 3, fifth: kind === 'o' ? 6 : 7, at, length: this.time(part, until * half) - at, from: i * half, steps: (until - i) * half });
      }
      i = until;
    }
  }

  /**
   * Drums as rows of sixteenths, one or more bars that come again and again: X is a loud hit, x one, o a soft one. The first
   * bar of `bars` is where the row begins. `grid` is how many of these fit into a bar, if not as many as the score has.
   */
  beat(track, part, rows, { bars = [0, part.bars], loud = 1, grow, grid = part.meter } = {}) {
    for (const [what, row] of Object.entries(rows)) {
      const steps = row.replaceAll(' ', '');
      const [from, until] = bars.map((bar) => bar * grid);
      for (let count = from; count < until; count++) {
        const hit = steps[(count - from) % steps.length];
        const strength = { X: 1, x: 0.72, o: 0.34 }[hit];
        if (!strength) continue;
        const more = grow ? grow[0] + ((grow[1] - grow[0]) * (count - from)) / (until - from) : 1;
        const at = this.time(part, (count * part.meter) / grid);
        band.drum(track, what, at, strength * loud * more * LOUD[what]);
        if (what === 'kick' || what === 'beater') this.kicks.push(at);
      }
    }
  }
  kicks = [];
}

const LOUD = { kick: 1, snare: 0.8, rim: 0.55, hat: 0.3, open: 0.26, ride: 0.3, crash: 0.42, tom: 0.75, low: 0.85, boom: 1, anvil: 0.3, beater: 0.95, crack: 0.95, china: 0.36, cup: 0.4 };

/** The octave that a chord is played in: the first one with its root at or above `lowest`. */
const above = (root, lowest) => lowest + ((((root - lowest) % 12) + 12) % 12);
const BASS = 19; // G1, 49 Hz
const GUITAR = 26; // D2

/** The notes of a chord, close together, around `middle`. */
const triad = ({ root, third, fifth }, middle) => [0, third, fifth].map((step) => above(root + step, middle - 5)).sort((a, b) => a - b);

// How the instruments are played most of the time
const marcato = { attack: 0.012, release: 0.07, accent: 1.3, vibrato: 0.3 };
const legato = { attack: 0.07, release: 0.16, accent: 0.3 };

/** Chords of the electric guitar: the root, its fifth and its octave, or other `steps`. Twice, once on each side. */
function power(track, { note, at, length, loud, muted = false, single = false, steps = single ? [0] : [0, 7, 12] }) {
  for (const pan of [-0.95, 0.95]) {
    for (const step of steps) {
      band.electric(track, { note: note + step, at: at + (pan > 0 ? 0.006 : 0) + step * 0.0004, length, loud: loud * (step ? 0.7 : 1), pan, muted });
    }
  }
}

/** The same with four guitars, two on each side. Every one of them has an amplifier of its own, or they turn to mud: `tracks` are two. */
const wall = (tracks, how) => tracks.forEach((track, i) => power(track, { ...how, at: how.at + i * 0.008 }));

/**
 * A riff as a row of sixteenths, like those of the drums: X rings until the next stroke, and for x the hand lies on the strings. The
 * guitars and the bass play the note that the bass has in the score, or the root of the chord when it has none. `low` is the row for
 * the bass if it plays something else, `single` leaves out the fifths, and `grid` is as for the drums.
 */
function riff(song, part, { guitars, deep, grit }, row, { bars = [0, part.bars], low = row, single = false, lowest = 19, loud = 1, grid = part.meter } = {}) {
  const [strokes, picks] = [row, low].map((text) => text.replaceAll(' ', ''));
  const scale = part.meter / grid;
  const roots = [];
  for (const [note, steps] of part.bass ?? []) for (let i = 0; i < steps; i++) roots.push(note === REST ? null : note + song.key);
  for (let i = bars[0] * grid; i < bars[1] * grid; i++) {
    const chord = part.chords.flat()[Math.floor((i * scale) / (part.meter / 2))];
    const root = roots[i * scale] ?? (chord.kind === '-' ? null : chord.root + song.key);
    if (root === null) continue;
    const at = song.time(part, i * scale);
    const beat = (i * scale) % song.beatSteps === 0;
    const place = i - bars[0] * grid;
    const until = (text) => Math.min(8, Math.max(1, (text.slice((place % text.length) + 1) + 'X').search(/[Xx]/) + 1));
    const [stroke, picked] = [strokes[place % strokes.length], picks[place % picks.length]];
    const length = part.step * scale;
    if (stroke !== '.') {
      const open = stroke === 'X';
      wall(guitars, { note: above(root, lowest), at, length: length * (open ? until(strokes) * 0.96 : 0.86), loud: loud * (open ? 1 : beat ? 0.92 : 0.78), muted: !open, steps: single ? [0] : open ? [0, 7, 12] : [0, 7] });
    }
    if (picked !== '.') {
      const how = { note: above(root, lowest), at, length: length * (picked === 'X' ? until(picks) * 0.94 : 0.9), loud: loud * (picked === 'X' ? 1 : 0.85) };
      band.bass(deep, { ...how, growl: 0.4 });
      band.electric(grit, { ...how, note: how.note + (how.note < 24 ? 12 : 0), muted: picked === 'x' });
    }
  }
}

const MINOR = [0, 2, 3, 5, 7, 8, 10];
/** So many steps up or down the minor scale of `tonic`, for the second of two guitars. Its seventh note is higher on the dominant. */
function along(note, steps, tonic, dominant = false) {
  const scale = dominant ? [...MINOR.slice(0, 6), 11] : MINOR;
  const far = (((note - tonic) % 12) + 12) % 12;
  const target = scale.findLastIndex((step) => step <= far) + steps;
  const octave = Math.floor(target / 7);
  return note - far + scale[target - octave * 7] + octave * 12;
}
const onDominant = (song, part, count, tonic) => {
  const { root, kind } = part.chords.flat()[Math.floor(count / (part.meter / 2))];
  return kind === '' && (root + song.key - tonic + 120) % 12 === 7;
};

/** A guitar that has the tune. Long notes sing. */
const solo = (track, { up = 0, loud = 1, pan = 0, sing = 0.55, turn = (note) => note } = {}) => (n) =>
  band.electric(track, { note: turn(n.note, n) + up, at: n.at, length: n.length * (n.steps > 2 ? 1 : 0.94), loud: n.accent * loud, pan, sing: n.length > 0.24 ? sing : 0, slide: n.length > 0.4 ? 1 : 0, stop: 0.035 });

/** The amplifiers of the four guitars and of the bass */
function plugIn([left, right], grit) {
  band.stack(left, { drive: 14 });
  band.stack(right, { drive: 11, dark: 4300, tight: 175, scoop: 0.3 });
  band.stack(grit, { drive: 5, dark: 2900, scoop: 0.2, tight: 70 });
}
const LEAD = { drive: 6, dark: 4600, scoop: 0, tight: 220 };

// --- The tunes ------------------------------------------------------------------------------------------------------------

/**
 * In the Hall of the Mountain King, Edvard Grieg, 1875. It creeps, and then there is no way to stop it.
 *
 * The chords go with the tune. When one chord stays below all of it, the notes that slip down by a semitone sound as if they
 * came from much further away than Norway. So do plucked strings, bells and gongs: here it is bows, bassoons and horns at first, and
 * a guitar with the hand on its strings that creeps along with them. Then the trolls plug in.
 */
function king() {
  const lower = 'Am B,A# Am C Am B,A# Am C';
  const upper = 'E G#,E E G#,E E G#,E E G#,E';
  const song = new Song(
    [
      { name: 'creep', bpm: 110, look: 'dark', harmony: lower },
      { name: 'higher', bpm: 115, look: 'near', harmony: upper },
      { name: 'creep', bpm: 121, look: 'beat', harmony: lower },
      { name: 'higher', bpm: 128, look: 'beat', harmony: upper },
      { name: 'wild', bpm: 136, look: 'full', harmony: lower },
      { name: 'higher', bpm: 145, look: 'climb', harmony: upper },
      { name: 'wild', bpm: 155, look: 'mad', harmony: lower },
      { name: 'strokes', bpm: 162, look: 'end' },
    ],
    { key: -2 },
  );
  const mix = new Mix(song.seconds, { hall: { seconds: 1.7, dark: 4600, before: 0.016 }, room: { seconds: 0.45, dark: 7000, size: 0.42, before: 0.004 } });
  const [reeds, low, high, horns, kit, far, deep, grit, left, right, lead, second] = [1, 2, 3, 4, 6, 7, 8, 9, 10, 72, 73, 74].map((seed) => mix.track(seed));
  const below = { guitars: [left, right], deep, grit };
  // short, with the bow thrown at the string
  const spiccato = { attack: 0.008, release: 0.05, accent: 1.1, vibrato: 0 };

  for (const part of song.parts) {
    const { look, bars, meter, name } = part;
    const quiet = look === 'dark' || look === 'near';
    const full = look === 'full' || look === 'mad' || look === 'end';
    const chug = (row, how) => riff(song, part, below, row, how);
    const drums = (rows, how) => song.beat(kit, part, rows, how);
    const bow = (track, up, more, how = marcato) => ({ note, at, length, steps, accent }) => band.strings(track, { note: note + up, at, length: how === spiccato ? Math.min(length * 0.5, 0.17) : length * (steps > 2 ? 0.85 : 0.62), loud: accent * more, ...how });
    // the tune with a pick that goes up and down as fast as it can
    const tremble = (track, up, pan, loud) => (n) => {
      for (let i = 0; i < n.steps; i++) band.electric(track, { note: n.note + up, at: n.at + (i * n.length) / n.steps, length: (n.length / n.steps) * 0.95, loud: n.accent * loud * (i % 2 ? 0.8 : 1), pan, stop: 0.035 });
    };
    const mute = (track, up, pan, loud) => ({ note, at, length, accent }) => band.electric(track, { note: note + up, at, length: Math.min(length * 0.7, 0.2), loud: accent * loud, pan, muted: true });

    if (!full) {
      song.each(part, part.melody, ({ note, at, length, accent }) => band.reed(reeds, { note: note - 12, at, length: Math.min(length * 0.6, 0.24), loud: accent, pan: -0.2 }));
      song.each(part, part.melody, bow(low, -12, 1, quiet ? spiccato : marcato));
    }
    if (quiet) {
      song.each(part, part.melody, mute(second, -12, -0.4, 0.9), { bars: look === 'dark' ? [4, 8] : [0, 8] });
      if (look === 'near') song.each(part, part.melody, mute(lead, 0, 0.4, 0.9));
    } else if (look === 'beat') {
      song.each(part, part.melody, solo(second, { up: -12, pan: -0.4 }));
      if (name === 'higher') song.each(part, part.melody, solo(lead, { pan: 0.4 }));
    } else if (look === 'climb') {
      song.each(part, part.melody, tremble(second, -12, -0.4, 1));
      song.each(part, part.melody, tremble(lead, 0, 0.4, 1), { bars: [2, 8] });
      song.each(part, part.melody, bow(high, 12, 1), { bars: [4, 8] });
    } else {
      const how = look === 'mad' ? tremble : (track, up, pan, loud) => solo(track, { up, pan, loud });
      song.each(part, part.melody, how(lead, look === 'full' ? -12 : 0, 0.35, 1.1));
      song.each(part, part.second, how(second, 0, -0.35, 1));
      song.each(part, part.melody, bow(high, 0, 1));
      song.each(part, part.melody, bow(low, -12, 1));
    }

    // below it one, two, one, two, as in a dance: the bass on the beat, and the horns after it
    song.chords(part, (chord) => {
      const root = above(chord.root, BASS);
      if (look === 'end') return;
      for (let i = 0; i < chord.steps; i++) {
        const place = (chord.from + i) % 16;
        const at = song.time(part, chord.from + i);
        if (quiet && place % 8 === 0) band.bass(deep, { note: root + (place === 8 && i ? chord.fifth : 0), at, length: part.step * 2.4, loud: 0.9, punch: 0.6 });
        if (place % 8 === 4 && !full) for (const note of triad(chord, 45)) band.brass(horns, { note, at, length: part.step * 1.5, loud: look === 'dark' ? 0.75 : 1, soft: true });
      }
      if (full) for (const note of triad(chord, 47)) band.brass(horns, { note, at: chord.at, length: chord.length * 0.92, loud: 1, soft: true });
      if (!quiet) for (const note of triad(chord, 50)) band.choir(far, { note, at: chord.at, length: chord.length, loud: 0.8, attack: 0.1, mouth: full ? 'ah' : 'oh' });
    });

    if (look === 'dark') {
      drums({ kick: 'x.......o.......', hat: '....o.......o...' }, { bars: [0, 4], loud: 0.7 });
      drums({ kick: 'x.......x.......', rim: '....o.......o...', hat: 'o.o.x.o.o.o.x.oo' }, { bars: [4, 8], loud: 0.8 });
    } else if (look === 'near') {
      drums({ beater: 'X.......x.......', rim: '....x.......x..o', hat: 'x.o.x.o.x.o.x.oo' }, { bars: [0, 7], loud: 0.8 });
      drums({ beater: 'X.......X...X.X.', tom: '..x.x.x.........', low: '..........x.x.x.', crack: '........x.x.xxXX' }, { bars: [7, 8] });
    } else if (look === 'beat') {
      chug(name === 'creep' ? 'x...x...x...x.xx' : 'X..xx...X..xx.xx', { bars: [0, 7], low: 'X..xx.x.X..xx.xx' });
      chug('X.x.X.x.X.X.....', { bars: [7, 8] });
      drums({ crash: 'X' + '.'.repeat(63) }, { loud: 0.8 });
      drums({ beater: 'X..x..x.X..xx...', crack: '....X.......X...', hat: 'x.x.x.x.x.x.x.x.', open: '................ ..............x.' }, { bars: [0, 7] });
      drums({ beater: 'X.x.X.x.X.X.....', crack: '....X...x.xxXXXX', tom: '...........xx...' }, { bars: [7, 8] });
    } else if (look === 'full' || look === 'mad') {
      const mad = look === 'mad';
      chug(mad ? 'xxxxxxxxxxxxxxxx' : 'X.xxx.xxX.xxx.xx', { bars: [0, 7], single: mad });
      chug('X.xxX.xxX.X.X.X.', { bars: [7, 8] });
      drums({ crash: 'X' + '.'.repeat(31) });
      if (mad) drums({ beater: 'xxxxxxxxxxxxxxxx', crack: '..X...X...X...X. ....X.......X...', cup: 'x...x...x...x...' }, { bars: [0, 7] });
      else drums({ beater: 'X.xxX.xxX.xxX.xx', crack: '....X.......X...', hat: 'x.x.x.x.x.x.x.x.', china: '................ ............x...' }, { bars: [0, 7] });
      drums({ beater: 'X.xxX.xxX.X.X.X.', crack: '....X...xxxxXXXX', tom: '......xx........' }, { bars: [7, 8] });
    } else if (look === 'climb') {
      chug('X...............', { bars: [0, 4], low: 'x.x.x.x.x.x.x.x.' });
      chug('X.......X.......', { bars: [4, 6], low: 'x.x.x.x.x.x.x.x.' });
      chug('X...X...X...X...', { bars: [6, 7], low: 'xxxxxxxxxxxxxxxx' });
      chug('X.X.X.X.XXXX....', { bars: [7, 8] });
      drums({ beater: 'X.......X.......', low: '....x.x.....x.xx', tom: '..............x.', crash: 'X...............' }, { bars: [0, 4] });
      drums({ beater: 'X.x.X.x.X.x.X.x.' }, { bars: [4, 6] });
      drums({ beater: 'xxxxxxxxxxxxxxxx' }, { bars: [6, 7] });
      drums({ beater: 'X.X.X.X.XXXX....' }, { bars: [7, 8] });
      drums({ crack: 'xoxoxoxoxoxoxoxo' }, { bars: [4, 8], grow: [0.15, 1.1] });
      band.rise(far, { at: song.time(part, bars * meter), length: bars * 0.5 * meter * part.step, loud: 1.2 });
    } else {
      song.each(part, part.bass, ({ note, at, length }) => {
        wall(below.guitars, { note: above(note, 19), at, length: length * 0.9, loud: 1.1 });
        band.bass(deep, { note: above(note, 19), at, length: length * 0.85, loud: 1, growl: 0.4 });
        band.electric(grit, { note: above(note, 24), at, length: length * 0.85, loud: 1 });
        band.brass(horns, { note: note + 12, at, length: length * 0.75, loud: 1.2 });
      });
      drums({ beater: 'X.......X...X...', crash: 'X...............', china: '........X...X...', crack: 'xoxox.x.X...X...' }, { bars: [0, 2] });
      drums({ beater: 'XxxxXxxxXxxxXxxx', crack: 'xoxoxoxoxxxxXXXX' }, { bars: [2, 3], grow: [0.6, 1.1] });
      drums({ beater: 'X.......X.......', crash: 'X...............', china: '........X.......', boom: 'X...............', crack: 'X.......X.......', low: '............xxXX' }, { bars: [3, 4] });
    }
  }
  plugIn(below.guitars, grit);
  band.stack(lead, LEAD);
  band.stack(second, { ...LEAD, dark: 4200, tight: 150 });
  mix.kicks = song.kicks;
  mix.add(kit, { db: -15.5, room: 0.22, hall: 0.04 });
  mix.add(deep, { db: -30, duck: 0.5 });
  mix.add(grit, { db: -26, duck: 0.3 });
  mix.add(reeds, { db: -22, hall: 0.24 });
  mix.add(low, { db: -23, hall: 0.22 });
  mix.add(high, { db: -24, hall: 0.3 });
  mix.add(horns, { db: -28, hall: 0.3 });
  mix.add(left, { db: -22, room: 0.1, duck: 0.15 });
  mix.add(right, { db: -23, room: 0.1, duck: 0.15 });
  mix.add(lead, { db: -19, room: 0.1, hall: 0.12 });
  mix.add(second, { db: -19.5, room: 0.1, hall: 0.12 });
  mix.add(far, { db: -33, hall: 0.35, duck: 0.3 });
  return mix.finish({ db: -17 });
}

/** The snake's own tune. It is slow, it is heavy, and it does not go straight. */
function slither() {
  const bpm = 112;
  const song = new Song(
    [
      { name: 'slither', bpm, look: 'alone' },
      { name: 'wheel', bpm, look: 'strings' },
      { name: 'slither', bpm, look: 'band' },
      { name: 'stairs', bpm, look: 'choir' },
      { name: 'wheel', bpm, look: 'band' },
      { name: 'coil', bpm, look: 'band' },
    ],
    { key: -3, swing: 0.12 },
  );
  const mix = new Mix(song.seconds, { hall: { seconds: 2.2, dark: 3900, before: 0.022 }, room: { seconds: 0.5, dark: 6800, size: 0.45, before: 0.005 }, echo: { seconds: (60 / bpm) * 0.75, again: 0.4, dark: 2500 } });
  const [clean, low, high, voices, kit, far, deep, grit, left, right, lead, second] = [11, 12, 13, 15, 16, 17, 18, 19, 79, 80, 81, 82].map((seed) => mix.track(seed));
  const below = { guitars: [left, right], deep, grit };

  for (const part of song.parts) {
    const { look, name, bars } = part;
    const all = look === 'band';
    const last = bars - 1;
    const chug = (row, how) => riff(song, part, below, row, { lowest: 18, ...how });
    const drums = (rows, how) => song.beat(kit, part, rows, how);
    // the tune is the riff: everybody who has thick strings crawls along with it
    const crawl = (how) => song.each(part, part.melody, ({ note, at, length, steps, accent }) => {
      const root = note - 24 < 18 ? note - 12 : note - 24;
      wall(below.guitars, { note: root, at, length: length * (steps > 2 ? 0.97 : 0.88), loud: accent * 1.1, muted: steps < 2, steps: steps < 2 ? [0] : [0, 7] });
      band.bass(deep, { note: root < 26 ? root : root - 12, at, length: length * 0.92, loud: accent, growl: 0.6 });
      band.electric(grit, { note: root < 26 ? root + 12 : root, at, length: length * 0.92, loud: accent });
    }, how);
    const cello = (more, up = -12) => song.each(part, part.second, ({ note, at, length, accent }) => band.strings(low, { note: note + up, at, length, loud: accent * more, pan: -0.2, ...legato }));

    if (name === 'slither') {
      cello(0.9, all ? 0 : -12);
      if (all) {
        crawl();
        song.each(part, part.melody, solo(lead, { pan: 0.3, up: 12 }));
        song.each(part, part.melody, ({ note, at, length, steps, accent }) => band.strings(high, { note: note + 12, at, length: length * 0.92, loud: accent, ...(steps < 3 ? marcato : legato) }));
      } else {
        // first only a guitar without the dirt, and then the ceiling comes down
        song.each(part, part.melody, ({ note, at, length, accent }) => {
          band.electric(clean, { note, at, length: length + 0.12, loud: accent, pan: -0.2 });
          band.electric(clean, { note: note + 12, at: at + 0.008, length: length + 0.05, loud: accent * 0.35, pan: 0.3 });
        }, { bars: [0, 4] });
        crawl({ bars: [4, bars] });
        song.each(part, part.melody, solo(lead, { pan: 0.3 }), { bars: [4, bars] });
      }
    } else if (name === 'wheel') {
      song.each(part, part.melody, solo(lead, { pan: 0.35, loud: 1.4, sing: 0.65 }));
      song.each(part, part.second, solo(second, { pan: -0.35, loud: 0.8, sing: 0.6 }));
      if (all) song.each(part, part.melody, ({ note, at, length, accent }) => band.strings(high, { note, at, length, loud: accent, ...legato }));
      chug(all ? 'X.xxx.xxX.xxx.xx' : 'X..xx.X...x.x.xx', { bars: [0, last], loud: all ? 1 : 0.8 });
      chug('X..x..x.X.x.X.X.', { bars: [last, bars] });
    } else if (name === 'stairs') {
      song.each(part, part.melody, ({ note, at, length, accent }) => band.choir(voices, { note, at, length, loud: accent * 1.3, mouth: 'ah', attack: 0.08 }));
      song.each(part, part.melody, solo(lead, { pan: 0.25, sing: 0.7 }));
      song.each(part, part.melody, solo(second, { pan: -0.25, turn: (note, { count }) => along(note, -2, 9 + song.key, onDominant(song, part, count, 9 + song.key)), sing: 0.6 }));
      // very slow and very heavy
      chug('X..x..xxX..x.xxx', { bars: [0, last] });
      chug('X...X...X.X.X.X.', { bars: [last, bars] });
    } else {
      crawl({ bars: [0, 4] });
      chug('X.xxx.xxX.xxx.xx', { bars: [4, last] });
      chug('X.X.X.X.X.......', { bars: [last, bars] });
      song.each(part, part.melody, solo(lead, { pan: 0.35, up: 12 }));
      song.each(part, part.melody, solo(second, { pan: -0.35 }), { bars: [4, bars] });
      song.each(part, part.melody, ({ note, at, length, steps, accent }) => band.strings(high, { note: note + 12, at, length: length * 0.85, loud: accent, ...(steps < 3 ? marcato : legato) }));
      cello(0.9);
    }
    song.chords(part, (chord) => {
      if (look === 'alone' && chord.from < 64) band.bass(deep, { note: above(chord.root, BASS), at: chord.at, length: chord.length * 0.95, loud: 0.8, growl: 0.9 });
      if (look === 'alone') for (const note of triad(chord, 48)) band.pad(far, { note, at: chord.at, length: chord.length, loud: 0.8 });
      if (all) for (const note of triad(chord, 50)) band.choir(voices, { note, at: chord.at, length: chord.length, loud: 0.6, mouth: name === 'coil' ? 'ah' : 'oh' });
    });

    const groove = { beater: 'X..x..x.x.X...xx X..x..x.x.Xx..xx', crack: '....X..o....X..o', hat: 'x.x.x.x.x.x.x.x.', open: '................ ..............x.' };
    const half = { beater: 'X..x..xxX..x.xxx', crack: '........X.......', china: 'x...x...x...x...' };
    const double = { beater: 'X.xxxxxxX.xxxxxx', crack: '....X.......X...', cup: 'x...x...x...x...' };
    if (look === 'alone') {
      drums({ boom: 'X' + '.'.repeat(63), rim: '....x.......x...', hat: '..o...o...o...oo' }, { bars: [0, 3], loud: 0.8 });
      drums({ beater: 'x.......x.x.x.x.', crack: '........x.x.XXXX', low: '....x.x.........' }, { bars: [3, 4] });
      drums({ crash: 'X' + '.'.repeat(63), beater: 'X.x...X.X.x...X.', crack: '........X.......', hat: 'x...x...x...x...' }, { bars: [4, last] });
    } else {
      drums({ crash: 'X' + '.'.repeat(63) });
      drums(look === 'choir' ? half : name === 'coil' || (all && name === 'wheel') ? double : groove, { bars: [0, last] });
    }
    if (name === 'coil') drums({ beater: 'X.X.X.X.X.......', crack: '....X...X.......', china: 'X.......X.......', low: '..........x.x.xx' }, { bars: [last, bars] });
    else drums({ beater: 'X..x..x.X.x.X.X.', crack: '....X...x.xxXXXX', tom: '.........x......' }, { bars: [last, bars] });
  }
  plugIn(below.guitars, grit);
  band.stack(lead, LEAD);
  band.stack(second, { ...LEAD, dark: 4200 });
  band.amplifier(clean, { drive: 0.9, dark: 3800 });
  mix.kicks = song.kicks;
  mix.add(kit, { db: -15.5, room: 0.26, hall: 0.05 });
  mix.add(deep, { db: -29.5, duck: 0.45 });
  mix.add(grit, { db: -26, duck: 0.3 });
  mix.add(clean, { db: -21, hall: 0.2, echo: 0.35 });
  mix.add(low, { db: -27, hall: 0.3 });
  mix.add(high, { db: -25, hall: 0.34 });
  mix.add(left, { db: -20, room: 0.12, duck: 0.15 });
  mix.add(right, { db: -21, room: 0.12, duck: 0.15 });
  mix.add(lead, { db: -19, hall: 0.22, echo: 0.14 });
  mix.add(second, { db: -20.5, hall: 0.2, echo: 0.1 });
  mix.add(voices, { db: -26, hall: 0.5, duck: 0.2 });
  mix.add(far, { db: -33, hall: 0.3, duck: 0.4 });
  return mix.finish({ db: -17 });
}

/**
 * The little fugue in G minor, Johann Sebastian Bach, before 1707. All 68 bars and all four voices. An organ has four voices, and
 * so have three lead guitars and a bass: each has an amplifier of its own, or nobody could follow them. The rest of the band runs along.
 */
function fugue() {
  const bpm = 122;
  const song = new Song(['subject', 'pursuit', 'descent', 'daylight', 'shadows', 'return'].map((name) => ({ name, bpm })), { key: -2 });
  const mix = new Mix(song.seconds, { hall: { seconds: 1.6, dark: 4700, before: 0.016 }, room: { seconds: 0.45, dark: 7000, size: 0.42, before: 0.004 }, echo: { seconds: (60 / bpm) * 0.75, again: 0.32 } });
  const [first, second, third, high, low, horns, kit, deep, grit, left, right] = [21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 71].map((seed) => mix.track(seed));
  const guitars = [left, right];

  for (const part of song.parts) {
    const { bars, name } = part;
    const last = bars - 1;
    const subject = name === 'subject';
    const heavy = name === 'descent' || name === 'shadows' || name === 'return';
    const bow = (track, more = 1, up = 0) => ({ note, at, length, steps, accent }) => band.strings(track, { note: note + up, at, length: steps > 2 ? length * 0.9 : length * 0.68, loud: accent * more, ...(steps > 3 ? { ...legato, attack: 0.03, accent: 0.7 } : marcato) });
    song.each(part, part.melody, solo(first, { pan: 0.4 }));
    song.each(part, part.second, solo(second, { pan: -0.4 }));
    song.each(part, part.third, solo(third, { pan: -0.1 }));
    if (!subject) song.each(part, part.melody, bow(high));
    if (name === 'return') song.each(part, part.melody, bow(high, 0.6, 12));
    song.each(part, part.third, bow(low));
    for (const voice of [part.bass, part.third]) song.each(part, voice, ({ note, at, length, steps, accent }) => steps >= 4 && heavy && band.brass(horns, { note: note + 12, at, length: length * 0.92, loud: accent }));

    // The fourth voice has everything that is deep: four guitars and the bass. On long notes they gallop
    song.each(part, part.bass, ({ note, at, length, steps, accent }) => {
      const root = above(note, 21);
      band.bass(deep, { note: root, at, length: length * 0.92, loud: accent, growl: 0.35 });
      band.electric(grit, { note: root + 12, at, length: length * 0.92, loud: accent });
      for (let i = 0; i < steps; i++) {
        if (steps >= 4 && i % 4 === 1) continue;
        const open = steps >= 4 ? i % 8 === 0 : steps === 2 && i === 0;
        if (steps === 2 && i) continue;
        wall(guitars, { note: root, at: at + i * part.step, length: part.step * (steps >= 4 ? (open ? 1.9 : 0.86) : steps * 0.92), loud: accent * (open ? 1 : 0.8), muted: !open, steps: steps < 2 ? [0] : [0, 7, 12] });
      }
    });
    const drums = (rows, how) => song.beat(kit, part, rows, how);
    const plain = { beater: 'X.xxx.xxX.xxx.xx', crack: '....X.......X...', hat: 'x.x.x.x.x.x.x.x.', open: '................ ..............x.' };
    const thrash = { beater: 'X.x.X.x.X.x.X.x.', crack: '..X...X...X...X.', cup: 'x...x...x...x...' };
    const double = { beater: 'XxxxXxxxXxxxXxxx', crack: '....X.......X...', cup: 'x...x...x...x...' };
    const blast = { beater: 'X.X.X.X.X.X.X.X.', crack: '.x.x.x.x.x.x.x.x', cup: 'x...x...x...x...' };
    const slow = { beater: 'X..xx.x.x..xxxxx', crack: '........X.......', china: 'x...x...x...x...' };
    const fill = [{ beater: 'X.xxX.xxX.x.X.x.', crack: '....X...xXx.....', tom: '...........xXX..', low: '..............XX' }, { beater: 'XxxxXxxxXxxxXxxx', crack: '....X...x.xxXXXX', tom: '......xx.x......' }];
    const row = {
      // one guitar alone, and somebody counts. Then the second one, and everybody falls in
      subject: () => {
        drums({ hat: 'x...x...x...x...' }, { bars: [0, 2], grow: [0.6, 1] });
        drums({ beater: 'x...x...x...x...', hat: 'x.x.x.x.x.x.x.x.' }, { bars: [2, 4], grow: [0.7, 1] });
        drums({ beater: 'X...X...X.X.X.X.', crack: '....x...xxxxXXXX', tom: '......xx........' }, { bars: [4, 5] });
        drums(plain, { bars: [5, last] });
      },
      pursuit: () => {
        drums(plain, { bars: [0, 5] });
        drums(thrash, { bars: [5, last] });
      },
      descent: () => {
        drums(slow, { bars: [0, 4] });
        drums(double, { bars: [4, last] });
      },
      daylight: () => {
        drums(plain, { bars: [0, 8] });
        drums(thrash, { bars: [8, last] });
      },
      shadows: () => {
        drums(double, { bars: [0, 4] });
        drums(slow, { bars: [4, last] });
      },
      return: () => {
        const half = Math.floor(bars / 2);
        drums(thrash, { bars: [0, half - 2] });
        drums(blast, { bars: [half - 2, half] });
        drums(double, { bars: [half, last] });
      },
    };
    row[name]();
    drums({ crash: 'X' + '.'.repeat(63) }, { bars: [subject ? 5 : 0, bars] });
    if (name === 'return') drums({ beater: 'X...............', crash: 'X...............', china: 'X...............', boom: 'X...............' }, { bars: [last, bars] });
    else drums(fill[heavy ? 1 : 0], { bars: [last, bars] });
    // chugging below the voices as long as the bass has nothing to do
    if (!subject || part.bass) {
      let count = 0;
      const next = [...(part.bass ?? [])];
      const silent = [];
      for (const [note, steps] of next) {
        if (note === REST) for (let i = 0; i < steps; i++) silent.push(count + i);
        count += steps;
      }
      for (const i of silent) {
        if ((subject && i < 80) || i % 4 === 1 || (name === 'return' && i >= last * 16)) continue;
        const at = song.time(part, i);
        const root = above((name === 'daylight' ? 0 : name === 'pursuit' && i >= 96 ? 4 : 9) + song.key, 19); // the note that the voices go around
        wall(guitars, { note: root, at, length: part.step * 0.86, loud: i % 4 ? 0.62 : 0.75, muted: true, steps: [0] });
        if (i % 2 === 0) band.bass(deep, { note: root, at, length: part.step * 1.7, loud: 0.7, growl: 0.3 });
      }
    }
  }
  band.stack(first, { drive: 5, dark: 4700, scoop: 0, tight: 200 });
  band.stack(second, { drive: 4.5, dark: 4300, scoop: 0, tight: 200 });
  band.stack(third, { drive: 4, dark: 3700, scoop: 0, tight: 150 });
  plugIn(guitars, grit);
  mix.kicks = song.kicks;
  mix.add(kit, { db: -16, room: 0.22, hall: 0.04 });
  mix.add(deep, { db: -29.5, duck: 0.45 });
  mix.add(grit, { db: -26, duck: 0.3 });
  mix.add(first, { db: -17.5, hall: 0.18, echo: 0.08 });
  mix.add(second, { db: -18.5, hall: 0.18 });
  mix.add(third, { db: -19.5, hall: 0.14 });
  mix.add(left, { db: -23.5, room: 0.1, duck: 0.15 });
  mix.add(right, { db: -24.5, room: 0.1, duck: 0.15 });
  mix.add(high, { db: -27, hall: 0.3 });
  mix.add(low, { db: -29, hall: 0.2 });
  mix.add(horns, { db: -28, hall: 0.28 });
  return mix.finish({ db: -17 });
}

/** The storm at the end of Summer, Antonio Vivaldi, 1725. With thunder. The violins are still there, and now they have guitars to race. */
function storm() {
  const bpm = 148;
  const song = new Song([
    { name: 'thunder', bpm, look: 'open' },
    { name: 'rain', bpm, look: 'drums' },
    { name: 'wind', bpm, look: 'full' },
    { name: 'eye', bpm, look: 'still' },
    { name: 'rain', bpm, look: 'full' },
    { name: 'wind', bpm, look: 'full' },
    { name: 'gust', bpm, look: 'end' },
  ]);
  const mix = new Mix(song.seconds, { hall: { seconds: 1.9, dark: 4700, before: 0.016 }, room: { seconds: 0.45, dark: 7000, size: 0.42, before: 0.004 }, echo: { seconds: 60 / bpm, again: 0.3 } });
  const [high, low, clean, voices, kit, far, deep, grit, left, right, lead, second] = [31, 33, 34, 35, 36, 37, 38, 39, 75, 76, 77, 78].map((seed) => mix.track(seed));
  const below = { guitars: [left, right], deep, grit };

  for (const part of song.parts) {
    const { look, name, bars } = part;
    const full = look === 'full' || look === 'end';
    const chug = (row, how) => riff(song, part, below, row, how);
    const drums = (rows, how) => song.beat(kit, part, rows, how);
    if (name === 'eye') {
      // the clouds are open for a moment, and one guitar sings
      song.each(part, part.melody, solo(lead, { up: 12, pan: 0.1, loud: 1.2, sing: 0.7 }));
      song.each(part, part.bass, ({ note, at, length }) => band.strings(low, { note, at, length, loud: 0.8, ...legato }));
      song.chords(part, (chord) => {
        const notes = triad(chord, 52);
        const row = [notes[0], notes[1], notes[2], notes[0] + 12, notes[1] + 12, notes[0] + 12, notes[2], notes[1]];
        for (let i = 0; i < chord.steps; i++) band.electric(clean, { note: row[i % row.length] - 12, at: song.time(part, chord.from + i), length: 0.7, loud: i % 4 ? 0.65 : 1, pan: -0.3 + 0.08 * (i % 8) });
        for (const note of notes) band.choir(voices, { note: note - 12, at: chord.at, length: chord.length, loud: 0.8, mouth: 'oh' });
        band.bass(deep, { note: above(chord.root, BASS), at: chord.at, length: chord.length * 0.95, loud: 0.7, punch: 0.3, growl: 0.6 });
      });
      drums({ boom: 'X' + '.'.repeat(47), hat: '..o...o...o.', beater: 'x.....x.....', rim: '......x.....' }, { bars: [0, 6], loud: 0.8 });
      chug('xxxxxxxxxxxx', { bars: [6, 8], single: true, loud: 0.8 });
      drums({ crack: 'oxoxoxoxoxox', beater: 'x..x..x..x.. xxxxxxxxxxxx', low: 'x..x..x..x..' }, { bars: [6, 8], grow: [0.25, 1.1] });
      band.rise(far, { at: song.time(part, bars * 12), length: 3 * 12 * part.step, loud: 1 });
      continue;
    }
    song.each(part, part.melody, ({ note, at, length, steps, accent }) => band.strings(high, { note, at, length: steps > 1 ? length * 0.9 : length * 0.72, loud: accent, pan: 0.15, ...marcato, bright: 1.15 }));
    if (look !== 'drums') song.each(part, part.melody, solo(lead, { pan: 0.35 }));
    else song.each(part, part.melody, solo(lead, { pan: 0.35 }), { bars: [4, bars] });
    if (name !== 'thunder') song.each(part, part.melody, solo(second, { pan: -0.35, up: -12 }));
    song.each(part, part.bass, ({ note, at, length, accent }) => band.strings(low, { note, at, length: length * 0.72, loud: accent, pan: -0.2, ...marcato }));

    if (name === 'thunder') {
      song.each(part, part.bass, ({ note, at, count, accent }) => {
        if (count % 12) return;
        const length = part.step * (Math.floor(count / 12) % 5 === 3 ? 9 : 11.5);
        wall(below.guitars, { note: above(note, 19), at, length, loud: 1.1 });
        band.bass(deep, { note: above(note, 19), at, length, loud: accent, growl: 1 });
        band.electric(grit, { note: above(note, 24), at, length, loud: 1 });
      });
      drums({ beater: 'X.....x.x.x.X.....x.x.x.X.....x.x.x.X.......X...............', crash: 'X' + '.'.repeat(59), china: '....x...x.......x...x.......x...x.......X...................', boom: 'X...................................X.......................', low: '..x.x.x.x.x...x.x.x.x.x...x.x.x.x.x...x.x...................' }, { loud: 0.95 });
      drums({ crack: '....x.x.xxXX', beater: '........xxxx' }, { bars: [9, 10] });
      continue;
    }
    if (full) song.chords(part, (chord) => triad(chord, 48).forEach((note) => band.choir(voices, { note, at: chord.at, length: chord.length, loud: 1, mouth: 'ah', attack: 0.08 })));

    const end = bars - 1;
    if (look === 'drums') {
      chug('X.xxX.xxX.xx', { bars: [0, end] });
      drums({ beater: 'X.xxX.xxX.xx', low: '..x...x...xx', china: 'x...x...x...', crash: 'X' + '.'.repeat(23) }, { bars: [0, 4] });
      drums({ beater: 'X.xxX.xxX.xx', crack: '......X.....', cup: 'x...x...x...', crash: 'X' + '.'.repeat(23) }, { bars: [4, end] });
    } else if (name === 'rain') {
      chug('xxxxxxxxxxxx', { bars: [0, end], single: true });
      drums({ beater: 'X...X...X...', crack: '..X...X...X.', hat: 'x.x.x.x.x.x.', crash: 'X' + '.'.repeat(23) }, { bars: [0, end] });
    } else if (name === 'wind') {
      // the stops of the tune are for everybody
      chug('xxxxxxxxxxxx', { bars: [0, 1], single: true });
      chug('xxxxxxxxX...', { bars: [1, 9] });
      chug('X.xxX.xxX.xx', { bars: [9, end] });
      drums({ beater: 'xxxxxxxxxxxx', crack: '......X.....', crash: 'X...........', cup: 'x...x...x...' }, { bars: [0, 1] });
      drums({ beater: 'xxxxxxxxX...', crack: '....X.......', cup: 'x...x.......', china: '........X...' }, { bars: [1, 9] });
      drums({ beater: 'xxxxxxxxxxxx', crack: '......X.....', crash: 'X...........' + '.'.repeat(24), cup: 'x...x...x...' }, { bars: [9, end] });
    } else {
      chug('xxxxxxxxxxxx', { bars: [0, 6], single: true });
      drums({ beater: 'X.X.X.X.X.X.', crack: '.x.x.x.x.x.x', cup: 'x...x...x...', crash: 'X' + '.'.repeat(23) }, { bars: [0, 6] });
      song.chords(part, (chord) => {
        wall(below.guitars, { note: above(chord.root, 19), at: chord.at, length: chord.length * 0.95, loud: 1.1 });
        band.bass(deep, { note: above(chord.root, 19), at: chord.at, length: chord.length * 0.9, loud: 1, growl: 0.4 });
      }, { bars: [6, 8] });
      drums({ beater: 'X...........X.xxxxxxxxxx', crash: 'X.......................', china: '............X...........', low: '....x.x.x.x.x.x.........', crack: '............xoxoxxxxXXXX' }, { bars: [6, 8] });
    }
    if (name !== 'gust') {
      chug('X.xxX.xxX.X.', { bars: [end, bars] });
      drums({ beater: 'X.xxX.xxX.X.', crack: '....X.xxxxXX', tom: '..x..x......' }, { bars: [end, bars] });
    }
  }
  plugIn(below.guitars, grit);
  band.stack(lead, LEAD);
  band.stack(second, { ...LEAD, dark: 4200, tight: 150 });
  band.amplifier(clean, { drive: 0.8, dark: 3800 });
  mix.kicks = song.kicks;
  mix.add(kit, { db: -15.5, room: 0.22, hall: 0.04 });
  mix.add(deep, { db: -30, duck: 0.45 });
  mix.add(grit, { db: -26, duck: 0.3 });
  mix.add(high, { db: -20.5, hall: 0.26 });
  mix.add(low, { db: -26, hall: 0.2 });
  mix.add(clean, { db: -27, hall: 0.3, echo: 0.25 });
  mix.add(left, { db: -22, room: 0.1, duck: 0.15 });
  mix.add(right, { db: -23, room: 0.1, duck: 0.15 });
  mix.add(lead, { db: -19.5, hall: 0.18, echo: 0.08 });
  mix.add(second, { db: -21.5, hall: 0.15 });
  mix.add(voices, { db: -29, hall: 0.5, duck: 0.2 });
  mix.add(far, { db: -33, hall: 0.3, duck: 0.3 });
  return mix.finish({ db: -17 });
}

/** The last movement of the symphony From the New World, Antonín Dvořák, 1893, for the top of the tower. Horns and guitars have the tune. */
function newworld() {
  const bpm = 156;
  const song = new Song(
    [
      { name: 'semitones', bpm, look: 'near' },
      { name: 'world', bpm, look: 'march' },
      { name: 'world', bpm, look: 'band' },
      { name: 'reply', bpm, look: 'band' },
      { name: 'crest', bpm, look: 'band' },
      { name: 'chase', bpm, look: 'three' },
      { name: 'whirl', bpm, look: 'stabs' },
      { name: 'flight', bpm, look: 'three' },
      { name: 'lull', bpm, look: 'still' },
      { name: 'crest', bpm, look: 'all' },
    ],
    { steps: 12 },
  );
  const mix = new Mix(song.seconds, { hall: { seconds: 1.9, dark: 4900, before: 0.016 }, room: { seconds: 0.45, dark: 7000, size: 0.42, before: 0.004 }, echo: { seconds: 60 / bpm, again: 0.3, dark: 2600 } });
  const [horns, trumpets, low, high, clean, kit, far, deep, grit, left, right, lead, second] = [51, 52, 53, 54, 56, 57, 58, 59, 60, 83, 84, 85, 86].map((seed) => mix.track(seed));
  const below = { guitars: [left, right], deep, grit };
  const BEAT = 12;
  const E = 4;

  for (const part of song.parts) {
    const { look, name, bars } = part;
    const all = look === 'all';
    const bow = (track, up, more, how) => ({ note, at, length, steps, accent }) => band.strings(track, { note: note + up, at, length: length * (steps > BEAT ? 0.93 : 0.74), loud: accent * more, ...(how ?? (steps > BEAT ? { ...legato, attack: 0.03, accent: 0.8 } : marcato)) });
    const blow = (track, up, more, soft = false) => ({ note, at, length, steps, accent }) => band.brass(track, { note: note + up, at, length: length * (steps > BEAT ? 0.92 : 0.78), loud: accent * more, soft });
    const drums = (rows, how) => song.beat(kit, part, rows, { grid: 16, ...how });
    const threes = (rows, how) => song.beat(kit, part, rows, { grid: 12, ...how });
    const chug = (row, how) => riff(song, part, below, row, { grid: 16, lowest: 21, ...how });
    const twin = (steps) => (note, { count }) => along(note, steps, E, onDominant(song, part, count, E));
    // the guitars and the bass on each note that the cellos have
    const stroke = (how) => song.each(part, part.bass, ({ note, at, length, steps, accent }) => {
      const root = above(note, 21);
      wall(below.guitars, { note: root, at, length: length * 0.93, loud: Math.max(0.85, accent) * 1.05, muted: steps < 6, steps: steps < 6 ? [0] : [0, 7, 12] });
      band.bass(deep, { note: root, at, length: length * 0.88, loud: 1, growl: 0.35 });
      band.electric(grit, { note: root + (root < 24 ? 12 : 0), at, length: length * 0.88, loud: 1 });
    }, how);
    const hold = (track, more, middle, soft = true) => song.chords(part, (chord) => triad(chord, middle).forEach((note) => band.brass(track, { note, at: chord.at, length: chord.length * 0.95, loud: more, soft })));
    const cushion = (more) => song.chords(part, (chord) => triad(chord, 50).forEach((note) => band.choir(far, { note, at: chord.at, length: chord.length, loud: more, attack: 0.1 })));

    if (name === 'semitones') {
      // something comes closer in the water
      song.each(part, part.bass, bow(low, 0, 1, marcato));
      song.each(part, part.bass, bow(low, -12, 0.8, marcato));
      song.each(part, part.melody, bow(high, 0, 0.9, marcato));
      song.each(part, part.melody, solo(lead, { pan: 0.35 }), { bars: [3, 9] });
      song.each(part, part.bass, blow(horns, 0, 1), { bars: [2, 9] });
      stroke();
      drums({ boom: 'X...............', beater: 'X.....x.........' }, { bars: [0, 2] });
      drums({ low: 'X...x...X...x...', beater: 'X...x...X...x...' }, { bars: [2, 3] });
      drums({ low: 'x.x.x.x.x.x.x.x.', beater: 'X.x.X.x.X.x.X.x.' }, { bars: [3, 5], grow: [0.6, 1] });
      drums({ beater: 'XxxxXxxxXxxxXxxx', china: 'X.......X.......', crack: '....x.......x...' }, { bars: [5, 7] });
      drums({ beater: '....X...X...X...', crack: '....X...X...X...', china: '....X...X...X...' }, { bars: [7, 8] });
      drums({ crack: 'xxxxxxxxxxxxxxxx', beater: 'xxxxxxxxxxxxxxxx' }, { bars: [8, 9], grow: [0.4, 1.1] });
      band.rise(far, { at: song.time(part, bars * 48), length: 2 * 48 * part.step, loud: 1.1 });
    } else if (name === 'world') {
      const loud = look === 'band';
      song.each(part, part.melody, blow(trumpets, 0, 1.1));
      song.each(part, part.melody, blow(horns, -12, 0.8));
      song.each(part, part.melody, solo(lead, { pan: 0.35, up: loud ? 12 : 0, loud: 1.1, sing: 0.6 }));
      song.each(part, part.melody, solo(second, { pan: -0.35, up: loud ? 12 : -12, turn: loud ? twin(-2) : undefined }));
      if (!loud) {
        const until = bars - 1;
        stroke();
        // the strings only strike
        song.each(part, part.bass, ({ note, at, length }) => [0, 12, 19].forEach((up) => band.strings(low, { note: note + up, at, length: Math.min(length * 0.7, 0.24), loud: 0.9, ...marcato })));
        chug('........x.xxx.xx', { bars: [0, 2], single: true, loud: 0.85 });
        chug('........x.xxx.xx', { bars: [3, 6], single: true, loud: 0.85 });
        drums({ crash: 'X...............', china: '................X...............', beater: 'X.......x.xxx.xx', crack: '....x.......X..o' }, { bars: [0, until] });
        drums({ beater: 'X.x.x.x.x...xxxx', crack: '........xxxxXXXX', low: '..........x.....' }, { bars: [until, bars] });
      } else {
        chug('X.xxx.xxX.xxx.xx', { bars: [0, bars - 1] });
        chug('X.xxX.xxX.X.....', { bars: [bars - 1, bars] });
        cushion(0.8);
      }
    } else if (name === 'reply') {
      song.each(part, part.melody, solo(lead, { pan: 0.35, up: 12, loud: 1.2, sing: 0.6 }));
      song.each(part, part.melody, solo(second, { pan: -0.35, loud: 1 }));
      song.each(part, part.melody, bow(high, 0, 1.2));
      song.each(part, part.melody, blow(trumpets, 0, 1));
      song.each(part, part.bass, bow(low, 0, 1));
      stroke({ loud: 0.6 });
      cushion(0.7);
      drums({ crash: 'X' + '.'.repeat(63), beater: 'XxxxXxxxXxxxXxxx', crack: '........X.......', china: 'x...x...x...x...' }, { bars: [0, 7] });
      drums({ beater: 'X.x.X.x.X.......', crack: '....X.o.xxxxXXXX', tom: '......x...x.....' }, { bars: [7, 8] });
    } else if (name === 'crest') {
      song.each(part, part.melody, solo(lead, { pan: 0.35, loud: 1.2, up: all ? 12 : 0, sing: 0.65 }));
      song.each(part, part.melody, solo(second, { pan: -0.35, loud: 1.1, turn: twin(-2) }));
      song.each(part, part.melody, bow(high, 0, 1));
      song.each(part, part.melody, blow(trumpets, -12, 1.1));
      song.each(part, part.bass, bow(low, 0, 1));
      hold(horns, all ? 1 : 0.8, 47);
      cushion(0.8);
      chug(all ? 'xxxxxxxxxxxxxxxx' : 'X.xxx.xxX.xxx.xx', { bars: [0, 6], single: all });
      stroke({ bars: [6, 10] });
      drums({ crash: 'X...............X...............', beater: 'X.xxX.xxX...X...', crack: '....X.......X...', low: '..............x.' }, { bars: [6, 8] });
      drums({ beater: 'X...x...X...x...', china: 'X...X...X...X...', crack: 'x.x.xxx.x.x.xxx.' }, { bars: [8, 9] });
      drums({ beater: 'X.x.X.x.X.x.X.x.', china: 'X...X...X...X...', crack: 'x.x.xxx.X.X.XXXX' }, { bars: [9, 10] });
    } else if (look === 'three') {
      const sleepy = name === 'flight';
      // it runs away from everybody, and in the end it is out of breath
      const fade = (bar) => (sleepy && bar >= 6 ? 1 - (bar - 6) * 0.25 : 1);
      song.each(part, part.melody, (n) => {
        solo(lead, { pan: 0.35, loud: fade(n.bar) })(n);
        if (!sleepy || n.bar < 6) solo(second, { pan: -0.35, turn: twin(-2) })(n);
        bow(high, 0, fade(n.bar), marcato)(n);
      });
      song.each(part, part.bass, (n) => bow(low, 0, fade(n.bar))(n));
      const until = sleepy ? 6 : bars - 1;
      // three strokes on every beat
      chug('xxxxxxxxxxxx', { bars: [0, until], single: true, grid: 12 });
      stroke({ bars: [until, sleepy ? 8 : bars] });
      hold(horns, 0.7, 47);
      threes({ crash: 'X' + '.'.repeat(47), beater: 'xxxxxxxxxxxx', crack: '...X.....X..', cup: 'x..x..x..x..' }, { bars: [0, until] });
      if (sleepy) {
        threes({ beater: 'X.....X.....', crack: '...X.....X..', hat: 'x.xx.xx.xx.x' }, { bars: [6, 8], loud: 0.75 });
        threes({ kick: 'x.....o.....', rim: '...x.....x..', hat: 'x..x..x..x..' }, { bars: [8, 9], loud: 0.6 });
      } else threes({ beater: 'X..X..Xxxxxx', crack: '...X..xxxXXX', low: '..x..x......' }, { bars: [until, bars] });
    } else if (look === 'stabs') {
      song.each(part, part.melody, solo(lead, { pan: 0.35 }));
      song.each(part, part.melody, solo(second, { pan: -0.35, turn: twin(-2) }), { bars: [2, 4] });
      song.each(part, part.melody, bow(high, 0, 0.8, marcato));
      stroke();
      song.each(part, part.bass, bow(low, 0, 1, marcato));
      song.each(part, part.bass, blow(horns, 0, 1));
      threes({ beater: 'X..X..xxxxxx', china: 'X..X........', crack: '...X........', low: '......xxxx.x' }, { bars: [0, 3] });
      threes({ beater: 'X..X..xxxxxx', china: 'X..X........', crack: '...X..xxxXXX' }, { bars: [3, 4] });
    } else {
      // for a moment there is only one guitar and the stars. Then the others help
      song.each(part, part.melody, solo(lead, { pan: 0.1, loud: 1.2, sing: 0.75 }));
      song.each(part, part.melody, solo(second, { pan: -0.3, turn: (note) => along(note, -2, E), sing: 0.6 }), { bars: [8, 16] });
      song.each(part, part.second, bow(low, 0, 1, { ...legato, attack: 0.03 }));
      song.chords(part, (chord) => {
        const notes = triad(chord, 52);
        const row = [notes[0] - 12, notes[0], notes[1], notes[2], notes[0] + 12, notes[2], notes[1], notes[2]];
        if (chord.from < 8 * 48) {
          for (let i = 0; i < chord.steps; i += 6) band.electric(clean, { note: row[(i / 6) % 8], at: song.time(part, chord.from + i), loud: i % 24 ? 0.65 : 1, pan: -0.3, length: 0.8 });
          band.bass(deep, { note: above(chord.root, BASS), at: chord.at, length: chord.length * 0.95, loud: 0.65, punch: 0.3 });
        }
        for (const note of triad(chord, 47)) band.choir(far, { note, at: chord.at, length: chord.length, loud: 0.9, attack: 0.25, mouth: 'oh' });
      });
      chug('X.......X.......', { bars: [8, 14], low: 'x.x.x.x.x.x.x.x.', loud: 0.9 });
      chug('xxxxxxxxxxxxxxxx', { bars: [14, 16], single: true });
      drums({ kick: 'X.........x.....', rim: '........x.......', hat: 'x.o.x.o.x.o.x.oo' }, { bars: [0, 7], loud: 0.8 });
      drums({ beater: 'x...x...x.x.xxxx', crack: '........x.x.xxXX', low: '....x.x.........' }, { bars: [7, 8] });
      drums({ beater: 'X.....x...x...xx', crack: '........X.......', china: 'x...x...x...x...', crash: 'X' + '.'.repeat(31) }, { bars: [8, 14] });
      drums({ crack: 'x.x.x.x.x.x.x.x.xxxxxxxxxxxxxxxx', beater: 'x...x...x...x...xxxxxxxxxxxxxxxx' }, { bars: [14, 16], grow: [0.4, 1.1] });
      band.rise(far, { at: song.time(part, bars * 48), length: 2 * 48 * part.step, loud: 1.2 });
    }
    // everybody together
    if ((look === 'band' && name !== 'reply') || all) {
      const until = name === 'crest' ? 6 : bars - 1;
      drums({ crash: 'X' + '.'.repeat(31) });
      drums(all ? { beater: 'xxxxxxxxxxxxxxxx', crack: '....X.......X...', cup: 'x...x...x...x...' } : { beater: 'X...X...X...X...', crack: '..X...X...X...X.', hat: 'x.x.x.x.x.x.x.x.' }, { bars: [0, until] });
      if (name !== 'crest') drums({ beater: 'X.xxX.xxX.X.....', crack: '....X..o.oxxXXXX', tom: '........x.x.....' }, { bars: [until, bars] });
    }
  }
  plugIn(below.guitars, grit);
  band.stack(lead, LEAD);
  band.stack(second, { ...LEAD, dark: 4200 });
  band.amplifier(clean, { drive: 0.9, dark: 3900 });
  mix.kicks = song.kicks;
  mix.add(kit, { db: -15.5, room: 0.24, hall: 0.05 });
  mix.add(deep, { db: -30, duck: 0.45 });
  mix.add(grit, { db: -26, duck: 0.3 });
  mix.add(trumpets, { db: -23, hall: 0.28 });
  mix.add(horns, { db: -27, hall: 0.3 });
  mix.add(high, { db: -25, hall: 0.3 });
  mix.add(low, { db: -26, hall: 0.22 });
  mix.add(clean, { db: -25, hall: 0.24, echo: 0.2 });
  mix.add(left, { db: -21.5, room: 0.1, duck: 0.15 });
  mix.add(right, { db: -22.5, room: 0.1, duck: 0.15 });
  mix.add(lead, { db: -18.5, hall: 0.2, echo: 0.1 });
  mix.add(second, { db: -20.5, hall: 0.18, echo: 0.08 });
  mix.add(far, { db: -31, hall: 0.35, duck: 0.2 });
  return mix.finish({ db: -17 });
}

/**
 * The last movement of the Moonlight sonata, Ludwig van Beethoven, 1801, for the title. Beethoven wrote it for one piano, but it
 * always wanted to have two lead guitars, four more behind them, and somebody with two bass drums.
 */
function moonlight() {
  const bpm = 166;
  const song = new Song(['presto', 'pedal', 'turning', 'longing', 'running', 'hammer', 'holding'].map((name) => ({ name, bpm })));
  const mix = new Mix(song.seconds, { hall: { seconds: 1.7, dark: 4800, before: 0.02 }, room: { seconds: 0.45, dark: 7000, size: 0.42, before: 0.004 }, echo: { seconds: 60 / bpm, again: 0.3, dark: 2800 } });
  const [lead, second, left, right, grit, deep, kit, high, horns, far] = [41, 42, 43, 44, 45, 46, 47, 48, 49, 50].map((seed) => mix.track(seed));
  const low = { guitars: [left, right], deep, grit };
  const CIS = 1;
  const GIS = 8;

  for (const part of song.parts) {
    const { name, bars } = part;
    const last = bars - 1;
    const chug = (row, how) => riff(song, part, low, row, how);
    const drums = (rows, how) => song.beat(kit, part, rows, how);
    const tonic = name === 'longing' || name === 'hammer' || name === 'holding' ? GIS : CIS;
    // the other guitar, a third away
    const twin = (steps) => (note, { count }) => along(note, steps, tonic, onDominant(song, part, count, tonic));
    const bow = (up, more, how) => song.each(part, part.melody, ({ note, at, length, steps, accent }) => band.strings(high, { note: note + up, at, length: length * (steps > 2 ? 0.92 : 0.7), loud: accent * more, ...(steps > 3 ? { ...legato, attack: 0.03, accent: 0.8 } : marcato) }), how);
    const hold = (more, how) => song.chords(part, (chord) => triad(chord, 47).forEach((note) => band.brass(horns, { note, at: chord.at, length: chord.length * 0.95, loud: more, soft: true })), how);
    const cushion = (more) => song.chords(part, (chord) => triad(chord, 50).forEach((note) => band.choir(far, { note, at: chord.at, length: chord.length, loud: more, attack: 0.1, mouth: 'ah' })));
    // two blows of everybody, at the end of a bar
    const blows = (bar) => {
      chug('............X.X.', { bars: [bar, bar + 1], loud: 1.1 });
      drums({ beater: '............X.X.', crack: '............X.X.', crash: '............X...', china: '..............X.' }, { bars: [bar, bar + 1] });
      song.chords(part, (chord) => triad(chord, 50).forEach((note) => [12, 14].forEach((i) => band.brass(horns, { note, at: song.time(part, bar * 16 + i), length: part.step * 1.5, loud: 1.1 }))), { bars: [bar, bar + 1] });
    };

    if (name === 'presto' || name === 'turning') {
      song.each(part, part.melody, solo(lead, { pan: 0.35, loud: 1.4 }));
      song.each(part, part.melody, solo(second, { pan: -0.35, loud: 1.3 }));
      bow(0, 1.6);
      const blown = name === 'presto' ? [1, 3, 5, 6, 7] : [1, 3];
      for (let bar = 0; bar < bars; bar++) {
        const how = { bars: [bar, bar + 1] };
        const end = blown.includes(bar);
        const busy = name === 'turning' || bar >= 4;
        const row = busy ? 'xxxxxxxxxxxxxxxx' : 'X.xxx.xxx.xxx.xx';
        // everybody runs, and makes way for the blows
        const cutOff = (text) => (end ? text.slice(0, 12) + '....' : text);
        chug(cutOff(row), { ...how, single: true, loud: 0.7 });
        if (name === 'turning' && bar >= 4) drums({ beater: 'X.X.X.X.X.X.X.X.', crack: '.x.x.x.x.x.x.x.x', cup: 'x...x...x...x...', crash: 'X...............' }, how);
        else drums({ beater: cutOff(busy ? 'XxxxXxxxXxxxXxxx' : 'X.xxX.xxX.xxX.xx'), crack: cutOff('....X.......X...'), cup: cutOff('x...x...x...x...'), hat: cutOff('..x...x...x...x.'), crash: bar % 2 === 0 ? 'X...............' : '................' }, how);
        if (end) blows(bar);
      }
      if (name === 'turning') drums({ tom: '........X.xx....', low: '............X.xx' }, { bars: [last, bars] });
    } else if (name === 'pedal') {
      // half as fast, and twice as heavy
      song.each(part, part.second, solo(lead, { up: 12, pan: 0.35, loud: 1.1 }));
      song.each(part, part.second, solo(second, { pan: -0.35, up: 12, turn: twin(-2) }));
      bow(0, 0.8, { bars: [0, 5] });
      chug('X..xx.X..xx.xxxx', { bars: [0, 4] });
      chug('X.xxX.xxX.xxX.xx', { bars: [4, 5] });
      chug('X...X...........', { bars: [5, 6], loud: 1.1 });
      drums({ crash: 'X' + '.'.repeat(31), china: '....x...x...x...', beater: 'X..xx.X..xx.xxxx', crack: '........X.......' }, { bars: [0, 4] });
      drums({ beater: 'XxxxXxxxXxxxXxxx', crack: 'x.x.x.x.xxxxXXXX' }, { bars: [4, 5], grow: [0.7, 1.1] });
      drums({ beater: 'X...X.......x.x.', china: 'X...X...........', crack: 'X...X.....XX....', tom: '......xxXX......', low: '............XxXx' }, { bars: [5, 6] });
      cushion(0.8);
    } else if (name === 'longing') {
      // two guitars sing together, as in Birmingham and London around 1980
      song.each(part, part.melody, solo(lead, { pan: 0.3, up: 12, loud: 1.2, sing: 0.7 }));
      song.each(part, part.melody, solo(second, { pan: -0.3, up: 12, loud: 1.1, sing: 0.6, turn: twin(-2) }));
      bow(0, 0.9);
      hold(0.9);
      cushion(0.8);
      chug('X.......X...xxxx', { bars: [0, 4], low: 'x.x.x.x.x.x.xxxx' });
      chug('X.xxxxxxX.xxxxxx', { bars: [4, 8], low: 'xxxxxxxxxxxxxxxx' });
      chug('X...x.xxX...x.xx', { bars: [8, bars], low: 'x.x.x.xxx.x.x.xx' });
      drums({ crash: 'X' + '.'.repeat(63) });
      drums({ beater: 'X.....x.X.x.xxxx', crack: '....X.......X...', cup: 'x...x...x...x...', ride: '..x...x...x...x.' }, { bars: [0, 4] });
      drums({ beater: 'XxxxXxxxXxxxXxxx', crack: '........X.......', cup: 'x...x...x...x...' }, { bars: [4, 8] });
      drums({ beater: 'X...x.xxX...x.xx', crack: '....X.......X...', china: 'x...x...x...x...' }, { bars: [8, last] });
      drums({ beater: 'X...x.xxX.x.X.x.', crack: '....X...XXx.....', tom: '...........XX...', low: '.............XXX' }, { bars: [last, bars] });
    } else if (name === 'running') {
      // the runs in thirds, over one long chord after the other
      song.each(part, part.melody, solo(lead, { pan: 0.35, loud: 1.1 }));
      song.each(part, part.melody, solo(second, { pan: -0.35, turn: twin(-2) }));
      bow(0, 0.7);
      song.each(part, part.bass, ({ note, at, length }) => {
        wall(low.guitars, { note: above(note, 19), at, length: length * 0.92, loud: 1.1 });
        band.bass(deep, { note: above(note, 19), at, length: length * 0.92, loud: 1, growl: 0.4 });
        band.electric(grit, { note: above(note, 24), at, length: length * 0.92, loud: 1 });
        band.drum(kit, 'beater', at, LOUD.beater);
        if (length > part.step * 3) band.drum(kit, 'crash', at, LOUD.crash * 0.75);
        song.kicks.push(at);
      });
      drums({ hat: 'x.x.x.x.x.x.x.x.', crack: '........X.......' }, { bars: [0, 3] });
      drums({ beater: 'xxxxxxxxxxxxxxxx', crack: '....X.......X...', cup: 'x...x...x...x...' }, { bars: [3, 6] });
      drums({ crack: 'x.X.x.X.x.X.x.X.', beater: '.x.x.x.x.x.x.x.x', cup: 'x...x...x...x...' }, { bars: [6, 7] });
      drums({ beater: 'xxxxxxxxxxxxxxxx', crack: 'xxxxxxxxxxxxXXXX' }, { bars: [7, 8], grow: [0.4, 1.1] });
      chug('x.xxx.xxx.xxx.xx', { bars: [8, bars], single: true, loud: 0.9 });
      drums({ beater: 'X.xxX.xxX.xxX.xx', crack: '....X.......X...', china: 'X.......X.......' }, { bars: [8, last] });
      drums({ beater: 'X.xxX.xxX.x.X.x.', crack: '....X...X.X.....', tom: '...........xX...', low: '.............xXX' }, { bars: [last, bars] });
    } else if (name === 'hammer') {
      // heads down
      song.each(part, part.melody, solo(lead, { pan: 0.35, loud: 1.1 }));
      song.each(part, part.second, solo(second, { pan: -0.35 }));
      bow(0, 0.7);
      hold(0.9);
      const thrash = { beater: 'X...X...X...X...', crack: '..X...X...X...X.', hat: 'x.x.x.x.x.x.x.x.', crash: 'X...............................' };
      const double = { beater: 'xxxxxxxxxxxxxxxx', crack: '....X.......X...', cup: 'x...x...x...x...', crash: 'X...............................' };
      // where the tune stops for a breath, everybody does
      const stops = '..X.X.X...X.X.X.';
      chug('xxxxxxxxxxxxX.X.', { bars: [0, 4], single: true });
      chug('X.X.X.X...X.X.X.', { bars: [4, 5] });
      chug(stops, { bars: [5, 6] });
      chug('xxxxxxxxxxxxX.X.', { bars: [6, 10], single: true });
      chug('X.X.X.X...X.X.X.', { bars: [10, 11] });
      chug(stops, { bars: [11, bars] });
      drums(thrash, { bars: [0, 4] });
      drums(double, { bars: [6, 10] });
      for (const [from, until, row] of [[4, 5, 'X.X.X.X...X.X.X.'], [5, 6, stops], [10, 11, 'X.X.X.X...X.X.X.'], [11, last, stops]]) {
        drums({ beater: row, crack: '....X.......X...', china: from % 2 ? '..X.......X.....' : 'X.........X.....' }, { bars: [from, until] });
      }
      drums({ beater: '..X.X.X.xxxxxxxx', crack: '....X...xxxxXXXX', china: '..X.............' }, { bars: [last, bars] });
      song.each(part, part.melody, ({ note, at, length, accent }) => band.brass(horns, { note: note - 12, at, length: length * 0.8, loud: accent }), { bars: [10, bars] });
    } else {
      // the gate comes down slowly
      song.each(part, part.melody, solo(lead, { pan: 0.3, loud: 1.2, sing: 0.7 }));
      song.each(part, part.melody, solo(second, { pan: -0.3, turn: twin(-2), sing: 0.6 }), { bars: [0, 6] });
      song.each(part, part.melody, solo(second, { pan: -0.3, up: 12 }), { bars: [6, bars] });
      bow(0, 0.9);
      hold(1);
      cushion(1);
      chug('X..x..X.x..xx.xx', { bars: [0, 4] });
      chug('X.xxxxxxX.xxxxxx', { bars: [4, 6], low: 'xxxxxxxxxxxxxxxx' });
      chug('xxxxxxxxxxxxxxxx', { bars: [6, bars], single: true });
      drums({ crash: 'X' + '.'.repeat(31) }, { bars: [0, 6] });
      drums({ beater: 'X..x..X.x..xx.xx', crack: '........X.......', china: 'x...x...x...x...' }, { bars: [0, 4] });
      drums({ beater: 'XxxxXxxxXxxxXxxx', crack: '........X.......', china: 'x...x...x...x...' }, { bars: [4, 6] });
      drums({ beater: 'xxxxxxxxxxxxxxxx', crack: 'x.x.x.x.x.x.x.x.xxxxxxxxxxxxXXXX' }, { bars: [6, bars], grow: [0.3, 1.1] });
      band.rise(far, { at: song.time(part, bars * 16), length: 2 * 16 * part.step, loud: 1.2 });
    }
  }
  plugIn(low.guitars, grit);
  band.stack(lead, LEAD);
  band.stack(second, { ...LEAD, dark: 4200 });
  mix.kicks = song.kicks;
  mix.add(kit, { db: -15.5, room: 0.24, hall: 0.04 });
  mix.add(deep, { db: -29.5, duck: 0.45 });
  mix.add(grit, { db: -26, duck: 0.3 });
  mix.add(left, { db: -22, room: 0.1, duck: 0.15 });
  mix.add(right, { db: -23, room: 0.1, duck: 0.15 });
  mix.add(lead, { db: -17.5, hall: 0.2, echo: 0.14 });
  mix.add(second, { db: -20, hall: 0.2, echo: 0.1 });
  mix.add(high, { db: -29, hall: 0.3 });
  mix.add(horns, { db: -30, hall: 0.28 });
  mix.add(far, { db: -32, hall: 0.35, duck: 0.2 });
  return mix.finish({ db: -17 });
}

export const TUNES = { moonlight, king, slither, fugue, storm, newworld };
