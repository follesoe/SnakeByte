/**
 * The instruments of Snake Summit. There are no recordings and no samples: every tone is calculated, so all of it belongs to the game.
 *
 * A note is counted in semitones from C in octave 0, as in the scores: A4 is 57. Times are in seconds. A `Track` is what one player
 * does from the beginning to the end, and `Mix` puts them into a room together; both come from the band of the Xbox.
 */

import { Mix, RATE, Track, cut } from '../../../xbox/tools/band.js';

export { Mix, RATE, Track, cut };

const TURN = 2 * Math.PI;
export const hertz = (note) => 440 * 2 ** ((note - 57) / 12);
const clamp = (x, low, high) => Math.min(high, Math.max(low, x));

/** The same accidents every time. */
export class Dice {
  constructor(seed = 1) {
    this.state = (Math.imul(seed, 2654435761) >>> 0) || 1;
  }
  /** 0 to 1 */
  next() {
    let x = this.state;
    x ^= x << 13;
    x ^= x >>> 17;
    x ^= x << 5;
    this.state = x >>> 0;
    return this.state / 4294967296;
  }
  /** -1 to 1 */
  both() {
    return this.next() * 2 - 1;
  }
}

/** Lets low, middle or high tones through, and can be turned while it works. */
export class Filter {
  constructor(hz = 1000, q = 0.707) {
    this.one = 0;
    this.two = 0;
    this.set(hz, q);
  }
  set(hz, q = 0.707) {
    const g = Math.tan((Math.PI * clamp(hz, 10, RATE * 0.45)) / RATE);
    this.k = 1 / q;
    this.a1 = 1 / (1 + g * (g + this.k));
    this.a2 = g * this.a1;
    this.a3 = g * this.a2;
  }
  low(x) {
    const v3 = x - this.two;
    const v1 = this.a1 * this.one + this.a2 * v3;
    const v2 = this.two + this.a2 * this.one + this.a3 * v3;
    this.one = 2 * v1 - this.one;
    this.two = 2 * v2 - this.two;
    this.band = v1;
    return v2;
  }
  middle(x) {
    this.low(x);
    return this.band * this.k;
  }
  high(x) {
    const low = this.low(x);
    return x - this.k * this.band - low;
  }
}

/** One note, made in a buffer of its own and then put on the track, `pan` from left to right, -1 to 1. */
function put(track, { at, seconds, pan = 0 }, render) {
  const start = Math.round(at * RATE);
  const out = new Float32Array(Math.max(1, Math.round(seconds * RATE)));
  render(out);
  const left = Math.cos(((pan + 1) * Math.PI) / 4) * Math.SQRT2;
  const right = Math.sin(((pan + 1) * Math.PI) / 4) * Math.SQRT2;
  for (let i = 0; i < out.length && start + i < track.length; i++) {
    if (start + i < 0) continue;
    track.left[start + i] += out[i] * left;
    track.right[start + i] += out[i] * right;
  }
}

/** Makes the loudest moment of a note as loud as it should be. */
function even(out, loud) {
  const top = out.reduce((most, x) => Math.max(most, Math.abs(x)), 1e-6);
  for (let i = 0; i < out.length; i++) out[i] *= loud / top;
}

/** Tones that ring and die away, each with [times the pitch, how loud, seconds until it is a third as loud, seconds until it is there]. */
function ring(out, hz, modes, gain, dice) {
  for (const [times, loud, fade, bloom = 0] of modes) {
    const f = hz * times;
    if (f > RATE * 0.45) continue;
    const step = (TURN * f) / RATE;
    const keep = Math.exp(-1 / (fade * RATE));
    const phase = dice ? dice.next() * 0.6 : 0;
    // a tone out of the one before, which is quicker than asking for the sine each time
    const twice = 2 * Math.cos(step);
    let a = Math.sin(phase - step);
    let b = Math.sin(phase - 2 * step);
    let level = loud * gain;
    const until = Math.min(out.length, Math.ceil(fade * 9 * RATE));
    for (let i = 0; i < until; i++) {
      const x = twice * a - b;
      b = a;
      a = x;
      out[i] += x * level * (bloom ? 1 - Math.exp(-i / (bloom * RATE)) : Math.min(1, i / 40));
      level *= keep;
    }
  }
}

