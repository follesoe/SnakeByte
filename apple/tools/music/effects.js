/**
 * What is heard when something happens: wood, fruit and small bells, from the same instruments as the music.
 *
 * Everything with a pitch is in C. The game plays it faster or slower, so that it is in the key of the music that goes on.
 */

import * as play from './studio.js';

const { RATE, Track } = play;

/** Something short, dry in the middle of the room: the game has a hall of its own for it. `top` is how loud it may get. */
function effect(seconds, top, perform) {
  const track = new Track(seconds, 9);
  perform(track);
  const { left, right } = track;
  const mono = left.map((x, i) => (x + right[i]) / 2);
  const most = mono.reduce((loudest, x) => Math.max(loudest, Math.abs(x)), 0);
  const end = 0.02 * RATE;
  return Int16Array.from(mono, (x, i) => (x / most) * top * Math.min(1, (mono.length - i) / end) * 32000);
}

const marimba = (track, note, at, loud = 1, hard = 0.6) => play.marimba(track, { note, at, loud, hard });
const hit = play.drum;
/** The lid of a jar, or an apple out of nowhere: a tone that jumps up */
function pop(track, at, { from = 260, to = 760, seconds = 0.055, loud = 1 }) {
  const start = Math.round(at * RATE);
  let phase = 0;
  for (let i = 0; i < seconds * RATE; i++) {
    const done = i / (seconds * RATE);
    phase += (2 * Math.PI * from * (to / from) ** done) / RATE;
    const x = Math.sin(phase) * Math.sin(Math.PI * Math.min(1, done * 1.02)) ** 0.7 * loud * 0.6;
    track.left[start + i] += x;
    track.right[start + i] += x;
  }
}

