// The notes of all the music, written down so that they can be read and changed. Both consoles play from them:
// compose.js here and in ../../gameboy/tools/ decide who plays what.
//
//   A4:3     a note, and how many sixteenths it lasts. Sharps are written C#5, a rest is r:2
//   ~:4      the note before lasts this much longer, also from one bar to the next
//   |        the end of a bar. Every bar is checked
//
// Everything is in A minor or C major. The players move it to the key they want.

const NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
export const REST = 0;

/** A note as the players want it: semitones from C in octave 0. */
export function noteOf(name) {
  if (name === 'r') return REST;
  const [, letter, octave] = /^([A-G]#?)(\d)$/.exec(name) ?? [];
  if (!letter) throw new Error(`not a note: ${name}`);
  return Number(octave) * 12 + NAMES.indexOf(letter);
}

/** "A4:3 r:1 | ..." as a list of [note, length]. */
function part(text, bars, meter, where) {
  const lines = text
    .trim()
    .split('|')
    .map((bar) => bar.trim());
  if (lines.length !== bars) throw new Error(`${where}: ${lines.length} bars instead of ${bars}`);
  const notes = [];
  lines.forEach((bar, i) => {
    let left = meter;
    for (const word of bar.split(/\s+/)) {
      const [name, length] = [word.split(':')[0], Number(word.split(':')[1])];
      left -= length;
      if (name === '~') notes.at(-1)[1] += length;
      else notes.push([noteOf(name), length]);
    }
    if (left) throw new Error(`${where}, bar ${i + 1}: ${meter - left} sixteenths`);
  });
  return notes;
}

/** "Am F,G - Bo": one for each bar or for each half of it. m is minor, o is diminished, - is no chord. */
const chordsOf = (text) =>
  text
    .trim()
    .split(/\s+/)
    .map((bar) => {
      const halves = bar.split(',').map((chord) => {
        if (chord === '-') return { root: 9, kind: '-' };
        const [, name, kind] = /^([A-G]#?)([mo]?)$/.exec(chord);
        return { root: NAMES.indexOf(name), kind };
      });
      return [halves[0], halves.at(-1)];
    });

/** Everything about a part of a song as numbers. What a console adds of its own stays as it is. */
export function read(name, section) {
  const { meter = 16 } = section;
  const chords = chordsOf(section.chords);
  const bars = chords.length;
  const voices = Object.fromEntries(
    ['melody', 'second', 'third', 'bass']
      .filter((voice) => section[voice])
      .map((voice) => [voice, part(section[voice], bars, meter, `${name}, ${voice}`)]),
  );
  return { ...section, ...voices, meter, chords, bars };
}

/**
 * For a player who can only do one thing at a time: goes from one voice to another at the half of a bar. `choose` is given
 * how many notes begin in each voice during that half, or -1 if it is silent, and says which one to play.
 */
export function follow({ bars, meter }, voices, choose) {
  const half = meter / 2;
  const events = voices.map((notes) => {
    let at = 0;
    return notes.map(([note, length]) => ({ note, at: (at += length) - length, end: at }));
  });
  const line = [];
  let before = -1;
  for (let i = 0; i < bars * 2; i++) {
    const [from, to] = [i * half, (i + 1) * half];
    const here = events.map((notes) => notes.filter(({ at, end }) => at < to && end > from));
    const beginning = (notes) => notes.filter(({ note, at }) => note && at >= from).length;
    const chosen = choose(
      here.map((notes) => (notes.some(({ note }) => note) ? beginning(notes) : -1)),
      i,
    );
    if (chosen < 0) line.push([REST, half]);
    else {
      for (const { note, at, end } of here[chosen]) {
        const length = Math.min(end, to) - Math.max(at, from);
        if (at < from && chosen === before) line.at(-1)[1] += length;
        else line.push([note, length]);
      }
    }
    before = chosen;
  }
  return line;
}

/** The same bar over and over */
const always = (bar, bars) => Array(bars).fill(bar).join(' | ');

export const SECTIONS = {
  // --- Slither. It creeps by semitones, like a snake does ---------------------------------------------------------------------

  // Two quick notes and then it lies still, low down in the dark. The A# before the end is the darkest chord there is here
  slither: {
    chords: 'Am E Am F Dm Am A# E',
    melody: `
      A3:1 G#3:1 A3:2 C4:4 E4:1 D#4:1 E4:2 A4:4 | G#4:6 E4:2 F4:2 D4:2 B3:4 | C4:1 B3:1 C4:2 E4:4 A4:1 G#4:1 A4:2 C5:4 |
      A4:6 G4:2 F4:4 C4:4 | D4:1 C#4:1 D4:2 F4:4 A4:1 G#4:1 A4:2 D5:4 | C5:6 B4:2 A4:4 E4:4 | F4:6 E4:2 D4:4 A#3:4 |
      B3:1 A#3:1 B3:2 D4:4 G#3:8`,
    second: `
      E3:16 | E3:8 D3:8 | E3:8 A3:8 | F3:8 A3:8 | A3:8 F3:8 | E3:8 C4:8 | D4:8 F3:8 | E3:8 D3:4 B2:4`,
  },
  // Down the circle of fifths, as in half of all the music from the time of wigs
  wheel: {
    chords: 'Dm Gm C F Bo E Am E',
    melody: `
      D5:3 C#5:1 D5:2 A4:2 F4:4 A4:4 | A#4:6 A4:2 G4:4 D4:4 | C5:3 B4:1 C5:2 G4:2 E4:4 G4:4 | A4:6 G4:2 F4:4 C4:4 |
      B4:3 A#4:1 B4:2 F4:2 D4:4 F4:4 | G#4:6 F#4:2 E4:4 B3:4 | A4:3 G#4:1 A4:2 E4:2 C4:4 E4:4 | G#4:4 A4:2 B4:2 G#4:4 E4:4`,
    second: `
      F4:3 E4:1 F4:2 D4:2 A3:4 D4:4 | D4:6 C4:2 A#3:4 G3:4 | E4:3 D#4:1 E4:2 C4:2 G3:4 C4:4 | C4:6 A#3:2 A3:4 F3:4 |
      D4:3 C#4:1 D4:2 B3:2 F3:4 B3:4 | B3:6 A3:2 G#3:4 E3:4 | C4:3 B3:1 C4:2 A3:2 E3:4 A3:4 | B3:4 C4:2 D4:2 B3:4 G#3:4`,
  },
  // The bass goes down the stairs, and does not miss a single step
  stairs: {
    chords: 'Am E C D F C Dm E',
    melody: `
      E5:8 C5:4 A4:4 | D5:8 B4:4 G#4:4 | G5:8 E5:4 C5:4 | F#5:8 D5:4 A4:4 |
      A5:6 G5:2 F5:4 C5:4 | G5:6 F5:2 E5:4 C5:4 | F5:4 E5:4 D5:4 A4:4 | G#4:4 B4:4 E5:6 r:2`,
    bass: `
      A2:6 r:2 A3:4 A2:4 | G#2:6 r:2 G#3:4 G#2:4 | G2:6 r:2 G3:4 G2:4 | F#2:6 r:2 F#3:4 F#2:4 |
      F2:6 r:2 F3:4 F2:4 | E2:6 r:2 E3:4 E2:4 | D2:6 r:2 D3:4 D2:4 | E2:4 E3:4 E2:2 E2:2 F#2:2 G#2:2`,
  },
  // Four steps down, twice, and out it goes
  coil: {
    chords: 'Am G F E Am G F E',
    melody: `
      A4:1 G#4:1 A4:2 C5:4 E4:1 D#4:1 E4:2 C4:4 | G4:1 F#4:1 G4:2 B4:4 D4:1 C#4:1 D4:2 B3:4 |
      F4:1 E4:1 F4:2 A4:4 C4:1 B3:1 C4:2 A3:4 | E4:1 D#4:1 E4:2 G#4:4 B3:4 G#3:4 |
      A4:1 G#4:1 A4:2 E5:4 C5:2 B4:2 A4:4 | B4:1 A#4:1 B4:2 D5:4 B4:2 A4:2 G4:4 |
      A4:1 G#4:1 A4:2 C5:4 A4:2 G4:2 F4:4 | G#4:4 B4:4 E4:4 r:4`,
    second: `
      E4:8 A3:8 | D4:8 G3:8 | C4:8 F3:8 | B3:8 E3:8 | C4:8 E4:8 | G4:8 D4:8 | F4:8 C4:8 | B3:8 G#3:4 r:4`,
  },

  // --- In the Hall of the Mountain King, Edvard Grieg, 1875. It creeps, climbs a fifth and gets wild, faster every time -------

  creep: {
    chords: 'Am Am Am C Am Am Am C',
    melody: `
      A3:2 B3:2 C4:2 D4:2 E4:2 C4:2 E4:4  | D#4:2 B3:2 D#4:4 D4:2 A#3:2 D4:4 |
      A3:2 B3:2 C4:2 D4:2 E4:2 C4:2 E4:2 A4:2 | G4:2 E4:2 C4:2 E4:2 G4:8 |
      A3:2 B3:2 C4:2 D4:2 E4:2 C4:2 E4:4  | D#4:2 B3:2 D#4:4 D4:2 A#3:2 D4:4 |
      A3:2 B3:2 C4:2 D4:2 E4:2 C4:2 E4:2 A4:2 | G4:2 E4:2 C4:2 E4:2 G4:8`,
    second: `
      A3:2 B3:2 C4:2 D4:2 E4:2 C4:2 E4:4  | D#4:2 B3:2 D#4:4 D4:2 A#3:2 D4:4 |
      A3:2 B3:2 C4:2 D4:2 E4:2 C4:2 E4:2 A4:2 | G4:2 E4:2 C4:2 E4:2 G4:8 |
      A3:2 B3:2 C4:2 D4:2 E4:2 C4:2 E4:4  | D#4:2 B3:2 D#4:4 D4:2 A#3:2 D4:4 |
      A3:2 B3:2 C4:2 D4:2 E4:2 C4:2 E4:2 A4:2 | G4:2 E4:2 C4:2 E4:2 G4:8`,
  },
  higher: {
    chords: 'E E E E E E E E',
    melody: `
      E4:2 F#4:2 G#4:2 A4:2 B4:2 G#4:2 B4:4 | C5:2 G#4:2 C5:4 B4:2 G#4:2 B4:4 |
      E4:2 F#4:2 G#4:2 A4:2 B4:2 G#4:2 B4:4 | C5:2 G#4:2 C5:4 B4:8 |
      E4:2 F#4:2 G#4:2 A4:2 B4:2 G#4:2 B4:4 | C5:2 G#4:2 C5:4 B4:2 G#4:2 B4:4 |
      E4:2 F#4:2 G#4:2 A4:2 B4:2 G#4:2 B4:4 | C5:2 G#4:2 C5:4 B4:8`,
    second: `
      E3:2 F#3:2 G#3:2 A3:2 B3:2 G#3:2 B3:4 | C4:2 G#3:2 C4:4 B3:2 G#3:2 B3:4 |
      E3:2 F#3:2 G#3:2 A3:2 B3:2 G#3:2 B3:4 | C4:2 G#3:2 C4:4 B3:8 |
      E3:2 F#3:2 G#3:2 A3:2 B3:2 G#3:2 B3:4 | C4:2 G#3:2 C4:4 B3:2 G#3:2 B3:4 |
      E3:2 F#3:2 G#3:2 A3:2 B3:2 G#3:2 B3:4 | C4:2 G#3:2 C4:4 B3:8`,
  },
  wild: {
    chords: 'Am Am Am C Am Am Am C',
    melody: `
      A4:2 B4:2 C5:2 D5:2 E5:2 C5:2 E5:4  | D#5:2 B4:2 D#5:4 D5:2 A#4:2 D5:4 |
      A4:2 B4:2 C5:2 D5:2 E5:2 C5:2 E5:2 A5:2 | G5:2 E5:2 C5:2 E5:2 G5:8 |
      A4:2 B4:2 C5:2 D5:2 E5:2 C5:2 E5:4  | D#5:2 B4:2 D#5:4 D5:2 A#4:2 D5:4 |
      A4:2 B4:2 C5:2 D5:2 E5:2 C5:2 E5:2 A5:2 | G5:2 E5:2 C5:2 E5:2 G5:4 A5:4`,
    second: `
      A3:2 B3:2 C4:2 D4:2 E4:2 C4:2 E4:4  | D#4:2 B3:2 D#4:4 D4:2 A#3:2 D4:4 |
      A3:2 B3:2 C4:2 D4:2 E4:2 C4:2 E4:2 A4:2 | G4:2 E4:2 C4:2 E4:2 G4:8 |
      A3:2 B3:2 C4:2 D4:2 E4:2 C4:2 E4:4  | D#4:2 B3:2 D#4:4 D4:2 A#3:2 D4:4 |
      A3:2 B3:2 C4:2 D4:2 E4:2 C4:2 E4:2 A4:2 | G4:2 E4:2 C4:2 E4:2 G4:4 A4:4`,
  },
  // Out of breath: a run and two strokes, twice, and then everybody at once
  strokes: {
    chords: 'Am Am E Am',
    bass: `
      A2:4 r:4 A2:2 r:2 A2:2 r:2    | A2:4 r:4 E2:2 r:2 A2:2 r:2 |
      E2:2 E2:2 E2:2 E2:2 E2:2 E2:2 E2:2 E2:2 | A2:4 r:4 A2:4 r:4`,
    melody: `
      A4:1 B4:1 C5:1 D5:1 E5:2 C5:2 A5:2 r:2 A5:2 r:2 | A4:1 B4:1 C5:1 D5:1 E5:2 C5:2 G#5:2 r:2 A5:2 r:2 |
      A4:1 B4:1 C5:1 D5:1 E5:1 C5:1 A4:1 C5:1 B4:1 C5:1 D5:1 E5:1 G#5:1 E5:1 G#5:1 B5:1 | A5:4 r:4 A4:4 r:4`,
    second: `
      A3:1 B3:1 C4:1 D4:1 E4:2 C4:2 C5:2 r:2 C5:2 r:2 | A3:1 B3:1 C4:1 D4:1 E4:2 C4:2 B4:2 r:2 C5:2 r:2 |
      A3:1 B3:1 C4:1 D4:1 E4:1 C4:1 A3:1 C4:1 B3:1 C4:1 D4:1 E4:1 G#4:1 E4:1 G#4:1 B4:1 | C5:4 r:4 A3:4 r:4`,
  },

  // --- Fugue in G minor, the little one, Johann Sebastian Bach, 1703 to 1707. All 68 bars, and all four voices ------------------

  subject: {
    chords: '- - - - - - - - - - -',
    melody: `
      A4:4 E5:4 C5:6 B4:2 | A4:2 C5:2 B4:2 A4:2 G#4:2 B4:2 E4:4 | A4:2 E4:2 B4:2 E4:2 C5:2 B4:1 A4:1 B4:2 E4:2 |
      A4:2 E4:1 A4:1 B4:2 E4:1 B4:1 C5:2 B4:1 A4:1 B4:1 E4:1 E5:1 D5:1 |
      C5:1 B4:1 A4:1 C5:1 B4:1 A4:1 G#4:1 B4:1 A4:1 E4:1 A4:1 B4:1 C5:1 D5:1 E5:1 F#5:1 |
      G5:1 F#5:1 E5:1 G5:1 F#5:1 E5:1 D#5:1 F#5:1 E5:2 B4:2 E5:2 F#5:2 |
      G5:1 A5:1 G5:1 A5:1 A5:3 G5:1 B5:1 A5:1 B5:1 C6:1 B5:1 A5:1 G5:1 F#5:1 |
      G5:1 B5:1 A5:1 B5:1 D#5:1 B5:1 A5:1 B5:1 E5:1 B5:1 A5:1 B5:1 D#5:1 B5:1 A5:1 B5:1 |
      G5:1 E5:1 D#5:1 E5:1 A5:1 E5:1 D#5:1 E5:1 B5:1 E5:1 D#5:1 E5:1 A5:1 E5:1 D#5:1 E5:1 |
      B4:2 G5:2 A4:2 F#5:2 G4:2 B4:2 E5:2 G5:2 | F5:2 B5:2 r:2 F5:2 E5:2 A5:2 r:2 E5:2`,
    second: `
      r:16 | r:16 | r:16 | r:16 | r:16 | E4:4 B4:4 G4:6 F#4:2 | E4:2 G4:2 F#4:2 E4:2 D#4:2 F#4:2 B3:4 |
      E4:2 B3:2 F#4:2 B3:2 G4:2 F#4:1 E4:1 F#4:2 B3:2 | E4:2 B3:1 E4:1 F#4:2 B3:1 F#4:1 G4:2 F#4:1 E4:1 F#4:1 B3:1 B4:1 A4:1 |
      G4:1 F#4:1 E4:1 G4:1 F#4:1 E4:1 D#4:1 F#4:1 E4:1 B3:1 E4:1 F#4:1 G4:1 A4:1 B4:1 C#5:1 |
      D5:1 C5:1 D5:1 E5:1 D5:1 C5:1 B4:1 D5:1 C5:1 B4:1 C5:1 D5:1 C5:1 B4:1 A4:1 C5:1`,
  },
  pursuit: {
    chords: '- - - - - - - - - -',
    melody: `
      D5:1 C5:1 D5:1 E5:1 D5:1 B5:1 A5:1 B5:1 C5:1 A5:1 G#5:1 A5:1 B4:1 G#5:1 F#5:1 G#5:1 | A5:8 r:8 |
      r:8 C5:1 E5:1 D5:1 E5:1 G#4:1 E5:1 D5:1 E5:1 | A4:1 E5:1 D5:1 E5:1 G#4:1 E5:1 D5:1 E5:1 C5:4 D5:4 |
      E5:4 D5:4 r:2 C5:2 r:2 B4:2 | r:2 E4:2 A4:1 B4:1 C5:1 A4:1 B4:2 E5:2 D#5:2 F#5:2 |
      B5:1 C6:1 B5:1 A5:1 G5:1 F#5:1 E5:1 D#5:1 E5:2 r:2 C6:2 r:2 | F#5:2 r:4 B5:2 C6:1 B5:1 C6:1 B5:1 C6:1 B5:1 C6:1 B5:1 | B5:16 |
      C6:1 B5:1 C6:1 B5:1 C6:1 B5:1 C6:1 B5:1 ~:1 A5:1 B5:1 C6:1 B5:1 A5:1 G5:1 F#5:1`,
    second: `
      B4:2 A4:2 G#4:2 E4:2 A4:4 r:4 | r:2 E4:2 A4:2 B4:2 C5:1 D5:1 C5:1 D5:1 D5:3 C5:1 |
      E5:1 D5:1 E5:1 F5:1 E5:1 D5:1 C5:1 B4:1 E4:2 r:2 D4:2 r:2 | E4:2 r:2 D4:2 r:3 A4:1 G#4:1 A4:1 r:1 A4:1 G#4:1 A4:1 |
      r:1 A4:1 G#4:1 A4:1 r:1 A4:1 G#4:1 A4:1 E4:4 D4:4 | C4:4 r:12 | r:16 | r:16 | r:16 | r:16`,
    third: `
      r:8 A3:4 E4:4 | C4:6 B3:2 A3:2 C4:2 B3:2 A3:2 | G#3:2 B3:2 E3:4 A3:2 E3:2 B3:2 E3:2 |
      C4:2 B3:1 A3:1 B3:2 E3:2 A3:2 E3:1 A3:1 B3:2 E3:1 B3:1 |
      C4:2 B3:1 A3:1 B3:1 E3:1 E4:1 D4:1 C4:1 B3:1 A3:1 C4:1 B3:1 A3:1 G#3:1 B3:1 |
      A3:1 E3:1 A3:1 B3:1 C4:1 D4:1 E4:1 F#4:1 G4:1 F#4:1 E4:1 G4:1 F#4:1 E4:1 D#4:1 F#4:1 |
      E4:2 B3:2 E4:2 F#4:2 G4:1 A4:1 G4:1 A4:1 A4:3 G4:1 |
      B4:1 A4:1 B4:1 C5:1 B4:1 A4:1 G4:1 F#4:1 G4:1 B4:1 A4:1 B4:1 D#4:1 B4:1 A4:1 B4:1 |
      E4:1 B4:1 A4:1 B4:1 D#4:1 B4:1 A4:1 B4:1 G4:1 E4:1 D#4:1 E4:1 A4:1 E4:1 D#4:1 E4:1 |
      B4:1 E4:1 D#4:1 E4:1 A4:1 E4:1 D#4:1 E4:1 G4:2 F#4:1 E4:1 D#4:3 E4:1`,
    bass: `
      r:16 | r:16 | r:16 | r:16 | r:16 | r:8 E3:4 B3:4 | G3:6 F#3:2 E3:2 G3:2 F#3:2 E3:2 | D#3:2 F#3:2 B2:4 E3:2 B2:2 F#3:2 B2:2 |
      G3:2 F#3:1 E3:1 F#3:2 B2:2 E3:2 B2:1 E3:1 F#3:2 B2:1 F#3:1 | G3:2 F#3:1 E3:1 F#3:2 B2:2 E3:2 A2:2 B2:4`,
  },
  descent: {
    chords: '- - - - - - - - - - -',
    melody: `
      G5:8 r:2 E5:2 A5:2 G5:2 | F5:8 ~:2 D5:2 G5:2 F5:2 | E5:4 ~:1 A5:1 G#5:1 A5:1 D5:4 ~:1 C5:1 B4:1 D5:1 |
      C5:1 B4:1 A4:1 C5:1 B4:1 A4:1 G#4:1 B4:1 A4:1 E4:1 F#4:1 G#4:1 A4:1 E4:1 A4:1 B4:1 |
      C5:1 A4:1 C5:1 D5:1 E5:1 B4:1 E5:1 D5:1 C5:6 B4:2 | A4:2 C5:2 B4:2 A4:2 G#4:2 B4:2 E4:4 |
      A4:2 E4:2 B4:2 E4:2 C5:2 B4:1 A4:1 B4:2 E4:2 | A4:2 E4:1 A4:1 B4:2 E4:1 B4:1 C5:2 B4:1 A4:1 B4:1 E4:1 E5:1 D5:1 |
      C5:1 B4:1 A4:1 C5:1 B4:1 A4:1 G#4:1 B4:1 A4:1 C5:1 D5:1 E5:1 F5:1 C5:1 B4:1 A4:1 |
      G#4:1 B4:1 C5:1 D5:1 E5:1 B4:1 A4:1 G4:1 F4:1 A4:1 B4:1 C5:1 D5:1 A4:1 G4:1 F4:1 |
      E4:1 G4:1 A4:1 B4:1 C5:1 E5:1 D5:1 C5:1 B4:1 D5:1 E5:1 F5:1 G5:1 A5:1 G5:1 F5:1`,
    second: `
      r:2 B4:2 E5:2 D5:2 C5:8 | ~:2 A4:2 D5:2 C5:2 B4:8 | ~:4 A4:8 G#4:4 | A4:2 r:14 | r:16 | r:16 | r:16 | r:16 | r:16 | r:16 |
      r:16`,
    third: `
      E4:1 D4:1 E4:1 F#4:1 E4:1 D4:1 C4:1 B3:1 A3:1 G3:1 A3:1 B3:1 A3:1 G3:1 F3:1 E3:1 |
      D4:1 C4:1 D4:1 E4:1 D4:1 C4:1 B3:1 A3:1 G3:1 F3:1 G3:1 A3:1 G3:1 F3:1 E3:1 D3:1 |
      C3:1 C4:1 D4:1 E4:1 F4:4 r:1 B3:1 C4:1 D4:1 E4:4 | A3:4 E4:4 C4:6 B3:2 |
      A3:1 C4:1 B3:1 A3:1 G#3:1 A3:1 F#3:1 G#3:1 A3:1 E3:1 F#3:1 G#3:1 A3:1 E3:1 A3:1 B3:1 |
      C4:1 D4:1 C4:1 D4:1 D4:3 C4:1 E4:1 D4:1 E4:1 F4:1 E4:1 D4:1 C4:1 B3:1 |
      C4:1 E4:1 D4:1 E4:1 G#3:1 E4:1 D4:1 E4:1 A3:1 E4:1 D4:1 E4:1 G#3:1 E4:1 D4:1 E4:1 |
      C4:1 A3:1 G#3:1 A3:1 D4:1 A3:1 G#3:1 A3:1 E4:1 A3:1 G#3:1 A3:1 D4:1 A3:1 G#3:1 A3:1 |
      A3:2 C4:2 D4:1 C4:1 B3:1 D4:1 C4:4 ~:1 E4:1 D4:1 C4:1 | B3:4 ~:1 D4:1 C4:1 B3:1 A3:4 ~:1 C4:1 B3:1 A3:1 |
      G3:6 F#3:2 G3:2 F3:2 E3:2 D3:2`,
    bass: `
      E2:4 r:12 | r:16 | r:16 | r:16 | r:10 A2:2 A3:2 G3:2 | F3:2 r:2 F2:2 r:2 E2:2 E3:2 E3:4 | ~:16 | ~:16 | ~:12 D3:4 |
      ~:4 C3:8 B2:4 | C3:2 B2:2 A2:4 G2:4 r:4`,
  },
  daylight: {
    chords: '- - - - - - - - - - - - -',
    melody: `
      E5:1 G5:1 F5:1 E5:1 D5:1 C5:1 B4:1 D5:1 C5:1 G4:1 A4:1 B4:1 C5:1 D5:1 C5:1 D5:1 |
      E5:1 F#5:1 E5:1 F#5:1 F#5:3 E5:1 G5:1 F5:1 G5:1 A5:1 G5:1 F5:1 E5:1 D5:1 |
      E5:1 G5:1 F5:1 G5:1 B4:1 G5:1 F5:1 G5:1 C5:1 G5:1 F5:1 G5:1 B4:1 G5:1 F5:1 G5:1 |
      E5:1 C5:1 B4:1 C5:1 F5:1 C5:1 B4:1 C5:1 G5:1 C5:1 B4:1 C5:1 F5:1 C5:1 B4:1 C5:1 |
      C5:1 D5:1 E5:1 C5:1 F5:1 E5:1 D5:1 F5:1 E5:1 D5:1 E5:1 F5:1 E5:1 D5:1 C5:1 E5:1 |
      D5:1 C5:1 D5:1 E5:1 D5:1 C5:1 B4:1 D5:1 C5:1 B4:1 C5:1 D5:1 C5:1 B4:1 A4:1 C5:1 | B4:2 G5:2 r:2 A#4:2 A4:2 F5:2 r:2 A4:2 |
      G4:2 E5:2 r:2 G4:2 F4:1 A4:1 D5:1 C5:1 B4:1 A4:1 G4:1 F4:1 |
      E4:1 F4:1 G4:1 A4:1 B4:1 C5:1 D5:1 B4:1 C5:1 G4:1 A4:1 B4:1 C5:1 D5:1 C5:1 D5:1 |
      E5:1 F#5:1 E5:1 F#5:1 F#5:3 E5:1 G5:1 F#5:1 G5:1 A5:1 G5:2 G5:2 | A5:1 G5:1 A5:1 G5:1 A5:1 G5:1 A5:1 G5:1 G5:8 | ~:16 |
      ~:1 F5:1 G5:1 A5:1 D5:3 B5:1 C6:1 B5:1 C6:1 D6:1 C6:1 B5:1 A5:1 G5:1`,
    second: `
      C4:4 G4:4 E4:6 D4:2 | C4:2 E4:2 D4:2 C4:2 B3:2 D4:2 r:2 G4:2 | G4:16 | ~:16 | r:16 | r:16 | r:16 | r:16 | r:16 | r:16 | r:16 |
      r:16 | r:10 G4:2 C5:2 B4:2`,
    third: `
      C3:4 r:6 D4:2 C4:2 B3:2 | A3:8 G3:4 G3:4 | C4:2 G3:2 D4:2 G3:2 E4:2 D4:1 C4:1 D4:2 G3:2 |
      C4:2 G3:1 C4:1 D4:2 G3:1 D4:1 E4:2 D4:1 C4:1 D4:1 G3:1 G4:1 F4:1 |
      E4:1 D4:1 C4:1 E4:1 D4:1 C4:1 B3:1 D4:1 C4:2 A4:2 r:2 A3:2 | B3:2 G4:2 r:2 G3:2 A3:2 G4:2 D4:2 F#4:2 |
      G4:1 F4:1 G4:1 A4:1 G4:1 F4:1 E4:1 G4:1 F4:1 E4:1 F4:1 G4:1 F4:1 E4:1 D4:1 F4:1 |
      E4:1 D4:1 E4:1 F4:1 E4:1 D4:1 C4:1 E4:1 D4:1 C4:1 D4:1 E4:1 D4:1 C4:1 B3:1 D4:1 |
      C4:1 D4:1 E4:1 C4:1 D4:1 E4:1 F4:1 D4:1 E4:1 D4:1 C4:1 D4:1 E4:1 F4:1 E4:1 F4:1 |
      G4:1 A4:1 G4:1 A4:1 A4:3 G4:1 B4:1 A4:1 B4:1 C5:1 B4:1 A4:1 G4:1 F4:1 |
      E4:1 G4:1 F4:1 G4:1 B3:1 G4:1 F4:1 G4:1 C4:1 G4:1 F4:1 G4:1 B3:1 G4:1 F4:1 G4:1 |
      E4:1 C5:1 B4:1 C5:1 F4:1 C5:1 B4:1 C5:1 G4:1 C5:1 B4:1 C5:1 F4:1 C5:1 B4:1 C5:1 | C5:1 E5:1 D5:1 C5:1 B4:1 A4:1 G4:1 F4:1 E4:8`,
    bass: `
      r:16 | r:16 | r:16 | r:16 | r:16 | r:16 | r:16 | r:16 | C3:4 G3:4 E3:6 D3:2 | C3:2 E3:2 D3:2 C3:2 B2:2 D3:2 G2:4 |
      C3:2 G2:2 D3:2 G2:2 E3:2 D3:1 C3:1 D3:2 G2:2 | C3:2 G2:1 C3:1 D3:2 G2:1 D3:1 E3:2 D3:1 C3:1 D3:2 G2:2 |
      E3:2 F3:2 G3:2 G2:2 C3:4 r:4`,
  },
  shadows: {
    chords: '- - - - - - - - -',
    melody: `
      F5:1 E5:1 F5:1 G5:1 F5:1 E5:1 D5:1 C5:1 B5:1 A5:1 B5:1 C6:1 B5:1 A5:1 G5:1 F5:1 |
      E5:1 D5:1 E5:1 F5:1 E5:1 D5:1 C5:1 B4:1 A5:1 G5:1 A5:1 A#5:1 A5:1 G5:1 F5:1 E5:1 |
      D5:1 C#5:1 D5:1 E5:1 D5:1 E5:1 F5:1 D5:1 G5:4 ~:1 A#5:1 A5:1 G5:1 | F5:8 ~:1 D5:1 E5:1 F5:1 G5:1 A5:1 A#5:1 G5:1 |
      C#5:1 D5:1 E5:1 C#5:1 A4:2 r:2 D5:4 A5:4 | F5:6 E5:2 D5:2 F5:2 E5:2 D5:2 | C#5:2 E5:2 A4:4 D5:2 A4:2 E5:2 A4:2 |
      F5:2 E5:1 D5:1 E5:2 A4:2 D5:2 A4:1 D5:1 E5:2 A4:1 E5:1 |
      F5:2 E5:1 D5:1 E5:1 A4:1 A5:1 G5:1 F5:1 E5:1 D5:1 F5:1 E5:1 D5:1 C#5:1 E5:1`,
    second: `
      A4:8 ~:2 D4:2 B4:2 A4:2 | G4:8 ~:2 C4:2 A4:2 G4:2 | F4:8 ~:1 F4:1 E4:1 D4:1 C#4:4 | D4:4 r:6 D4:2 A#4:2 G4:2 |
      ~:4 ~:1 G4:1 F4:1 E4:1 F4:1 E4:1 D4:1 F4:1 E4:1 D4:1 C#4:1 E4:1 |
      D4:1 A3:1 D4:1 E4:1 F4:1 G4:1 F4:1 G4:1 A4:1 F4:1 D4:1 A4:1 A#4:1 G4:1 A4:1 A#4:1 | E4:1 F4:1 E4:1 D4:1 C#4:2 E4:2 A3:8 |
      ~:16 | ~:8 ~:2 A4:2 G4:1 F4:1 E4:1 G4:1`,
    third: `
      E4:2 A3:2 D4:2 C4:2 B3:8 | ~:2 G3:2 C4:2 B3:2 A3:8 | ~:2 F3:2 A#3:2 A3:2 G3:4 A3:4 |
      ~:1 A3:1 B3:1 C#4:1 D4:1 E4:1 F4:1 D4:1 A#3:8 | A3:2 B3:2 C#4:4 D4:2 r:6 | r:16 | r:16 | r:16 | r:16`,
    bass: `
      D3:4 r:4 G2:4 r:4 | C3:4 r:4 F2:4 r:4 | A#2:4 r:4 E2:4 A2:4 | D2:4 r:4 G2:4 r:4 | A2:16 | D2:2 A2:2 D3:2 E3:2 F3:4 G3:4 |
      A3:4 ~:1 A3:1 G3:1 A3:1 F3:1 A3:1 G3:1 A3:1 C#3:1 A3:1 G3:1 A3:1 |
      D3:1 A3:1 G3:1 A3:1 C#3:1 A3:1 G3:1 A3:1 F3:1 D4:1 C#4:1 D4:1 G3:1 D4:1 C#4:1 D4:1 |
      A3:1 D4:1 C#4:1 D4:1 A3:1 C#4:1 B3:1 C#4:1 D3:2 F3:2 G3:2 A3:2`,
  },
  return: {
    chords: '- - - - - - - - - - - - - -',
    melody: `
      D5:1 A5:1 F5:1 A5:1 D5:1 F5:1 A4:1 C5:1 B4:1 D5:1 B4:1 D5:1 G4:1 B4:1 D4:1 F4:1 |
      E4:1 G5:1 E5:1 G5:1 C5:1 E5:1 G4:1 B4:1 A4:1 C5:1 A4:1 C5:1 F4:1 A4:1 C4:1 E4:1 |
      D4:1 F5:1 D5:1 F5:1 B4:1 D5:1 F#4:1 A4:1 G#4:1 B4:1 G#4:1 B4:1 E4:1 G#4:1 B3:1 D4:1 | C4:2 A4:2 B3:2 G#4:2 A4:4 r:4 |
      A4:1 C5:1 B4:1 A4:1 E5:1 B4:1 E4:1 D5:1 C5:1 E5:1 D5:1 C5:1 G5:1 D5:1 G4:1 F5:1 |
      E5:1 G5:1 F5:1 E5:1 A5:1 E5:1 A4:1 G5:1 F#5:1 A5:1 G5:1 F#5:1 B5:1 F#5:1 B4:1 A5:1 | G#5:4 A5:2 B5:2 C6:8 | ~:4 B5:8 A5:4 |
      ~:4 G#5:4 A5:4 r:4 | r:2 E5:2 A5:2 B5:2 C6:1 B5:1 A5:1 B5:1 G#5:1 A5:1 G#5:1 A5:1 |
      B5:1 A5:1 G#5:1 F#5:1 E5:1 D5:1 C5:1 B4:1 C5:1 E5:1 D5:1 E5:1 G#4:1 E5:1 D5:1 E5:1 |
      A4:1 E5:1 D5:1 E5:1 G#4:1 E5:1 D5:1 E5:1 C5:1 A4:1 G#4:1 A4:1 D5:1 A4:1 G#4:1 A4:1 |
      E5:1 A4:1 G#4:1 A4:1 D5:1 A4:1 G#4:1 A4:1 C5:2 A5:2 B4:2 G#5:2 | A5:16`,
    second: `
      F4:4 r:6 D4:2 B3:2 G3:2 | C4:8 ~:2 C4:2 A3:2 F3:2 | B3:8 ~:2 B3:2 G#3:2 E3:2 |
      A3:4 r:4 A3:1 C4:1 B3:1 A3:1 E4:1 B3:1 E3:1 D4:1 | C4:2 E4:2 B3:2 E4:2 ~:2 A4:2 D4:2 G4:2 |
      ~:2 G4:2 E4:2 A4:2 ~:2 A4:2 F#4:2 B4:2 | ~:1 F5:1 E5:1 D5:1 C5:1 E5:1 B4:1 E5:1 A4:1 A#5:1 A5:1 G5:1 A5:1 G5:1 F5:1 E5:1 |
      F5:8 E5:8 | D5:8 C5:1 E5:1 D5:1 C5:1 B4:1 C5:1 A4:1 B4:1 | C5:1 D5:1 C5:1 D5:1 E5:1 F5:1 E5:1 D5:1 C5:2 E5:2 D5:2 C5:2 |
      B4:4 r:2 E4:2 E4:8 | ~:16 | ~:8 ~:2 F4:2 ~:2 E4:2 | E4:16`,
    third: `
      r:2 A3:2 F3:2 D3:2 G3:4 r:4 | r:2 G3:2 E3:2 C3:2 F3:4 r:4 | r:2 F3:2 D3:2 B2:2 E3:4 r:4 |
      A2:1 C3:1 B2:1 A2:1 E3:1 B2:1 E2:1 D3:1 C3:2 E3:2 G#2:2 E3:2 | A3:4 G#3:4 A3:4 B3:4 | C4:4 C#4:4 D4:4 D#4:4 |
      E4:4 F#4:2 G#4:2 A4:4 B4:2 C5:2 | D5:1 A4:1 G4:1 F4:1 D5:1 B4:1 G4:1 B4:1 C4:1 G4:1 F4:1 E4:1 C5:1 A4:1 F4:1 A4:1 |
      B3:1 F4:1 E4:1 D4:1 B4:1 G#4:1 E4:1 G#4:1 A3:1 C4:1 E4:1 A4:1 G#4:1 A4:1 F#4:1 G#4:1 | A4:6 G#4:2 A4:4 B4:2 E4:2 |
      E4:4 r:2 G#3:2 A3:2 r:2 D4:2 r:2 | C4:2 r:2 D4:2 r:2 C4:2 r:2 B3:2 r:2 | A3:2 r:2 B3:2 r:2 A3:2 C4:2 D4:2 B3:2 | C#4:16`,
    bass: `
      D3:4 r:12 | r:16 | r:16 | r:16 | r:16 | r:16 | r:16 | r:16 | r:8 A3:4 E4:4 | C4:6 B3:2 A3:2 C4:2 B3:2 A3:2 |
      G#3:2 B3:2 E3:4 A3:2 E3:2 B3:2 E3:2 | C4:2 B3:1 A3:1 B3:2 E3:2 A3:2 E3:1 A3:1 B3:2 E3:1 B3:1 |
      C4:2 B3:1 A3:1 B3:2 E3:2 A3:2 F3:2 D3:2 E3:2 | A2:16`,
  },

  // --- Toccata in D minor, Johann Sebastian Bach, from the same years: the first notes, as if somebody opened a door ------------------

  // One sixteenth here is half of one in the score
  toccata: {
    chords: '- - - - - - - -',
    melody: `
      E5:1 D5:1 E5:8 r:2 D5:1 C5:1 B4:1 A4:1 | G#4:3 A4:7 r:6 | E4:1 D4:1 E4:8 r:2 B3:2 C4:2 | G#3:3 A3:7 r:6 |
      E3:1 D3:1 E3:8 r:2 D3:1 C3:1 B2:1 A2:1 | G#2:3 A2:7 r:6 | r:4 G#3:2 B3:2 D4:2 F4:2 G#4:2 B4:2 | ~:6 A4:8 r:2`,
    second: `
      E4:1 D4:1 E4:8 r:2 D4:1 C4:1 B3:1 A3:1 | G#3:3 A3:7 r:6 | E3:1 D3:1 E3:8 r:2 B2:2 C3:2 | G#2:3 A2:7 r:6 |
      E3:1 D3:1 E3:8 r:2 D3:1 C3:1 B2:1 A2:1 | G#2:3 A2:7 r:6 | r:8 G#3:8 | F4:6 E4:2 C#4:6 r:2`,
    bass: `
      r:16 | r:16 | r:16 | r:16 | r:16 | r:12 A1:4 | ~:16 | ~:14 r:2`,
  },

  // --- The Old Castle, from Pictures at an Exhibition, Modest Mussorgsky, 1874. A troubadour sings below the walls -------------

  troubadour: {
    meter: 12,
    chords: 'Am Am Am,F Am Dm Am Dm Am Am Am E',
    melody: `
      r:10 E4:2 | A4:12 | ~:2 C5:2 B4:2 A4:2 F4:2 A4:2 | A4:4 E4:2 G4:6 | ~:2 F4:2 E4:2 F4:2 E4:2 D4:2 | E4:2 A3:10 |
      ~:2 B3:2 C4:2 D4:2 C4:2 B3:2 | C4:6 A3:6 | ~:6 r:4 A4:2 | E5:12 | ~:12`,
    second: `
      r:12 | E3:12 | ~:6 F3:6 | E3:12 | ~:6 F3:6 | E3:12 | F3:12 | E3:3 F3:1 E3:2 G3:2 F3:2 E3:2 | D3:3 E3:1 D3:2 F3:2 E3:2 D3:2 |
      C3:4 D3:2 E3:2 D3:2 C3:2 | B2:3 C3:1 B2:2 D3:2 C3:2 B2:2`,
    bass: always('A1:4 A1:2 A1:4 A1:2', 11),
  },
  farther: {
    meter: 12,
    chords: 'Am Am Am,F Am,F F,Dm C A Dm,E Dm,E Am Am',
    melody: `
      A5:2 r:8 E4:2 | A4:12 | ~:2 C5:2 B4:2 A4:2 F4:2 A4:2 | A4:4 E4:2 F4:6 | ~:2 G4:2 A4:2 A#4:2 C5:2 D5:2 | G4:8 A4:2 A#4:2 |
      A4:4 E4:2 A4:4 G4:2 | F4:6 E4:2 D4:2 C4:2 | B3:3 C4:1 B3:2 D4:2 C4:2 B3:2 | C4:6 A3:6 | ~:4 r:8`,
    second: `
      C3:6 A2:6 | E3:12 | ~:6 F3:6 | E3:6 A3:6 | ~:6 F3:6 | E3:12 | C#3:12 | D3:6 E3:6 | F3:6 E3:6 | ~:12 | ~:10 r:2`,
    bass: always('A1:4 A1:2 A1:4 A1:2', 11),
  },
  memory: {
    meter: 12,
    chords: 'A#,Gm A#,Gm A#,D# D# Dm Am,Dm E E Am',
    melody: `
      F5:4 F5:2 G5:3 F5:1 E5:2 | F5:4 F5:2 G5:3 F5:1 E5:2 | F5:6 D#5:6 | A#5:8 A5:2 G5:2 | F5:6 A5:6 |
      G5:6 F5:6 | E5:6 D5:4 C5:2 | B4:3 C5:1 B4:2 D5:2 C5:2 B4:2 | C5:6 A4:4 r:2`,
    second: `
      F3:6 G3:6 | F3:6 G3:6 | F3:6 G3:6 | ~:12 | A3:6 F3:6 | G3:6 A3:6 | E3:12 | G#3:12 | A3:10 r:2`,
    bass: always('A1:4 A1:2 A1:4 A1:2', 9),
  },

  // --- The Great Gate of Kiev, from Pictures at an Exhibition as well: for a new high score ------------------------------------

  gate: {
    chords: 'C G C,Am G C G,Em C G,Em C G C,Am G F Am,F C Dm G,Am Am,F C D Em',
    melody: `
      C5:16 | D5:16 | E5:8 C5:4 E5:4 | D5:8 G4:8 | E5:4 G5:4 D5:4 C5:4 | B4:8 G4:8 | E5:4 G5:4 D5:4 C5:4 | B4:8 G4:8 |
      C5:16 | D5:16 | E5:8 C5:4 E5:4 | D5:8 G4:8 | C6:4 C6:4 B5:4 G5:4 | A5:4 A5:4 F5:4 A5:4 | G5:8 F5:4 E5:4 |
      D5:16 | G5:8 A5:8 | C5:4 C5:4 B4:4 A4:4 | G4:8 F4:4 E4:4 | D4:16 | G4:16`,
    second: `
      G4:16 | B4:16 | C5:8 A4:4 C5:4 | B4:8 D4:8 | C5:4 G4:4 D4:4 C4:4 | G4:8 E4:8 | C5:4 G4:4 D4:4 C4:4 | G4:8 E4:8 |
      G4:16 | B4:16 | C5:8 A4:4 C5:4 | B4:8 D4:8 | F5:8 F5:8 | C5:16 | C5:12 r:4 |
      A4:16 | D5:8 E5:8 | E4:8 F4:8 | C4:12 r:4 | C4:16 | E4:16`,
  },

  // --- The funeral march from the sonata opus 35, Frédéric Chopin, 1839: for the end of a game --------------------------------

  funeral: {
    chords: 'Am,F Am,F Am,F Am,F',
    melody: `
      A3:4 A3:3 A3:1 A3:8 | C4:3 B3:1 B3:3 A3:1 A3:3 G#3:1 A3:4 | A3:4 A3:3 A3:1 A3:8 | C4:3 B3:1 B3:3 A3:1 A3:3 G#3:1 A3:4`,
    second: `
      E3:8 F3:8 | E3:8 F3:8 | E3:8 F3:8 | E3:8 F3:4 E3:4`,
  },
};