/** A wooden or metal head on something that rings */
function strike(out, dice, { hz, q = 1, fade, loud }) {
  const filter = new Filter(hz, q);
  const until = Math.min(out.length, Math.ceil(fade * 8 * RATE));
  for (let i = 0; i < until; i++) out[i] += filter.middle(dice.both()) * loud * Math.exp(-i / RATE / fade) * Math.min(1, i / 12);
}

// --- Struck and plucked --------------------------------------------------------------------------------------------------------

/** Rosewood bars. The second tone of a marimba is tuned two octaves above the first one. `hard` is the head of the mallet, 0 to 1. */
export function marimba(track, { note, at, loud = 1, pan = 0, hard = 0.45, long = 1 }) {
  const hz = hertz(note);
  const fade = long * 0.26 * (262 / hz) ** 0.55;
  put(track, { at, seconds: fade * 8, pan: pan + (note - 60) * 0.012 }, (out) => {
    ring(out, hz, [[1, 1, fade], [3.98, 0.12 + 0.36 * hard, fade / 3.2], [9.9, 0.02 + 0.16 * hard, fade / 9], [1.004, 0.18, fade * 1.3]], loud * 0.5, track.dice);
    strike(out, track.dice, { hz: Math.min(5200, hz * 4.4), q: 0.8, fade: 0.005, loud: loud * (0.1 + 0.32 * hard) });
  });
}

/** Tongues of steel on a small box */
export function kalimba(track, { note, at, loud = 1, pan = 0 }) {
  const hz = hertz(note);
  const fade = 0.42 * (262 / hz) ** 0.4;
  put(track, { at, seconds: fade * 7, pan }, (out) => {
    ring(out, hz, [[1, 1, fade], [2.003, 0.13, fade * 0.7], [5.42, 0.16, fade / 7], [10.7, 0.05, fade / 14]], loud * 0.5, track.dice);
    strike(out, track.dice, { hz: 1900, q: 1.4, fade: 0.006, loud: loud * 0.25 });
  });
}

/** An oil drum from Trinidad. The octave comes a moment after the first tone, and all of it shimmers. */
export function steelpan(track, { note, at, loud = 1, pan = 0 }) {
  const hz = hertz(note);
  const fade = 0.44 * (392 / hz) ** 0.35;
  put(track, { at, seconds: fade * 7, pan }, (out) => {
    ring(out, hz, [
      [1, 0.9, fade], [1.0045, 0.3, fade * 1.1], [2, 0.62, fade * 0.8, 0.011], [2.009, 0.24, fade * 0.7, 0.015],
      [3.01, 0.22, fade * 0.42, 0.006], [4.03, 0.2, fade * 0.3, 0.004], [5.6, 0.07, fade * 0.16], [7.9, 0.04, fade * 0.1],
    ], loud * 0.42, track.dice);
    strike(out, track.dice, { hz: 2400, q: 0.7, fade: 0.004, loud: loud * 0.22 });
  });
}

/** Small bars of steel */
export function glockenspiel(track, { note, at, loud = 1, pan = 0, long = 1 }) {
  const hz = hertz(note);
  const fade = long * 0.55 * (1047 / hz) ** 0.4;
  put(track, { at, seconds: fade * 6, pan }, (out) => {
    ring(out, hz, [[1, 1, fade], [2.76, 0.32, fade * 0.35], [5.4, 0.16, fade * 0.14], [8.9, 0.06, fade * 0.07]], loud * 0.4, track.dice);
    strike(out, track.dice, { hz: 6500, q: 0.8, fade: 0.002, loud: loud * 0.2 });
  });
}

