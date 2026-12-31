// The notes that only the Xbox plays, written as in ../../megadrive/tools/score.js, but in the keys that they were composed in.
// All of these pieces are much older than any copyright. What is written here are the notes only; who plays them is in music.js.

const again = (bar, times) => Array(times).fill(bar).join(' ');

/** One note and then another one over and over */
const over = (first, second, times = 11) => `${first}:1 ${again(`${second}:1`, times)}`;

/** An even row of sixteenths */
const row = (notes) => notes.split(' ').map((note) => `${note}:1`).join(' ');

/** Sixteenths, and :t for the third of a beat. A beat then has 12 parts instead of 4 */
const fine = (text) => text.replace(/:(\d+|t)/g, (_, length) => `:${length === 't' ? 4 : length * 3}`);
const thirds = (notes) => notes.split(' ').map((note) => `${note}:t`).join(' ');

// Bars that come more than once in the finale From the New World
const TURNING = thirds('E5 F#5 G5 D5 B4 D5 E5 F#5 G5 D5 B4 D5');
const WALKING = 'E3:2 r:2 B2:2 r:2 E3:2 r:2 B2:2 r:2';
const CLIMBING = 'E2:2 r:2 F#2:2 r:2 G2:2 r:2 A2:2 r:2';
const STAMPING = 'D3:2 r:2 D3:3 D3:1 D3:4 r:4';

