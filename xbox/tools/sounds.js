/**
 * Makes everything there is to hear: sounds.js FOLDER writes one file with 16 bit stereo for each tune in music.js, and all
 * the effects one after the other as 16 bit mono, effects.pcm. In front of the effects is how many samples each one has.
 */

import { mkdirSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { isMainThread, Worker, workerData } from 'node:worker_threads';
import * as band from './band.js';
import { TUNES } from './music.js';

const RATE = 22050; // of the effects

// --- The effects, in the order of ../src/sound.hpp --------------------------------------------------------------------

/** Something to put sounds on top of each other. Times are in seconds, pitches in Hz. */
class Tape {
  constructor(seconds) {
    this.samples = new Float32Array(Math.round(seconds * RATE));
    this.seed = 12345;
  }

  each(at, value) {
    for (let i = Math.floor(at * RATE); i < this.samples.length; i++) this.samples[i] += value(i / RATE - at);
  }

  /** Slides from one pitch to another and dies away. */
  tone(at, { from, to = from, slide = 1, fade, loud, attack = 0.004 }) {
    let phase = 0;
    this.each(at, (t) => {
      phase += (to + (from - to) * Math.exp(-t / slide)) / RATE;
      return Math.sin(phase * 2 * Math.PI) * Math.exp(-t / fade) * Math.min(1, t / attack) * loud;
    });
  }

  /** Noise between two pitches. */
  noise(at, { low, high, fade, loud, attack = 0.002 }) {
    const up = 1 - Math.exp((-2 * Math.PI * high) / RATE);
    const down = 1 - Math.exp((-2 * Math.PI * low) / RATE);
    let above = 0;
    let below = 0;
    this.each(at, (t) => {
      this.seed = (Math.imul(this.seed, 1664525) + 1013904223) | 0;
      above += (this.seed / 2 ** 31 - above) * up;
      below += (above - below) * down;
      return (above - below) * Math.exp(-t / fade) * Math.min(1, t / attack) * loud;
    });
  }

  /** Metal: tones that do not belong together. */
  metal(at, { pitch, fade, loud }) {
    [1, 2.32, 3.11, 4.25, 5.43, 6.79].forEach((times, i) => {
      this.tone(at, { from: pitch * times, fade: fade / (1 + 0.5 * i), loud: loud / (1 + i), attack: 0.001 });
    });
  }

  /** What the band in band.js plays, which has more than twice as many samples a second. */
  play(perform, room = 0.35) {
    const seconds = this.samples.length / RATE;
    const mix = new band.Mix(seconds, { hall: { seconds: 1.8, dark: 4000 } });
    const track = mix.track(5);
    perform(track);
    mix.add(track, { db: -20, hall: room });
    band.cut(mix.dry, { above: 9500 });
    const { left, right } = mix.finish({ db: -18, wrap: false }).sides;
    this.each(0, (t) => {
      const place = t * band.RATE;
      const i = Math.min(left.length - 2, place | 0);
      const between = (side) => side[i] + (side[i + 1] - side[i]) * (place - i);
      return (between(left) + between(right)) * 0.5;
    });
  }

  take(loudest) {
    const { samples } = this;
    const top = samples.reduce((most, value) => Math.max(most, Math.abs(value)), 0);
    return Int16Array.from(samples, (value, i) => (value / top) * loudest * Math.min(1, (samples.length - i) / 400) * 32000);
  }
}

const EFFECTS = {
  /** Two bites through the skin */
  bite() {
    const tape = new Tape(0.32);
    tape.noise(0, { low: 900, high: 6000, fade: 0.018, loud: 1 });
    tape.tone(0, { from: 420, to: 150, slide: 0.03, fade: 0.05, loud: 0.8 });
    tape.noise(0.075, { low: 600, high: 4200, fade: 0.028, loud: 0.8 });
    tape.tone(0.075, { from: 300, to: 110, slide: 0.03, fade: 0.06, loud: 0.6 });
    return tape.take(0.75);
  },
  /** Bars that go down into the stone, link by link */
  gate() {
    const tape = new Tape(1.3);
    tape.noise(0, { low: 40, high: 260, fade: 0.6, loud: 2.2, attack: 0.08 });
    for (let i = 0; i < 6; i++) tape.metal(0.05 + 0.1 * i, { pitch: 310 + 23 * (i % 3), fade: 0.07, loud: 0.35 });
    tape.tone(0.68, { from: 120, to: 42, slide: 0.05, fade: 0.2, loud: 1.5 });
    tape.metal(0.68, { pitch: 180, fade: 0.3, loud: 0.5 });
    return tape.take(0.9);
  },
  /** A bell, and it is not a friendly one */
  late() {
    const tape = new Tape(1.6);
    for (const at of [0, 0.36]) {
      tape.metal(at, { pitch: 196, fade: 0.6, loud: 0.8 });
      tape.tone(at, { from: 233, fade: 0.5, loud: 0.5 });
    }
    return tape.take(0.7);
  },
  /** Against the wall, and what falls out of it */
  crash() {
    const tape = new Tape(1);
    tape.tone(0, { from: 190, to: 38, slide: 0.05, fade: 0.22, loud: 2, attack: 0.001 });
    tape.noise(0, { low: 100, high: 2600, fade: 0.09, loud: 1.4, attack: 0.001 });
    for (let i = 0; i < 7; i++) tape.noise(0.12 + 0.075 * i, { low: 700, high: 3600, fade: 0.012, loud: 0.6 / (1 + 0.4 * i) });
    return tape.take(1);
  },
  climb() {
    const tape = new Tape(1.4);
    tape.noise(0, { low: 300, high: 1700, fade: 0.5, loud: 0.35, attack: 0.35 });
    [220, 261.6, 329.6, 440, 523.3].forEach((from, i) => tape.tone(0.09 * i, { from, fade: 0.4, loud: 0.5 }));
    return tape.take(0.6);
  },
  /** The whole band stands up */
  perfect() {
    const tape = new Tape(2.6);
    tape.play((track) => {
      [48, 52, 55, 60, 64].forEach((note, i) => {
        band.strings(track, { note, at: 0.1 * i, length: 1.5 - 0.1 * i, loud: 0.8, attack: 0.015, release: 0.25, accent: 1.2 });
        band.bell(track, { note: note + 24, at: 0.1 * i, loud: 0.5 });
      });
      for (const note of [48, 55, 64]) band.choir(track, { note, at: 0.4, length: 1.1, loud: 1.6, attack: 0.1, release: 0.3 });
      band.bass(track, { note: 24, at: 0.4, length: 1.1, loud: 0.7 });
      band.drum(track, 'boom', 0.4, 0.8);
      band.drum(track, 'crash', 0.4, 0.3);
    });
    return tape.take(0.8);
  },
  /** Four steps down into the dark */
  over() {
    const tape = new Tape(4.2);
    tape.play((track) => {
      const chords = [[45, 48, 52], [43, 47, 50], [41, 45, 48], [40, 44, 47]];
      chords.forEach((chord, i) => {
        const at = 0.5 * i;
        const length = i === 3 ? 1.5 : 0.46;
        for (const note of chord) {
          band.strings(track, { note, at, length, loud: 0.8, attack: 0.03, release: 0.3, accent: 0.8, bright: 0.8 });
          band.choir(track, { note, at, length, loud: 1.2, mouth: 'oh', attack: 0.06, release: 0.35 });
        }
        band.bass(track, { note: chord[0] - 12 - (chord[0] > 43 ? 12 : 0), at, length, loud: 0.7 });
        band.drum(track, i === 3 ? 'boom' : 'low', at, i === 3 ? 1 : 0.6);
      });
    }, 0.45);
    return tape.take(0.8);
  },
  tick() {
    const tape = new Tape(0.09);
    tape.metal(0, { pitch: 1150, fade: 0.018, loud: 0.8 });
    return tape.take(0.35);
  },
  start() {
    const tape = new Tape(1.8);
    tape.tone(0, { from: 160, to: 41, slide: 0.12, fade: 0.6, loud: 1.8 });
    tape.noise(0, { low: 60, high: 420, fade: 0.4, loud: 1.6, attack: 0.02 });
    tape.metal(0.02, { pitch: 523, fade: 0.6, loud: 0.4 });
    tape.metal(0.1, { pitch: 784, fade: 0.7, loud: 0.25 });
    return tape.take(0.9);
  },
};

const write = (folder, name, ...parts) => writeFileSync(`${folder}/${name}.pcm`, Buffer.concat(parts.map(({ buffer }) => Buffer.from(buffer))));

if (isMainThread) {
  const folder = process.argv[2];
  mkdirSync(folder, { recursive: true });
  const effects = Object.values(EFFECTS).map((make) => make());
  // a band for each tune, all at the same time. The effects are written last, because the Makefile looks at how old they are
  const tunes = Object.keys(TUNES).map(
    (name) =>
      new Promise((done, failed) => {
        new Worker(fileURLToPath(import.meta.url), { workerData: { folder, name } }).on('error', failed).on('exit', done);
      }),
  );
  await Promise.all(tunes);
  write(folder, 'effects', Uint32Array.from(effects, ({ length }) => length), ...effects);
  console.log(`effects.pcm: ${effects.length} effects`);
} else {
  const { folder, name } = workerData;
  const { samples, over } = TUNES[name]();
  if (over) throw new Error(`${name}: ${over} samples are too loud`);
  write(folder, name, samples);
  console.log(`${name}.pcm: ${(samples.length / 2 / band.RATE).toFixed(1)} s`);
}