/** A string that is plucked with a finger: a corner that runs around it and gets rounder each time. `steel` and `body` make the instrument. */
export function guitar(track, { note, at, length, loud = 1, pan = 0, bright = 0.5, body = 190, long = 1, place = 0.18 }) {
  const hz = hertz(note);
  const { dice } = track;
  put(track, { at, seconds: Math.min(length + 0.25, 3.2), pan }, (out) => {
    const way = RATE / hz;
    const line = new Float32Array(Math.ceil(way) + 4);
    const soft = new Filter(Math.max(900, hz * (2 + 12 * bright * (0.6 + 0.4 * loud))), 0.6);
    const first = Math.floor(way);
    // a finger pulls the string into a corner, which is mostly its first tone, and scratches a little when it lets go
    const pulled = Float32Array.from({ length: first }, (_, i) => {
      const x = i / first;
      return (x < place ? x / place : (1 - x) / (1 - place)) - 0.5;
    });
    const mean = pulled.reduce((sum, x) => sum + x, 0) / first;
    for (let i = 0; i < first; i++) line[i] = pulled[i] - mean + soft.low(dice.both()) * (0.1 + 0.4 * bright);
    const keep = 0.001 ** (1 / (hz * long * (2.6 * (220 / hz) ** 0.35)));
    const stretch = 0.5 - 0.42 * bright * Math.min(1, hz / 1200 + 0.55);
    // half a sample is lost in the middle of two
    const real = way - stretch;
    const whole = Math.floor(real);
    const part = real - whole;
    const box = [new Filter(body, 2.4), new Filter(body * 2.15, 2)];
    let place2 = first % line.length;
    let old = 0;
    let level = 1;
    const size = line.length;
    for (let i = 0; i < out.length; i++) {
      const read = (place2 - whole + 2 * size) % size;
      const x = line[read] + (line[(read + size - 1) % size] - line[read]) * part;
      const y = (x * (1 - stretch) + old * stretch) * keep;
      old = x;
      line[place2] = y;
      place2 = (place2 + 1) % size;
      if (i / RATE > length) level *= 0.9988;
      out[i] = (y + box[0].middle(y) * 0.8 + box[1].middle(y) * 0.45) * level * loud * 0.85;
    }
    for (let i = 0; i < 60; i++) out[i] *= i / 60;
    even(out, 0.62 * loud);
  });
}

// --- Blown and sung ------------------------------------------------------------------------------------------------------------

const MOUTHS = { oo: [[350, 2.2, 1], [850, 4, 0.42], [2500, 7, 0.09]], ah: [[740, 2.5, 1], [1180, 4, 0.7], [2750, 7, 0.24]], eh: [[520, 2.5, 1], [1850, 6, 0.42], [2600, 7, 0.22]] };

/** A voice that is cut out of a song and played on keys. */
export function voice(track, { note, at, length, loud = 1, pan = 0, from, mouth = 'oo', to = mouth, slide = 0.035 }) {
  const hz = hertz(note);
  const start = from === undefined ? hz * 2 ** (-1.5 / 12) : hertz(from);
  const { dice } = track;
  for (const side of [-1, 1]) {
    put(track, { at: at + (side + 1) * 0.004, seconds: length + 0.2, pan: clamp(pan + side * 0.35, -1, 1) }, (out) => {
      const shapes = MOUTHS[mouth].map(([f, q, l], i) => ({ filter: new Filter(f, q), a: f, b: MOUTHS[to][i][0], q, la: l, lb: MOUTHS[to][i][2] }));
      const wobble = dice.next() * TURN;
      let phase = dice.next();
      let level = 0;
      for (let i = 0; i < out.length; i++) {
        const t = i / RATE;
        const f = (hz + (start - hz) * Math.exp(-t / slide)) * (1 + 0.007 * Math.sin(TURN * 5.1 * t + wobble) * clamp((t - 0.15) / 0.3, 0, 1)) * (1 + side * 0.0028);
        phase += f / RATE;
        phase -= Math.floor(phase);
        level += t < length ? (1 - level) * 0.0014 : -level * 0.0007;
        const x = saw(phase, f / RATE) + dice.both() * 0.035;
        const open = clamp(t / 0.12, 0, 1);
        if (i % 32 === 0) for (const s of shapes) s.filter.set(s.a + (s.b - s.a) * open, s.q);
        let y = 0;
        for (const s of shapes) y += s.filter.middle(x) * (s.la + (s.lb - s.la) * open);
        out[i] = y * level;
      }
      // some notes lie better in a mouth than others
      even(out, 0.4 * loud);
    });
  }
}

// --- Out of the synthesizer ----------------------------------------------------------------------------------------------------

/** What makes a corner in a wave less sharp, so that it does not whistle */
function corner(phase, step) {
  if (phase < step) {
    const x = phase / step;
    return x + x - x * x - 1;
  }
  if (phase > 1 - step) {
    const x = (phase - 1) / step;
    return x * x + x + x + 1;
  }
  return 0;
}
const saw = (phase, step) => 2 * phase - 1 - corner(phase, step);
const pulse = (phase, step, width) => (phase < width ? 1 : -1) + corner(phase, step) - corner((phase + 1 - width) % 1, step);