export const SCORES = {
  // --- Summer, from The Four Seasons, Antonio Vivaldi, 1725: the storm at the end ---------------------------------------------

  // Thunder. It stops, and nobody dares to move
  thunder: {
    meter: 12,
    chords: 'Gm F D# D - Dm Cm A# A -',
    melody: `
      ${over('G4', 'G3')} | ${over('F4', 'G3')} | ${over('D#4', 'G3')} | ${over('D4', 'G3', 7)} G3:2 r:2 | r:12 |
      ${over('D5', 'D4')} | ${over('C5', 'D4')} | ${over('A#4', 'D4')} | ${over('A4', 'D4', 7)} D4:2 r:2 |
      r:1 ${row('D5 C5 A#4 A4 G4 F#4 E4 D4 C4 A#3 A3')}`,
    bass: `
      ${over('G3', 'G2')} | ${over('F3', 'G2')} | ${over('D#3', 'G2')} | ${over('D3', 'G2', 7)} G2:2 r:2 | r:12 |
      ${over('D4', 'D3')} | ${over('C4', 'D3')} | ${over('A#3', 'D3')} | ${over('A3', 'D3', 7)} D3:2 r:2 | r:12`,
  },
  // The rain falls down the scales
  rain: {
    meter: 12,
    chords: 'Gm Gm Cm Cm D# D# Gm Gm Gm',
    melody: `
      ${over('G3', 'G3')} | ${row('G3 G5 F5 D#5 D5 C5 A#4 A4 G4 F4 D#4 D4')} | ${over('C4', 'C4')} |
      ${row('C4 A#5 A5 G5 F5 D#5 D5 C5 A#4 A4 G4 F4')} | ${over('D#4', 'D#4')} |
      ${row('D#4 D6 C6 A#5 A5 G5 F#5 E5 D5 C5 A#4 A4')} | ${over('G4', 'G4')} |
      ${row('G4 D6 C6 A#5 A5 G5 F#5 E5 D5 C5 A#4 A4')} | ${over('G4', 'G4')}`,
    bass: `
      ${again('G2:2', 6)} | ${again('G2:2', 6)} | ${again('C3:2', 6)} | ${again('C3:2', 6)} | ${again('D#3:2', 6)} | ${again('D#3:2', 6)} |
      ${again('G3:2', 6)} | ${again('G3:2', 6)} | ${again('G3:2', 6)}`,
  },
  // And the wind takes it up again
  wind: {
    meter: 12,
    chords: 'Gm D D Gm D D D Gm D Gm Gm Gm',
    melody: `
      ${again(row('D5 G4 G4 G4'), 3)} | ${row('D4 A4 A#4 C5 D5 E5 F#5 G5')} A5:2 r:2 | r:1 ${row('A4 A#4 C5 D5 E5 F#5 G5')} A5:2 r:2 |
      r:1 ${row('A#4 C5 D5 D#5 F#5 G5 A5')} A#5:2 r:2 | r:1 ${row('D5 E5 F#5 G5 A5 A#5 C6')} D6:2 r:2 |
      r:1 ${row('D5 E5 F#5 G5 A5 A#5 C6')} D6:2 r:2 | r:1 ${row('A4 A#4 C5 D5 E5 F#5 G5')} A5:2 r:2 |
      r:1 ${row('A#4 C5 D5 D#5 F#5 G5 A5')} A#5:2 r:2 | r:1 ${row('D5 E5 F#5 G5 A5 A#5 C6')} D6:2 r:2 |
      ${again(row('A#5 G5 D5 A#4'), 3)} | ${again(row('D5 A#4 G4 D4'), 3)} | ${again(row('G4 D4 A#3 G3'), 3)}`,
    bass: `
      ${again('G3:1', 4)} D4:1 ${again('G3:1', 3)} D4:1 ${again('G3:1', 3)} | ${again(row('D3 D4'), 6)} | ${again(row('D3 C4'), 6)} |
      ${again(row('D3 A#3'), 6)} | ${again(row('D3 A3'), 6)} | ${again(row('D3 D4'), 6)} | ${again(row('D3 C4'), 6)} |
      ${again(row('D3 A#3'), 6)} | ${again(row('D3 A3'), 6)} | ${again('G2:2', 6)} | ${again('G2:2', 6)} | ${again('G2:2', 6)}`,
  },
  // Up into another key
  gust: {
    meter: 12,
    chords: 'G Cm A Dm Dm A Dm A',
    melody: `
      ${again(row('G4 B4'), 6)} | ${again(row('G4 C5'), 6)} | ${again(row('G4 C#5'), 6)} | ${again(row('A4 D5'), 6)} |
      ${again(row('A4 D5'), 6)} | ${again(row('A4 C#5'), 6)} | ${row('D5 D4 E4 F4 G4 A4 B4 C#5 D5 A4 B4 C#5')} |
      ${row('D5 E5 F5 G5 A5 D5 E5 F5 G5 A5 B5 C#6')}`,
    bass: `
      ${again(row('G2 G3'), 6)} | ${again(row('C3 C4'), 6)} | ${again(row('A2 A3'), 6)} | ${again(row('D3 D4'), 6)} |
      ${again(row('A2 A3'), 6)} | ${again(row('A2 A3'), 6)} | D3:4 r:8 | r:12`,
  },
  // Between the two halves of the storm. This is not by Vivaldi
  eye: {
    meter: 12,
    chords: 'Gm Gm D# D# Cm Cm D D',
    melody: `
      D5:8 A#4:4 | A4:4 A#4:4 G4:4 | G4:12 | A#4:8 G4:4 | D#5:8 C5:4 | D5:4 C5:4 A#4:4 | A4:12 | F#4:4 A4:4 D5:4`,
    bass: `
      G2:12 | ~:12 | D#2:12 | ~:12 | C3:12 | ~:12 | D3:12 | D2:12`,
  },

  // --- Sonata "quasi una fantasia", opus 27 number 2, Ludwig van Beethoven, 1801, which others called Moonlight. This is not the
  // --- quiet beginning but the end of it, presto agitato, bars 1 to 64 --------------------------------------------------------

  // Up the tower, and two blows at the top
  presto: {
    chords: 'C#m C#m G# G# C# C# F#m A',
    melody: `
      r:1 ${row('G#2 C#3 E3 G#3 C#3 E3 G#3 C#4 E3 G#3 C#4 E4 G#3 C#4 E4')} | ${row('G#4 C#4 E4 G#4 C#5 E4 G#4 C#5 E5 G#4 C#5 E5')} G#5:2 G#5:2 |
      r:1 ${row('G#2 C3 D#3 G#3 C3 D#3 G#3 C4 D#3 G#3 C4 D#4 G#3 C4 D#4')} | ${row('G#4 C4 D#4 G#4 C5 D#4 G#4 C5 D#5 G#4 C5 D#5')} G#5:2 G#5:2 |
      r:1 ${row('C#3 F3 G#3 C#4 F3 G#3 C#4 F4 G#3 C#4 F4 G#4 C#4 F4 G#4')} | ${row('C#5 F4 G#4 C#5 F5 G#4 C#5 F5 G#5 C#5 F5 G#5')} C#6:2 C#6:2 |
      r:1 ${row('C#3 F#3 A3 C#4 C#4 F#4 A4 C#5 C#5 F#5 A5')} C#6:2 C#6:2 | r:1 ${row('C#3 E3 G3 C#4 C#4 E4 G4 C#5 C#5 E5 G5')} C#6:2 C#6:2`,
    bass: 'C#2:16 | C#2:16 | C2:16 | C2:16 | B1:16 | B1:16 | A1:16 | A1:16',
  },
  // It stands on one note and shakes
  pedal: {
    chords: 'G# G# G# G# G# G#',
    melody: `
      C6:2 ${row('G#4 G#5 G#4 G#5 A#4 G#5 C5 G#5 C#5 G#5 D#5 G#5 C5 G#5')} | ${row('D#5 G#5 C#5 G#5 F#5 G#5 E5 G#5 D#5 G#5 C#5 G#5 C5 G#5 A4 G5')} |
      ${row('G#4 G#5 G#4 G#5 G#4 G#5 A#4 G#5 C5 G#5 C#5 G#5 D#5 G#5 C5 G#5')} | ${row('D#5 G#5 C#5 G#5 F#5 G#5 E5 G#5 D#5 G#5 C#5 G#5 C5 G#5 A4 G5')} |
      ${again(row('G#4 G#5 A4 G5'), 4)} | G#5:4 G#3:12`,
    second: `
      G#3:2 C4:2 C4:2 C#4:2 D#4:2 E4:2 F#4:2 D#4:2 | F#4:2 E4:2 A4:2 G#4:2 F#4:2 E4:2 D#4:2 C#4:2 |
      C4:2 C4:2 C4:2 C#4:2 D#4:2 E4:2 F#4:2 D#4:2 | F#4:2 E4:2 A4:2 G#4:2 F#4:2 E4:2 D#4:2 C#4:2 |
      ${again('C4:2 C#4:2', 4)} | C4:4 r:12`,
    bass: 'G#1:16 | G#1:16 | G#1:16 | G#1:16 | G#1:16 | G#1:4 G#1:12',
  },
  // Up again, but to another place
  turning: {
    chords: 'C#m C#m A#o A#o D# D#',
    melody: `
      r:1 ${row('G#2 C#3 E3 G#3 C#3 E3 G#3 C#4 E3 G#3 C#4 E4 G#3 C#4 E4')} | ${row('G#4 C#4 E4 G#4 C#5 E4 G#4 C#5 E5 E5 G#5 C#6')} E6:2 E6:2 |
      r:1 ${row('E3 G3 C#4 E4 G3 C#4 E4 G4 C#4 E4 G4 C#5 E4 G4 C#5')} | ${row('E5 G4 C#5 E5 G5 C#5 E5 G5 C#6 E5 G5 C#6')} E6:2 E6:2 |
      r:1 ${row('D#3 A#3 C#4 D#4 A#3 C#4 D#4 A#4 C#4 D#4 A#4 C#5 D#4 A#4 C#5')} | ${row('D#5 A#4 C#5 D#5 A#5 C#5 D#5 A#5 C#6 A#5 D#5 C#5 A#5 D#5 C#5 A#4')}`,
    bass: 'C#2:16 | C#2:16 | A#1:16 | A#1:16 | G2:16 | G2:16',
  },
  // The song in the middle of the storm
  longing: {
    chords: 'G#m D# G#m D# G#m D# G#m D# G#,C#m F#,B E,A D#,G#m',
    melody: `
      B4:4 D#5:8 B4:3 G#4:1 | G#4:4 G4:8 D#5:3 G4:1 | A#4:4 G#4:8 D#5:3 G#4:1 | B4:4 A#4:8 D#5:3 A#4:1 |
      B4:2 D#5:4 D#5:4 D#5:2 B4:2 G#4:2 | G#4:2 G4:4 G4:4 G4:2 D#5:2 G4:2 | A#4:2 G#4:4 G#4:4 G#4:2 D#5:2 G#4:2 |
      B4:2 A#4:4 A#4:4 A#4:2 D#5:2 A#4:2 | C5:8 C#5:8 | A#4:1 B4:1 A#4:1 G#4:1 B4:12 | G#4:8 A4:8 | G4:1 G#4:1 G4:1 F4:1 G#4:12`,
    bass: 'G#1:16 | A#1:16 | B1:16 | G1:16 | G#1:16 | A#1:16 | B1:16 | G1:16 | F#2:8 E2:8 | E2:4 D#2:12 | D2:8 C#2:8 | C#2:4 B1:12',
  },
  // One blow and one run, and another one
  running: {
    chords: 'A A A G#m,D# E,A A A A A,Fo G#m,D#',
    melody: `
      A5:9 ${row('E5 F#5 G#5 A5 B5 C#6 B5')} | ${again(row('A5 E5 F#5 G#5 A5 B5 C#6 B5'), 2)} | ${row('A5 E5 F#5 G#5 A5 B5 C#6 D6 E6 D#6 E6 D#6 E6 C#6 B5 A5')} |
      G#5:8 ${again('A#5:1 B5:1', 3)} G#5:1 A#5:1 | G#5:4 A4:5 ${row('E4 F#4 G#4 A4 B4 C#5 B4')} | ${again(row('A4 E4 F#4 G#4 A4 B4 C#5 B4'), 2)} |
      ${again(row('A4 E4 F#4 G#4 A4 B4 C#5 B4'), 2)} | ${row('A4 E4 F#4 G#4 A4 B4 C#5 D5 E5 F#5 G#5 A5 B5 C#6 D6 D#6')} | E6:8 G#5:8 | B5:8 G5:8`,
    bass: `
      A1:12 r:4 | A1:4 r:4 A1:4 r:4 | A1:4 A1:4 A1:4 A1:4 | D#2:8 D#2:8 | E2:4 A1:8 r:4 | r:4 A1:4 r:4 A1:4 |
      r:2 A1:2 r:2 A1:2 r:2 A1:2 r:2 A1:2 | A1:4 r:12 | C#2:8 D2:8 | D#2:8 D#2:8`,
  },
  // It hammers at the gate
  hammer: {
    chords: 'G#m D# G#m D# G#m,C#m G#m,D# G#m D# G#m D# G#m,C#m G#m,D# G#m,A G#m,D#',
    melody: `
      G#4:2 ${again('B4:2', 5)} A#4:2 G#4:2 | G4:2 ${again('D#5:2', 7)} | D#5:2 ${again('B4:2', 5)} A#4:2 G#4:2 | G4:2 ${again('D#5:2', 7)} |
      D#5:2 D#5:2 D#5:2 B4:2 r:2 E5:2 E5:2 C#5:2 | r:2 D#5:2 D#5:2 B4:2 r:2 D#5:2 D#5:2 A#4:2 |
      B4:2 ${again('B5:2', 5)} A#5:2 G#5:2 | G5:2 ${again('E6:2', 5)} D#6:2 C#6:2 | B5:2 ${again('B5:2', 5)} A#5:2 G#5:2 | G5:2 ${again('E6:2', 5)} D#6:2 C#6:2 |
      B5:2 B5:2 B5:2 D#6:2 r:2 C#6:2 C#6:2 E6:2 | r:2 B5:2 B5:2 D#6:2 r:2 A#5:2 A#5:2 D#6:2 |
      r:2 B5:2 B5:2 D#6:2 r:2 A5:2 A5:2 C#6:2 | r:2 G#5:2 G#5:2 B5:2 r:2 G5:2 G5:2 A#5:2`,
    second: `
      B3:2 ${again('D#4:2', 7)} | D#4:2 ${again('G4:2', 5)} G#4:2 A#4:2 | B4:2 ${again('D#4:2', 7)} | D#4:2 ${again('G4:2', 5)} G#4:2 A#4:2 |
      B4:2 B4:2 B4:2 G#4:2 r:2 C#5:2 C#5:2 G#4:2 | r:2 B4:2 B4:2 G#4:2 r:2 A#4:2 A#4:2 G4:2 |
      G#4:2 ${again('D#5:2', 5)} C#5:2 B4:2 | A#4:2 ${again('G5:2', 7)} | G#5:2 ${again('D#5:2', 5)} C#5:2 B4:2 | A#4:2 ${again('G5:2', 7)} |
      G#5:2 G#5:2 G#5:2 B5:2 r:2 G#5:2 G#5:2 C#6:2 | r:2 G#5:2 G#5:2 B5:2 r:2 G5:2 G5:2 A#5:2 |
      r:2 D#5:2 D#5:2 G#5:2 r:2 C#5:2 C#5:2 E5:2 | r:2 B4:2 B4:2 D#5:2 r:2 A#4:2 A#4:2 C#5:2`,
    bass: `
      G#1:16 | D#2:16 | G#1:16 | D#2:16 | G#1:8 C#2:8 | D#2:8 D#2:8 | G#1:16 | D#2:16 | G#1:16 | D#2:16 | G#1:8 C#2:8 | D#2:8 D#2:8 |
      B1:8 C#2:8 | D#2:8 D#2:8`,
  },
  // The gate holds, and it begins again
  holding: {
    chords: 'G#m D# G#m D# G#m,D# G#m,D# G#m G#',
    melody: `
      G#5:12 B4:3 G#4:1 | G4:4 D#5:4 D#5:4 D#5:4 | D#5:12 B5:3 G#5:1 | G5:4 D#6:4 D#6:4 D#6:4 | D#6:8 D#6:8 | D#6:8 D#6:8 |
      ${again(row('B3 G#4 D#4 G#4'), 4)} | ${again(row('C4 F#4 D#4 F#4'), 4)}`,
    bass: again('G#1:16 |', 8).slice(0, -1),
  },

  // --- The last movement of the symphony From the New World, Antonín Dvořák, 1893. As in the score, up to the clarinet, with
  // --- one line of it left out ------------------------------------------------------------------------------------------------

  // Two notes next to each other, and again, and faster
  semitones: {
    meter: 48,
    chords: '- - - - - - - D# B',
    melody: fine(`
      B3:6 C4:2 r:8 | B3:6 C4:2 r:8 | B3:4 C4:2 r:2 B3:4 C4:2 r:2 | B4:2 C5:1 r:1 B4:2 C#5:1 r:1 B4:2 D#5:1 r:1 B4:2 E5:1 r:1 |
      B4:2 F#5:1 r:1 B4:2 G5:1 r:1 B4:2 A5:1 r:1 B4:2 A#5:1 r:1 | B5:4 C6:2 r:2 B5:4 C6:2 r:2 | B5:4 C#6:2 r:2 B5:4 D#6:2 r:2 |
      r:4 D#5:4 D#5:4 D#5:4 | ${again('D#5:1 E5:1', 8)}`),
    bass: fine(`
      B2:6 C3:2 r:8 | B2:6 C3:2 r:8 | B2:4 C3:2 r:2 B2:4 C3:2 r:2 | B2:2 C3:1 r:1 B2:2 C#3:1 r:1 B2:2 D#3:1 r:1 B2:2 E3:1 r:1 |
      B2:2 F#3:1 r:1 B2:2 G3:1 r:1 B2:2 A3:1 r:1 B2:2 A#3:1 r:1 | B3:4 G3:2 r:2 B3:4 F#3:2 r:2 | B3:4 E3:2 r:2 B3:4 D#3:2 r:2 |
      r:4 D#3:4 C#3:4 C#3:4 | C3:2 B2:2 C3:2 B2:2 C3:2 B2:2 C4:2 B3:2`),
  },
  // The tune that everybody knows. The bass are the strokes of the strings
  world: {
    meter: 48,
    chords: 'Em Am Em,Bm Em Em Am Em,B Em',
    melody: fine(`
      E4:8 F#4:4 G4:4 | F#4:6 E4:2 E4:8 | E4:8 D4:4 B3:2 D4:2 | E4:12 E4:4 |
      E4:8 F#4:4 G4:4 | F#4:6 E4:2 E4:8 | E4:4 G4:t E4:t G4:t B4:4 B3:4 | E4:10 r:6`),
    bass: fine(`
      E3:4 r:12 | A2:4 r:12 | E3:4 r:4 B2:4 r:4 | E3:4 r:12 |
      E3:4 r:12 | A2:4 r:12 | G2:4 r:4 F#2:4 r:4 | E2:2 E3:2 E3:2 E3:2 E3:2 r:6`),
  },
  reply: {
    meter: 48,
    chords: 'Em G G,D B Em G G,D B',
    melody: fine(`
      B4:8 C5:4 D5:4 | C5:6 B4:2 B4:8 | B4:8 A4:4 G4:2 A4:2 | B4:12 B4:4 |
      B4:8 C5:4 D5:4 | C5:6 B4:2 B4:8 | B4:8 A4:4 G4:2 A4:2 | B4:12 B4:4`),
    bass: fine(
      again('B3:4 A3:4 G3:4 F#3:4 | G3:8 A3:4 B3:4 | B3:4 C4:4 D4:4 E4:2 C4:2 | B3:4 A3:2 F#3:2 B3:4 B2:4 |', 2).slice(0, -1),
    ),
  },
  // An octave higher, and then it cannot get away from three notes
  crest: {
    meter: 48,
    chords: 'Em Am Em,G Em Em C,G Am,B Am,B Am,B Am,B',
    melody: fine(`
      E5:8 F#5:4 G5:4 | F#5:6 E5:2 E5:8 | E5:8 D5:4 B4:2 D5:2 | E5:12 E5:4 | E5:8 F#5:4 G5:4 | A5:6 G5:1 A5:1 B5:8 |
      G5:1 F#5:1 E5:6 F#5:4 D#5:4 | G5:1 F#5:1 E5:6 F#5:4 D#5:4 | ${again('G5:1 F#5:1 E5:2 F#5:2 D#5:2', 2)} |
      G5:1 F#5:1 E5:2 F#5:2 D#5:2 F#5:2 D#5:2 F#4:2 D#4:2`),
    bass: fine(`
      E3:8 r:8 | A2:8 r:8 | E3:4 r:2 E3:2 G3:4 r:2 G3:2 | E3:8 r:4 G3:2 E3:2 | E3:8 r:4 E3:4 | C3:8 G2:8 |
      A2:8 A2:4 B2:4 | A2:8 A2:4 B2:4 | ${again('A2:4 A2:2 B2:2', 2)} | A2:4 A2:2 B2:2 A2:2 B2:2 A2:2 B2:2`),
  },
  // Three notes on every beat
  chase: {
    meter: 48,
    chords: 'Em Em,G D Em Em,G B,Em',
    melody: fine(`
      ${TURNING} | ${thirds('E5 F#5 G5')} D6:3 C6:1 B5:3 G5:1 F#5:3 E5:1 | ${thirds('D5 F#5 E5 D5 F#5 E5 D5 F#5 A5 D6 A5 F#5')} |
      ${TURNING} | ${thirds('E5 F#5 G5')} D6:3 C6:1 B5:3 A5:1 G5:3 F#5:1 | ${thirds('E5 F#5 G5 F#5 B5 B4 E5 F#5 G5')} E5:2 r:2`),
    bass: fine(`
      ${WALKING} | ${CLIMBING} | ${STAMPING} | ${WALKING} | ${CLIMBING} | B2:2 r:2 B2:2 r:2 E3:2 r:2 ${thirds('E3 G3 A3')}`),
  },
  whirl: {
    meter: 48,
    chords: 'Em Em,B Em Em,B',
    melody: fine(
      again(`${thirds('B5 C6 D6 C6 G5 C6 B5 C6 B5 A5 G5 A5')} | ${thirds('G5 F#5 G5 F#5 E5 F#5 E5 F#5 E5 D#5 F#5 B5')} |`, 2).slice(0, -1),
    ),
    bass: fine(again('B3:2 r:2 B2:2 r:10 |', 4).slice(0, -1)),
  },
  // Higher and higher, and then it falls asleep
  flight: {
    meter: 48,
    chords: 'Em Em,G D Em C Bm C#o C#o C#o',
    melody: fine(`
      ${TURNING} | ${thirds('E5 F#5 G5')} D6:3 C6:1 B5:3 G5:1 F#5:3 E5:1 | ${thirds('D5 F#5 E5 D5 F#5 E5 D5 D6 B5 A5 G5 F#5')} |
      ${TURNING} | ${thirds('E5 F#5 G5')} E6:3 C6:1 B5:3 A5:1 G5:3 E5:1 | ${thirds('F#5 B5 D6')} F#6:3 E6:1 D6:3 C6:1 B5:3 F#5:1 |
      ${thirds('G5 A#5 E6')} G6:3 E6:1 ${thirds('E5 G5 A#5')} E6:3 C#6:1 | ${thirds('C#5 E5 G5')} A#5:3 G5:1 ${thirds('G4 A#4 C#5')} E5:3 C#5:1 |
      ${again('E5:3 C#5:1', 4)}`),
    bass: fine(`
      ${WALKING} | ${CLIMBING} | ${STAMPING} | ${WALKING} | E3:16 | D3:16 | C#3:2 r:2 C#3:4 r:4 A#2:4 | r:4 G2:4 r:4 G2:4 | G2:16`),
  },
  // The clarinet, and the cellos answer
  lull: {
    meter: 48,
    chords: 'D D G G D D G G B Em D G G,B C G D',
    melody: fine(`
      E5:12 D5:4 | A5:4 F#5:4 D5:4 C5:4 | C5:4 B4:4 D5:8 | ~:12 D5:4 | E5:12 D5:4 | A5:4 F#5:4 D5:4 C5:4 | C5:4 B4:4 D5:8 | ~:12 D5:4 |
      C5:12 B4:4 | B4:12 E5:4 | E5:12 D5:4 | D5:16 | ~:8 D#5:8 | E5:8 F5:4 E5:4 | G5:8 B4:8 | D5:16`),
    second: fine(`
      ${again(`r:16 | r:16 | r:12 ${thirds('D3 G3 B3')} | D4:3 B3:1 D4:3 A3:1 D4:2 G3:2 r:4 |`, 2)}
      r:4 ${thirds('D#3 F#3 G3')} A3:3 F#3:1 A3:3 F#3:1 | r:4 ${thirds('E3 G3 B3')} E4:4 r:4 | r:4 ${thirds('F#3 A3 B3')} C4:3 A3:1 C4:3 A3:1 |
      r:4 ${thirds('G3 B3 D4')} G4:4 r:4 | ${thirds('B3 D4 G4')} B4:4 D#4:6 B3:2 | C4:4 C3:4 r:4 C3:4 |
      r:4 ${thirds('D3 G3 B3')} D4:3 B3:1 D4:3 D3:1 | r:4 ${thirds('D3 F#3 A3')} D4:3 B3:1 D4:3 D3:1`),
  },
};