export const EFFECTS = {
  /** Teeth through the skin, and juice */
  bite: () => effect(0.24, 0.7, (track) => {
    pop(track, 0.012, { from: 210, to: 620, seconds: 0.06, loud: 0.9 });
    hit(track, 'slap', 0, 0.5);
    hit(track, 'shaker', 0.03, 1);
    hit(track, 'snap', 0.058, 0.55);
    hit(track, 'shaker', 0.075, 0.7);
  }),
  /** The note of an apple. The first one is low, and the tenth two octaves higher. */
  note: () => effect(1.3, 0.62, (track) => {
    marimba(track, 60, 0, 1, 0.55);
    play.kalimba(track, { note: 60, at: 0.004, loud: 0.45 });
    play.glockenspiel(track, { note: 72, at: 0.004, loud: 0.16 });
  }),
  /** Three blocks slide away, and it is open */
  gate: () => effect(2.1, 0.8, (track) => {
    ['low', 'low', 'block'].forEach((what, i) => hit(track, what, 0.075 * i, 0.9 - 0.1 * i));
    hit(track, 'soft', 0.23, 0.8);
    [55, 60, 64, 67, 72, 76].forEach((note, i) => {
      marimba(track, note, 0.23 + 0.062 * i, 0.6 + 0.06 * i, 0.6);
      play.glockenspiel(track, { note: note + 12, at: 0.235 + 0.062 * i, loud: 0.18 + 0.04 * i });
    });
    for (const note of [60, 67, 72]) play.steelpan(track, { note, at: 0.62, loud: 0.3 });
  }),
  /** Oh no, and three more fall down */
  late: () => effect(1.25, 0.72, (track) => {
    play.voice(track, { note: 55, at: 0, length: 0.13, loud: 0.8, mouth: 'ah', to: 'oo' });
    play.voice(track, { note: 49, at: 0.21, length: 0.24, loud: 0.9, mouth: 'ah', to: 'oo', from: 52 });
    marimba(track, 43, 0, 0.6, 0.4);
    marimba(track, 37, 0.21, 0.7, 0.4);
    [0, 1, 2].forEach((i) => {
      pop(track, 0.58 + 0.13 * i, { from: 300 + 70 * i, to: 850 + 160 * i, seconds: 0.05, loud: 0.9 });
      hit(track, 'conga', 0.6 + 0.13 * i, 0.35);
    });
  }),
  /** Into the blocks, and some of them come down */
  crash: () => effect(1.35, 0.95, (track) => {
    hit(track, 'kick', 0, 1);
    hit(track, 'tom', 0, 0.8);
    hit(track, 'slap', 0, 0.8);
    [[0.1, 'block', 0.8], [0.17, 'low', 0.9], [0.225, 'block', 0.55], [0.32, 'low', 0.65], [0.36, 'block', 0.4], [0.47, 'low', 0.4], [0.53, 'low', 0.25], [0.57, 'low', 0.16]].forEach(([at, what, loud]) => hit(track, what, at, loud));
    [60, 56, 51].forEach((note, i) => marimba(track, note, 0.14 + 0.13 * i, 0.5, 0.35));
    marimba(track, 44, 0.55, 0.75, 0.3);
  }),
  /** Up the stairs, a little faster with every step */
  climb: () => effect(2.7, 0.6, (track) => {
    let at = 0;
    [48, 50, 52, 55, 57, 60, 62, 64, 67, 69, 72, 74, 76].forEach((note, i) => {
      marimba(track, note, at, 0.6 + 0.025 * i, 0.5);
      play.guitar(track, { note: note - 12, at, length: 0.14, loud: 0.4, bright: 0.3 });
      hit(track, i % 2 ? 'low' : 'block', at, 0.22);
      at += 0.185 * 0.95 ** i;
    });
    play.glockenspiel(track, { note: 79, at, loud: 0.4 });
    marimba(track, 79, at, 0.7);
  }),
  /** Not a scratch */
  perfect: () => effect(2.5, 0.8, (track) => {
    [[0, [60, 64]], [0.13, [64, 67]], [0.26, [67, 72]], [0.52, [72, 76, 79]]].forEach(([at, notes], i) => notes.forEach((note) => {
      play.steelpan(track, { note, at, loud: i === 3 ? 0.75 : 0.55 });
      marimba(track, note - 12, at, 0.5, 0.7);
    }));
    [84, 88, 91, 96].forEach((note, i) => play.glockenspiel(track, { note, at: 0.52 + 0.055 * i, loud: 0.3 }));
    hit(track, 'soft', 0.52, 0.9);
    [0, 0.26, 0.52, 0.78, 0.91].forEach((at, i) => hit(track, 'clap', at, [0.35, 0.35, 0.6, 0.4, 0.5][i]));
  }),
  /** The way down, and good night */
  over: () => effect(3.4, 0.78, (track) => {
    [[0, [69, 60, 57]], [0.34, [67, 59, 55]], [0.68, [65, 57, 53]], [1.08, [64, 55, 48]]].forEach(([at, notes], i) => {
      notes.forEach((note, n) => {
        marimba(track, note, at, n ? 0.5 : 0.85, 0.35);
        play.guitar(track, { note: note - 12, at: at + 0.012 * n, length: i === 3 ? 1.6 : 0.32, loud: 0.45, bright: 0.25 });
      });
      hit(track, 'soft', at, i === 3 ? 0.8 : 0.4);
    });
    play.kalimba(track, { note: 72, at: 1.5, loud: 0.4 });
    play.kalimba(track, { note: 76, at: 1.68, loud: 0.32 });
  }),
  tick: () => effect(0.09, 0.32, (track) => hit(track, 'block', 0, 1)),
  /** Here we go */
  start: () => effect(1.7, 0.8, (track) => {
    [55, 60, 62, 64, 67].forEach((note, i) => marimba(track, note, 0.05 * i, 0.55 + 0.05 * i, 0.6));
    for (const note of [48, 60, 64, 67, 72]) marimba(track, note, 0.3, 0.7, 0.7);
    play.steelpan(track, { note: 72, at: 0.3, loud: 0.6 });
    hit(track, 'soft', 0.3, 0.4);
    hit(track, 'snap', 0.3, 0.5);
  }),
};