/** Two saws behind a filter that shuts at once: the short, round tone of house music */
export function pluck(track, { note, at, length = 0.2, loud = 1, pan = 0, bright = 0.5, fade = 0.09, sharp = 1.4, wide = 0.25 }) {
  const hz = hertz(note);
  const { dice } = track;
  for (const side of [-1, 1]) {
    put(track, { at, seconds: length + 0.45, pan: clamp(pan + side * wide, -1, 1) }, (out) => {
      const filter = new Filter(800, sharp);
      const steps = [hz * (1 + side * 0.0022), hz * (1 - side * 0.0031)].map((f) => f / RATE);
      const phases = steps.map(() => dice.next());
      let under = dice.next() * TURN;
      let level = 1;
      for (let i = 0; i < out.length; i++) {
        const t = i / RATE;
        if (i % 16 === 0) filter.set(Math.min(16000, hz * 1.1 + 180 + (700 + 7600 * bright) * Math.exp(-t / fade)), sharp);
        let x = 0;
        for (let n = 0; n < 2; n++) {
          phases[n] = (phases[n] + steps[n]) % 1;
          x += saw(phases[n], steps[n]);
        }
        under += (TURN * hz) / RATE;
        if (t > length) level *= 0.99975;
        out[i] = (filter.low(x) * 0.34 + Math.sin(under) * 0.3) * level * Math.exp(-t / (fade * 5)) * Math.min(1, i / 60) * loud * 0.55;
      }
    });
  }
}

/** Chords like a warm wind: five saws for each note on each side. `open` is how far the filter is open at the beginning and at the end. */
export function pad(track, { notes, at, length, loud = 1, open = [900, 900], attack = 0.25, release = 0.35, sharp = 0.75 }) {
  const { dice } = track;
  for (const side of [-1, 1]) {
    put(track, { at, seconds: length + release * 4, pan: side * 0.8 }, (out) => {
      const filter = new Filter(open[0], sharp);
      const waves = notes.flatMap((note) => [-0.11, -0.055, 0.012, 0.06, 0.105].map((off) => ({ step: hertz(note + off + side * 0.02) / RATE, phase: dice.next() })));
      const gain = (loud * 0.28) / Math.sqrt(waves.length);
      for (let i = 0; i < out.length; i++) {
        const t = i / RATE;
        if (i % 32 === 0) filter.set(open[0] * (open[1] / open[0]) ** Math.min(1, t / length), sharp);
        let x = 0;
        for (const wave of waves) {
          wave.phase += wave.step;
          if (wave.phase >= 1) wave.phase -= 1;
          x += saw(wave.phase, wave.step);
        }
        out[i] = filter.low(x) * gain * (t < length ? 1 - Math.exp(-t / attack) : (1 - Math.exp(-length / attack)) * Math.exp(-(t - length) / release));
      }
    });
  }
}

/** The deepest tone. `growl` gives it overtones, without which the small loudspeaker of a telephone would not play it at all. */
export function sub(track, { note, at, length, loud = 1, growl = 0.4, from, slide = 0.03, punch = 0 }) {
  const hz = hertz(note);
  const start = from === undefined ? hz : hertz(from);
  put(track, { at, seconds: length + 0.12 }, (out) => {
    const filter = new Filter(500 + 1500 * growl, 0.8);
    let phase = 0;
    let level = 0;
    for (let i = 0; i < out.length; i++) {
      const t = i / RATE;
      const f = (hz + (start - hz) * Math.exp(-t / slide)) * (1 + punch * Math.exp(-t / 0.02));
      phase += f / RATE;
      phase -= Math.floor(phase);
      level += t < length ? (1 - level) * 0.006 : -level * 0.0012;
      const round = Math.sin(TURN * phase);
      const rough = filter.low(Math.tanh(round * 2.6 + saw(phase, f / RATE) * 0.9));
      out[i] = (round * 0.8 + rough * growl * 0.75) * level * loud * 0.6;
    }
  });
}

/** What a game console of 1985 had: square waves, a triangle with sixteen steps. `arp` are the steps of a chord, one after the other. */
export function chip(track, { note, at, length, loud = 1, pan = 0, width = 0.25, fade = 0.35, arp, rate = 48, tremble = 0, triangle = false }) {
  put(track, { at, seconds: length + 0.03, pan }, (out) => {
    let phase = 0;
    for (let i = 0; i < out.length; i++) {
      const t = i / RATE;
      const step = arp ? arp[Math.floor(t * rate) % arp.length] : 0;
      const f = hertz(note + step + (t > 0.2 ? tremble * 0.25 * Math.sin(TURN * 6 * t) : 0));
      phase += f / RATE;
      phase -= Math.floor(phase);
      const x = triangle ? Math.round((4 * Math.abs(phase - 0.5) - 1) * 7.5) / 7.5 : pulse(phase, f / RATE, width);
      // sixteen steps of loudness, sixty times a second
      const now = Math.floor(t * 60) / 60;
      const level = triangle ? 1 : Math.round(15 * (0.35 + 0.65 * Math.exp(-now / fade))) / 15;
      out[i] = x * level * loud * 0.3 * Math.min(1, i / 30) * (t > length ? Math.max(0, 1 - (t - length) / 0.03) : 1);
    }
  });
}

/**
 * The bass of the console, and the whole reason why it dances: a square and a saw behind a filter that bites and lets go, a deep tone
 * under them, and all of it a little too loud for its wire. That gives it overtones, and so a telephone plays it too.
 */
export function fat(track, { note, at, length, loud = 1, growl = 0.5, fade = 0.09, drive = 1.3 }) {
  const hz = hertz(note);
  put(track, { at, seconds: length + 0.05 }, (out) => {
    const filter = new Filter(900, 1.15);
    const gain = 1 / Math.tanh(drive);
    let phase = 0;
    let level = 0;
    for (let i = 0; i < out.length; i++) {
      const t = i / RATE;
      const f = hz * (1 + 0.5 * Math.exp(-t / 0.006));
      const step = f / RATE;
      phase += step;
      phase -= Math.floor(phase);
      if (i % 16 === 0) filter.set(hz * 2.2 + 240 + 700 * growl + (900 + 2600 * growl) * Math.exp(-t / fade), 1.15);
      level += t < length ? (1 - level) * 0.012 : -level * 0.004;
      const rough = filter.low(pulse(phase, step, 0.5) * 0.6 + saw((phase * 2) % 1, step * 2) * 0.3 * growl);
      out[i] = Math.tanh((Math.sin(TURN * phase) * 1.15 + rough * (0.36 + 0.3 * growl)) * drive) * gain * level * (0.72 + 0.28 * Math.exp(-t / 0.12)) * loud * 0.5;
    }
  });
}

/** A bell in a tower. Its own tone is an octave above the one that hums under it, and there is a minor third in it. */
export function knell(track, { note, at, loud = 1, pan = 0 }) {
  put(track, { at, seconds: 4, pan }, (out) => {
    ring(out, hertz(note), [[0.5, 0.55, 1.5], [1, 0.7, 0.9], [1.19, 0.45, 0.8], [1.5, 0.22, 0.55], [2, 0.6, 0.6], [2.52, 0.16, 0.35], [3.01, 0.2, 0.28], [4.1, 0.14, 0.18], [5.4, 0.08, 0.1]], loud * 0.3, track.dice);
    strike(out, track.dice, { hz: 1500, q: 0.8, fade: 0.008, loud: loud * 0.3 });
  });
}

// --- Drums ---------------------------------------------------------------------------------------------------------------------

function noise(out, dice, { from = 0, low, high, q = 0.7, attack = 0.001, fade, loud }) {
  const under = new Filter(low, q);
  const over = new Filter(high, q);
  const start = Math.round(from * RATE);
  for (let i = start; i < out.length; i++) {
    const t = (i - start) / RATE;
    if (t > fade * 9 + attack) break;
    out[i] += over.low(under.high(dice.both())) * loud * Math.min(1, t / attack) * Math.exp(-Math.max(0, t - attack) / fade);
  }
}

function skin(out, { from, to, slide, fade, loud, drive = 0 }) {
  let phase = 0;
  for (let i = 0; i < out.length; i++) {
    const t = i / RATE;
    phase += (TURN * (to + (from - to) * Math.exp(-t / slide))) / RATE;
    const x = Math.sin(phase) * Math.exp(-t / fade) * Math.min(1, i / 24);
    out[i] += (drive ? Math.tanh(x * (1 + drive)) / Math.tanh(1 + drive) : x) * loud;
  }
}

const DRUMS = {
  // deep and round, for four on the floor
  kick: [0.6, (out, dice, loud) => {
    skin(out, { from: 190, to: 49, slide: 0.026, fade: 0.17, loud: 0.95 * loud, drive: 0.9 });
    noise(out, dice, { low: 1200, high: 5200, fade: 0.004, loud: 0.5 * loud });
  }],
  // harder: a knock that a small loudspeaker plays, on a floor that a large one feels
  punch: [0.6, (out, dice, loud) => {
    skin(out, { from: 340, to: 50, slide: 0.019, fade: 0.2, loud: 0.92 * loud, drive: 2.4 });
    skin(out, { from: 420, to: 165, slide: 0.012, fade: 0.032, loud: 0.42 * loud });
    noise(out, dice, { low: 1800, high: 7500, fade: 0.0035, loud: 0.6 * loud });
  }],
  // where everything comes down at once
  boom: [2.4, (out, dice, loud) => {
    skin(out, { from: 150, to: 38, slide: 0.16, fade: 0.55, loud: 1 * loud, drive: 1.8 });
    noise(out, dice, { low: 90, high: 900, fade: 0.12, loud: 0.5 * loud });
  }],
  // a kick drum with a felt head
  soft: [0.45, (out, dice, loud) => {
    skin(out, { from: 130, to: 52, slide: 0.02, fade: 0.13, loud: 0.9 * loud, drive: 0.3 });
    noise(out, dice, { low: 300, high: 1600, fade: 0.006, loud: 0.25 * loud });
  }],
  clap: [0.5, (out, dice, loud) => {
    for (const [from, l] of [[0, 0.7], [0.011, 0.6], [0.021, 0.85]]) noise(out, dice, { from, low: 950, high: 5200, q: 1, fade: 0.007, loud: l * loud });
    noise(out, dice, { from: 0.03, low: 1000, high: 4600, q: 0.9, fade: 0.075, loud: 0.62 * loud });
  }],
  snap: [0.25, (out, dice, loud) => {
    noise(out, dice, { low: 1900, high: 3300, q: 2.4, fade: 0.013, loud: 0.95 * loud });
    noise(out, dice, { from: 0.004, low: 900, high: 1500, q: 2, fade: 0.018, loud: 0.4 * loud });
  }],
  shaker: [0.2, (out, dice, loud) => noise(out, dice, { low: 5200, high: 12500, attack: 0.014, fade: 0.026, loud: 0.5 * loud })],
  open: [0.6, (out, dice, loud) => noise(out, dice, { low: 7400, high: 15000, fade: 0.09, loud: 0.5 * loud })],
  // drums for hands, high, low and slapped
  conga: [0.6, (out, dice, loud) => {
    skin(out, { from: 330, to: 262, slide: 0.012, fade: 0.115, loud: 0.8 * loud });
    skin(out, { from: 520, to: 420, slide: 0.01, fade: 0.045, loud: 0.22 * loud });
    noise(out, dice, { low: 700, high: 3000, fade: 0.006, loud: 0.3 * loud });
  }],
  tumba: [0.8, (out, dice, loud) => {
    skin(out, { from: 225, to: 176, slide: 0.014, fade: 0.17, loud: 0.95 * loud });
    skin(out, { from: 350, to: 290, slide: 0.01, fade: 0.05, loud: 0.2 * loud });
    noise(out, dice, { low: 500, high: 2200, fade: 0.007, loud: 0.25 * loud });
  }],
  slap: [0.3, (out, dice, loud) => {
    skin(out, { from: 480, to: 390, slide: 0.008, fade: 0.03, loud: 0.45 * loud });
    noise(out, dice, { low: 1400, high: 5200, fade: 0.014, loud: 0.8 * loud });
  }],
  // two sticks
  clave: [0.25, (out, dice, loud) => ring(out, 2480, [[1, 0.6, 0.024], [2.7, 0.15, 0.008]], loud)],
  block: [0.25, (out, dice, loud) => {
    ring(out, 910, [[1, 0.8, 0.022], [1.52, 0.4, 0.014], [2.9, 0.12, 0.006]], loud);
    noise(out, dice, { low: 1200, high: 5000, fade: 0.003, loud: 0.25 * loud });
  }],
  low: [0.25, (out, dice, loud) => {
    ring(out, 610, [[1, 0.9, 0.028], [1.49, 0.4, 0.016], [2.8, 0.12, 0.006]], loud);
    noise(out, dice, { low: 900, high: 4000, fade: 0.003, loud: 0.25 * loud });
  }],
  // a triangle, and the bells on a sleigh
  ding: [1.6, (out, dice, loud) => ring(out, 4180, [[1, 0.3, 0.3], [1.47, 0.22, 0.24], [2.09, 0.16, 0.16], [2.63, 0.1, 0.1]], loud, dice)],
  bells: [0.3, (out, dice, loud) => {
    for (const hz of [5230, 6110, 7340, 8620]) ring(out, hz * (1 + dice.both() * 0.012), [[1, 0.13, 0.05]], loud, dice);
    noise(out, dice, { low: 6500, high: 13500, attack: 0.004, fade: 0.03, loud: 0.22 * loud });
  }],
  tom: [0.9, (out, dice, loud) => {
    skin(out, { from: 165, to: 92, slide: 0.04, fade: 0.2, loud: 1 * loud, drive: 0.5 });
    noise(out, dice, { low: 250, high: 1700, fade: 0.012, loud: 0.4 * loud });
  }],
  // big, and hit by somebody who means it
  taiko: [1.6, (out, dice, loud) => {
    skin(out, { from: 125, to: 58, slide: 0.045, fade: 0.33, loud: 1 * loud, drive: 1.2 });
    skin(out, { from: 210, to: 137, slide: 0.03, fade: 0.13, loud: 0.35 * loud });
    noise(out, dice, { low: 180, high: 2400, fade: 0.02, loud: 0.55 * loud });
  }],
  crash: [3, (out, dice, loud) => {
    noise(out, dice, { low: 3800, high: 14500, fade: 0.55, loud: 0.42 * loud });
    ring(out, 3110, [[1, 0.05, 0.6], [1.34, 0.05, 0.5], [1.73, 0.04, 0.45], [2.21, 0.04, 0.4]], loud, dice);
  }],
  // the drums of a console from 1985
  chipkick: [0.2, (out, dice, loud) => skin(out, { from: 420, to: 55, slide: 0.022, fade: 0.07, loud: 0.95 * loud, drive: 1.6 })],
  chipsnare: [0.25, (out, dice, loud) => {
    let x = 0;
    for (let i = 0; i < out.length; i++) {
      if (i % 5 === 0) x = dice.next() > 0.5 ? 1 : -1;
      out[i] += x * 0.4 * loud * Math.round(15 * Math.exp(-i / RATE / 0.05)) / 15;
    }
  }],
  chiphat: [0.08, (out, dice, loud) => {
    let x = 0;
    for (let i = 0; i < out.length; i++) {
      if (i % 2 === 0) x = dice.next() > 0.5 ? 1 : -1;
      out[i] += x * 0.3 * loud * Math.round(15 * Math.exp(-i / RATE / 0.014)) / 15;
    }
  }],
};

export function drum(track, what, at, loud = 1, pan = 0) {
  const [seconds, play] = DRUMS[what];
  put(track, { at, seconds, pan }, (out) => play(out, track.dice, loud));
}

/** The wind before everybody comes in: up, or with `down` away from there */
export function sweep(track, { at, length, loud = 1, down = false, low = 300, high = 9000 }) {
  for (const side of [-1, 1]) {
    put(track, { at, seconds: length, pan: side * 0.7 }, (out) => {
      const filter = new Filter(low, 1.3);
      for (let i = 0; i < out.length; i++) {
        const done = down ? 1 - i / out.length : i / out.length;
        if (i % 32 === 0) filter.set(low * (high / low) ** done, 1.3);
        out[i] = filter.middle(track.dice.both()) * done ** 1.8 * loud * 0.35 * Math.min(1, (out.length - i) / 200);
      }
    });
  }
}

/** Everything on this track makes way for the kick drum and comes back: the breath of house music. */
export function pump(track, kicks, { depth = 0.6, seconds = 0.26 } = {}) {
  const way = new Float32Array(track.length).fill(1);
  for (const at of kicks) {
    const start = Math.round((at - 0.004) * RATE);
    const long = Math.round(seconds * RATE);
    for (let i = Math.max(0, -start); i < long && start + i < way.length; i++) {
      const x = i / long;
      const less = 1 - depth * (1 - x * x * (3 - 2 * x)) * Math.min(1, i / 150);
      if (less < way[start + i]) way[start + i] = less;
    }
  }
  for (const side of [track.left, track.right]) for (let i = 0; i < side.length; i++) side[i] *= way[i];
}

