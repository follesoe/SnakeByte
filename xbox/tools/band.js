/**
 * The band that plays the music of the Xbox: strings, plucked strings, horns, reeds, a choir, a piano, guitars, a bass and drums, and the
 * room they are in. There are no recordings, everything is calculated. The music in music.js tells them what to play.
 *
 * A note is counted in semitones from C in octave 0, as in the scores. Times are in seconds.
 */

export const RATE = 48000; // what the sound chip of the console runs at

const TURN = 2 * Math.PI;
const frequencyOf = (note) => 440 * 2 ** ((note - 57) / 12);
const clamp = (x, low, high) => Math.min(high, Math.max(low, x));

/** The same accidents every time. */
class Dice {
  constructor(seed = 1) {
    this.state = (seed * 2654435761) >>> 0 || 1;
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

// --- Filters

/** Lets low, middle or high tones through. It stays quiet when somebody turns its knob while it works. */
class Filter {
  constructor(hz, q = 0.707) {
    this.one = 0;
    this.two = 0;
    this.set(hz, q);
  }
  set(hz, q = 0.707) {
    const g = Math.tan((Math.PI * Math.min(hz, RATE * 0.45)) / RATE);
    this.k = 1 / q;
    this.a1 = 1 / (1 + g * (g + this.k));
    this.a2 = g * this.a1;
    this.a3 = g * this.a2;
  }
  step(x) {
    const v3 = x - this.two;
    const v1 = this.a1 * this.one + this.a2 * v3;
    const v2 = this.two + this.a2 * this.one + this.a3 * v3;
    this.one = 2 * v1 - this.one;
    this.two = 2 * v2 - this.two;
    this.band = v1;
    return v2;
  }
  low(x) {
    return this.step(x);
  }
  middle(x) {
    this.step(x);
    return this.band * this.k;
  }
  high(x) {
    const low = this.step(x);
    return x - this.k * this.band - low;
  }
}

/** Louder or softer around a pitch, on a whole track. */
export function tone(track, hz, q, db) {
  const more = 10 ** (db / 20) - 1;
  for (const side of [track.left, track.right]) {
    const filter = new Filter(hz, q);
    for (let i = 0; i < side.length; i++) side[i] += filter.middle(side[i]) * more;
  }
}

export function cut(track, { below, above }) {
  for (const side of [track.left, track.right]) {
    if (below) {
      const filter = new Filter(below);
      for (let i = 0; i < side.length; i++) side[i] = filter.high(side[i]);
    }
    if (above) {
      const filter = new Filter(above);
      for (let i = 0; i < side.length; i++) side[i] = filter.low(side[i]);
    }
  }
}

// --- Tracks

/** What one player, or a group of them, does from the beginning to the end. */
export class Track {
  constructor(seconds, seed = 1) {
    this.length = Math.ceil(seconds * RATE);
    this.left = new Float32Array(this.length);
    this.right = new Float32Array(this.length);
    this.dice = new Dice(seed);
  }
}

/** How much of it goes to each side, -1 to 1. */
const sides = (pan) => [Math.cos(((pan + 1) * Math.PI) / 4), Math.sin(((pan + 1) * Math.PI) / 4)];

// --- Waves with as many overtones as fit below half the rate

const TABLE = 2048;
const saws = [];
const squares = [];
/** `odd`: only every other overtone, as in a pipe that is closed at one end */
function sawFor(hz, odd = false) {
  const tables = odd ? squares : saws;
  const which = Math.max(0, Math.ceil(Math.log2(hz / 27.5) * 2));
  if (!tables[which]) {
    const top = 27.5 * 2 ** (which / 2);
    const count = Math.max(1, Math.min(TABLE / 2 - 1, Math.floor((RATE * 0.47) / top)));
    const table = new Float32Array(TABLE + 1);
    for (let n = 1; n <= count; n += odd ? 2 : 1) {
      // the last ones get softer, so that there are no ripples
      const loud = (2 / Math.PI / n) * Math.cos((n / (count + 1)) * Math.PI * 0.5) ** 0.5;
      for (let i = 0; i <= TABLE; i++) table[i] += Math.sin((TURN * n * i) / TABLE) * loud;
    }
    tables[which] = table;
  }
  return tables[which];
}

const KNOB = 32; // samples between two turns of a knob

/** Several saws that are never quite in tune with each other, on both sides. The heart of the strings, the choir and the pads. */
function ensemble(track, { note, at, length, players, cents, vibrato, attack, release, shape, odd = false }) {
  const { dice } = track;
  const hz = frequencyOf(note);
  const table = sawFor(hz * 1.02, odd);
  const start = Math.max(0, Math.round(at * RATE));
  const end = Math.min(track.length, Math.round((at + length + release * 5) * RATE));
  const voices = Array.from({ length: players }, (_, i) => {
    const [left, right] = sides(players === 1 ? 0 : -0.85 + (1.7 * i) / (players - 1));
    return {
      phase: dice.next() * TABLE,
      detune: 2 ** ((dice.both() * cents) / 1200),
      speed: 5 + dice.next() * 1.3,
      swing: dice.next() * TURN,
      drift: 0.15 + dice.next() * 0.3,
      late: dice.next() * Math.min(0.018, attack * 0.4),
      left: left / Math.sqrt(players),
      right: right / Math.sqrt(players),
      step: 0,
      level: 0,
    };
  });
  const rise = 1 - Math.exp(-KNOB / (attack * 0.45 * RATE));
  const fall = 1 - Math.exp(-KNOB / (release * RATE));
  const mixed = [0, 0];
  for (let i = start; i < end; i += KNOB) {
    const t = i / RATE - at;
    const held = t < length;
    for (const voice of voices) {
      const wide = (vibrato * 9 * clamp((t - 0.12) / 0.35, 0, 1) * Math.sin(TURN * voice.speed * t + voice.swing) + cents * 0.35 * Math.sin(TURN * voice.drift * t + voice.swing)) / 1200;
      voice.step = ((hz * voice.detune * 2 ** wide) / RATE) * TABLE;
      const target = held && t >= voice.late ? 1 : 0;
      voice.from = voice.level;
      voice.level += (target - voice.level) * (held ? rise : fall);
      voice.slope = (voice.level - voice.from) / KNOB;
    }
    shape.turn(t, held);
    const until = Math.min(end, i + KNOB);
    for (let j = i; j < until; j++) {
      let left = 0;
      let right = 0;
      for (const voice of voices) {
        const place = voice.phase | 0;
        const wave = (table[place] + (table[place + 1] - table[place]) * (voice.phase - place)) * (voice.from + voice.slope * (j - i));
        left += wave * voice.left;
        right += wave * voice.right;
        voice.phase += voice.step;
        if (voice.phase >= TABLE) voice.phase -= TABLE;
      }
      mixed[0] = left;
      mixed[1] = right;
      shape.pass(mixed);
      track.left[j] += mixed[0];
      track.right[j] += mixed[1];
    }
  }
}

// --- Bowed strings

/** `accent` is how much brighter the beginning of a note is. Short notes with a lot of it are played marcato. */
export function strings(track, { note, at, length, loud, attack = 0.05, release = 0.11, bright = 1, accent = 0.6, players = 7, pan = 0, vibrato = 1 }) {
  const hz = frequencyOf(note);
  const filters = [new Filter(2000), new Filter(2000)];
  const open = Math.min(9500, (700 + hz * 3.2) * bright);
  const [toLeft, toRight] = sides(pan).map((side) => side * Math.SQRT2 * loud);
  let accentNow = 1;
  ensemble(track, {
    note,
    at,
    length,
    players,
    cents: 11,
    vibrato,
    attack,
    release,
    shape: {
      turn(t) {
        accentNow = 1 + accent * Math.exp(-Math.max(0, t) / 0.09);
        for (const filter of filters) filter.set(open * accentNow, 0.8);
      },
      pass(mixed) {
        mixed[0] = filters[0].low(mixed[0]) * accentNow * toLeft;
        mixed[1] = filters[1].low(mixed[1]) * accentNow * toRight;
      },
    },
  });
}

/** Wide and slow, behind everything. The filter breathes. */
export function pad(track, { note, at, length, loud, attack = 0.6, release = 0.5, bright = 1 }) {
  const filters = [new Filter(800), new Filter(800)];
  const swing = track.dice.next() * TURN;
  ensemble(track, {
    note,
    at,
    length,
    players: 6,
    cents: 15,
    vibrato: 0,
    attack,
    release,
    shape: {
      turn(t) {
        filters.forEach((filter, i) => filter.set((620 + 260 * Math.sin(t * 0.9 + swing + i * 1.3)) * bright, 1.1));
      },
      pass(mixed) {
        mixed[0] = filters[0].low(mixed[0]) * loud;
        mixed[1] = filters[1].low(mixed[1]) * loud;
      },
    },
  });
}

// --- Horns and reeds

/** Horns, trumpets and trombones. The harder somebody blows, the brighter it gets, and it takes a moment until it speaks. */
export function brass(track, { note, at, length, loud, bright = 1, soft = false, players = 3, pan = 0 }) {
  const hz = frequencyOf(note);
  const filters = [0, 1].map(() => [new Filter(1000), new Filter(1000)]);
  const open = Math.min(9000, (450 + hz * (soft ? 2.6 : 5)) * bright);
  const [toLeft, toRight] = sides(pan).map((side) => side * Math.SQRT2 * loud);
  ensemble(track, {
    note,
    at,
    length,
    players,
    cents: 6,
    vibrato: 0.35,
    attack: soft ? 0.08 : 0.028,
    release: 0.06,
    shape: {
      turn(t) {
        const now = Math.max(0, t);
        const blown = 0.3 + 0.7 * (1 - Math.exp(-now / (soft ? 0.09 : 0.03))) + (soft ? 0 : 0.3 * Math.exp(-now / 0.14));
        for (const [first, second] of filters) {
          first.set(open * blown, 0.95);
          second.set(open * blown * 1.3, 0.6);
        }
      },
      pass(mixed) {
        mixed[0] = Math.tanh(filters[0][1].low(filters[0][0].low(mixed[0])) * 1.3) * toLeft;
        mixed[1] = Math.tanh(filters[1][1].low(filters[1][0].low(mixed[1])) * 1.3) * toRight;
      },
    },
  });
}

/** Two bassoons with their wooden nose, or a clarinet all by itself. */
export function reed(track, { note, at, length, loud, pan = 0, kind = 'bassoon', attack = 0.02 }) {
  const hz = frequencyOf(note);
  const clarinet = kind === 'clarinet';
  const [toLeft, toRight] = sides(pan).map((side) => side * Math.SQRT2 * loud);
  const nose = (clarinet ? [[1500, 700, 0.35]] : [[470, 150, 1], [1180, 230, 0.4], [2600, 500, 0.12]]).map(([at, wide, strength]) => ({
    strength,
    filters: [0, 1].map(() => new Filter(at, at / wide)),
  }));
  const body = [0, 1].map(() => new Filter(clarinet ? 500 + hz * 3 : 900, 0.7));
  ensemble(track, {
    note,
    at,
    length,
    players: clarinet ? 1 : 2,
    cents: clarinet ? 1 : 5,
    vibrato: clarinet ? 0.7 : 0.4,
    attack,
    release: 0.05,
    odd: clarinet,
    shape: {
      turn() {},
      pass(mixed) {
        for (let side = 0; side < 2; side++) {
          let sum = body[side].low(mixed[side]) * (clarinet ? 0.8 : 0.35);
          for (const { strength, filters } of nose) sum += filters[side].middle(mixed[side]) * strength;
          mixed[side] = sum * (side ? toRight : toLeft);
        }
      },
    },
  });
}

// --- A choir: the throat is a saw as well, and the mouth is a few narrow filters

const MOUTHS = {
  ah: [[720, 90, 1], [1180, 110, 0.55], [2750, 170, 0.28], [3400, 220, 0.2]],
  oh: [[460, 70, 1], [820, 90, 0.42], [2600, 160, 0.13], [3200, 200, 0.1]],
  oo: [[330, 60, 1], [700, 80, 0.2], [2400, 170, 0.05], [3200, 200, 0.04]],
};

export function choir(track, { note, at, length, loud, mouth = 'ah', attack = 0.25, release = 0.3 }) {
  // women have shorter throats
  const size = note >= 47 ? 1.14 : 1;
  const formants = MOUTHS[mouth].map(([hz, wide, strength]) => ({
    strength,
    filters: [0, 1].map(() => new Filter(hz * size, (hz * size) / (wide * 1.6))),
  }));
  const { dice } = track;
  const air = [new Filter(3000, 1), new Filter(3300, 1)];
  let breath = 0;
  ensemble(track, {
    note,
    at,
    length,
    players: 8,
    cents: 17,
    vibrato: 1.5,
    attack,
    release,
    shape: {
      turn(t, held) {
        breath += ((held && t > 0 ? 0.016 : 0) - breath) * 0.004;
      },
      pass(mixed) {
        for (let side = 0; side < 2; side++) {
          let sum = air[side].middle(dice.both()) * breath;
          for (const { strength, filters } of formants) sum += filters[side].middle(mixed[side]) * strength;
          mixed[side] = sum * loud * 1.6;
        }
      },
    },
  });
}

// --- Strings that are plucked or struck: a burst of noise goes round and round in a delay as long as one swing

/**
 * `ring` is how long it takes to die away, `bright` how hard the finger is, `soft` how fast the high tones go, 0 to 0.5, and
 * `place` where on the string it is plucked. When `length` is over a hand lies down on the string.
 */
function string(out, dice, { hz, at, length, loud, ring, bright, soft, place, stop = 0.16 }) {
  const start = Math.max(0, Math.round(at * RATE));
  const swing = RATE / hz;
  let whole = Math.floor(swing - soft - 0.15);
  let rest = swing - soft - whole;
  if (rest > 1.1) {
    whole++;
    rest--;
  }
  const allpass = (1 - rest) / (1 + rest);
  const line = new Float32Array(whole);
  const finger = 1 - Math.exp((-TURN * bright) / RATE);
  let smooth = 0;
  let smoother = 0;
  for (let i = 0; i < whole; i++) {
    smooth += (dice.both() - smooth) * finger;
    smoother += (smooth - smoother) * finger;
    line[i] = smoother;
  }
  // no direct current, always as loud, and nothing of the tones that have a knot where the finger was
  const mean = line.reduce((sum, x) => sum + x, 0) / whole;
  const power = Math.sqrt(line.reduce((sum, x) => sum + (x - mean) ** 2, 0) / whole) || 1;
  const away = Math.max(1, Math.round(whole * place));
  const burst = line.map((x, i) => (x - mean - (line[(i + whole - away) % whole] - mean)) / power);
  line.set(burst);
  const keep = 10 ** ((-3 * swing) / RATE / ring);
  const damped = 10 ** ((-3 * swing) / RATE / Math.min(ring, stop));
  const until = Math.round((at + length) * RATE);
  const end = Math.min(out.length, start + Math.round(ring * 1.1 * RATE), until + Math.round(0.2 * RATE));
  let position = 0;
  let before = 0;
  let passedIn = 0;
  let passedOut = 0;
  for (let i = start; i < end; i++) {
    const x = line[position];
    const lower = x + (before - x) * soft;
    before = x;
    const passed = allpass * lower + passedIn - allpass * passedOut;
    passedIn = lower;
    passedOut = passed;
    line[position] = passed * (i < until ? keep : damped);
    if (++position === whole) position = 0;
    out[i] += x * loud * Math.min(1, (i - start) / 40) * Math.min(1, (end - i) / 400);
  }
}

/** Plays into both sides: `render` gets something to write into, which is then put where the player sits. */
function placed(track, { at, length, tail, pan }, render) {
  const start = Math.max(0, Math.round(at * RATE));
  const part = new Float32Array(Math.min(track.length - start, Math.ceil((length + tail) * RATE)));
  if (part.length < 100) return;
  render(part, at - start / RATE);
  const [left, right] = sides(pan);
  for (let i = 0; i < part.length; i++) {
    track.left[start + i] += part[i] * left;
    track.right[start + i] += part[i] * right;
  }
}

/**
 * One string of an electric guitar or bass, before the amplifier. `muted`: the hand lies on the bridge. `sing` is how far the finger
 * swings on a long note, 1 is half a semitone, `slide` from how many semitones below it comes, and `stop` how long it takes to be quiet.
 */
export function electric(track, { note, at, length, loud, pan = 0, muted = false, sing = 0, slide = 0, stop }) {
  const hz = frequencyOf(note);
  placed(track, { at, length, tail: 0.3, pan }, (out, from) => {
    string(out, track.dice, {
      hz: hz * 2 ** ((track.dice.both() * 3) / 1200),
      at: from,
      length,
      loud,
      ring: muted ? 0.42 : clamp(900 / hz, 2.5, 7),
      bright: muted ? 2400 : 5200,
      soft: muted ? 0.5 : 0.28,
      place: 0.09,
      stop,
    });
    if (sing || slide) bend(out, { sing, slide, speed: 5.4 + track.dice.next() * 0.5 });
  });
}

/** Plays it again a little faster and slower, as a finger does that pulls at the string. */
function bend(out, { sing, slide, speed }) {
  const straight = out.slice();
  let place = 0;
  for (let i = 0; i < out.length; i++) {
    const t = i / RATE;
    const semitones = sing * 0.5 * clamp((t - 0.14) / 0.22, 0, 1) * Math.sin(TURN * speed * (t - 0.14)) - slide * Math.exp(-t / 0.028);
    const first = Math.min(place | 0, out.length - 2);
    out[i] = straight[first] + (straight[first + 1] - straight[first]) * Math.min(1, place - first);
    place += 2 ** (semitones / 12);
  }
}

/** The amplifier with its box. It sees everything that is on the track at the same time, as a real one does. */
export function amplifier(track, { drive, dark = 4200 }) {
  for (const side of [track.left, track.right]) {
    const before = new Filter(110);
    const nose = new Filter(720, 0.8);
    const box = [new Filter(dark, 0.9), new Filter(dark * 1.12, 0.65)];
    const belly = new Filter(125, 1.1);
    const rumble = new Filter(70);
    const bite = new Filter(2600, 1.2);
    let last = 0;
    const press = (x) => Math.tanh(x + 0.18) - 0.178;
    for (let i = 0; i < side.length; i++) {
      let x = before.high(side[i]);
      x = (x + nose.middle(x) * 0.8) * drive;
      // twice for each sample, or the new overtones come back as wrong notes
      const bent = (press((x + last) * 0.5) + press(x)) * 0.5;
      last = x;
      let y = box[1].low(box[0].low(bent));
      y += belly.middle(y) * 0.5 + bite.middle(y) * 0.35;
      side[i] = rumble.high(y);
    }
  }
}

/**
 * A tall amplifier with everything on ten: two tubes after each other, the low tones kept out of them so that a fast hand stays
 * clear, and a gate that shuts as soon as the hand lies on the strings. `scoop` is how much of the middle is missing.
 */
export function stack(track, { drive, dark = 4900, tight = 150, scoop = 0.45, gate = 0.045 }) {
  for (const side of [track.left, track.right]) {
    const before = [new Filter(tight), new Filter(tight * 0.6)];
    const nose = new Filter(880, 0.7);
    const between = new Filter(130);
    const fizz = new Filter(7200);
    const middle = new Filter(520, 0.75);
    const belly = new Filter(112, 1);
    const bite = new Filter(2900, 1);
    const box = [new Filter(dark, 0.95), new Filter(dark * 1.08, 0.62), new Filter(dark * 1.5)];
    const rumble = new Filter(72);
    let last = 0;
    let lastBetween = 0;
    let heard = 0;
    let open = 0;
    // four times for each sample: two tubes make a lot of overtones
    const tube = (from, to, bias) => {
      let sum = 0;
      for (let n = 1; n <= 4; n++) sum += Math.tanh(from + ((to - from) * n) / 4 + bias);
      return sum / 4 - Math.tanh(bias);
    };
    for (let i = 0; i < side.length; i++) {
      const string = side[i];
      heard = Math.max(Math.abs(string), heard * 0.9988);
      open += ((heard > gate ? 1 : heard > gate * 0.6 ? open : 0) - open) * (heard > gate ? 0.03 : 0.003);
      let x = before[1].high(before[0].high(string));
      x = (x + nose.middle(x) * 1.1) * drive;
      const first = fizz.low(between.high(tube(last, x, 0.24))) * 3.4;
      last = x;
      let y = tube(lastBetween, first, -0.1);
      lastBetween = first;
      y -= middle.middle(y) * scoop;
      y += belly.middle(y) * 0.75 + bite.middle(y) * 0.5;
      side[i] = rumble.high(box[2].low(box[1].low(box[0].low(y)))) * open;
    }
  }
}

// --- The bass

/** A saw and a deep sine through a filter that closes. */
export function bass(track, { note, at, length, loud, bright = 1, punch = 1, growl = 0 }) {
  const hz = frequencyOf(note);
  const table = sawFor(hz * 1.02);
  const filter = new Filter(400, 1.4);
  const start = Math.max(0, Math.round(at * RATE));
  const end = Math.min(track.length, start + Math.round((length + 0.09) * RATE));
  const phases = [0, 700, 1400];
  const steps = [1, 1.0055, 0.9947].map((times) => ((hz * times) / RATE) * TABLE);
  let level = 0;
  for (let i = start; i < end; i++) {
    const t = (i - start) / RATE;
    if ((i - start) % KNOB === 0) filter.set((150 + hz * 1.5 + (900 * Math.exp(-t / 0.11) * punch + growl * (500 + 420 * Math.sin(TURN * t * 3.1)))) * bright, 1.5);
    level += ((t < length ? 1 : 0) - level) * (t < length ? 0.006 : 0.0012);
    let wave = 0;
    for (let voice = 0; voice < 3; voice++) {
      const place = phases[voice] | 0;
      wave += table[place] + (table[place + 1] - table[place]) * (phases[voice] - place);
      phases[voice] += steps[voice];
      if (phases[voice] >= TABLE) phases[voice] -= TABLE;
    }
    const low = Math.sin((TURN * hz * (i - start)) / RATE);
    const out = Math.tanh((filter.low(wave * 0.42) + low * 0.45) * 1.5) * level * loud * 0.6;
    track.left[i] += out;
    track.right[i] += out;
  }
}

// --- A piano, and small bells: overtones one by one

function partials(out, from, list) {
  const start = Math.round(from * RATE);
  for (const { hz, loud, fade, phase = 0, attack = 60, damp = Infinity } of list) {
    if (hz > RATE * 0.45 || loud < 1e-5) continue;
    const turn = 2 * Math.cos((TURN * hz) / RATE);
    const keep = Math.exp(-1 / (fade * RATE));
    let before = Math.sin(phase - (TURN * hz) / RATE);
    let now = Math.sin(phase);
    let level = loud;
    const end = Math.min(out.length, start + Math.round(fade * 7 * RATE));
    for (let i = start; i < end; i++) {
      const n = i - start;
      level *= n > damp ? DAMPER : keep;
      out[i] += now * level * (n < attack ? n / attack : 1);
      const next = turn * now - before;
      before = now;
      now = next;
    }
  }
}
const DAMPER = Math.exp(-1 / (0.09 * RATE));

export function bell(track, { note, at, loud, pan = 0, fade = 0.7 }) {
  const hz = frequencyOf(note);
  placed(track, { at, length: fade * 5, tail: 0, pan }, (out, from) => {
    partials(
      out,
      from,
      [[1, 1, 1], [2, 0.12, 0.6], [2.756, 0.34, 0.45], [5.404, 0.16, 0.2], [8.93, 0.06, 0.1]].map(([times, strength, lasts]) => ({
        hz: hz * times,
        loud: strength * loud * 0.6,
        fade: fade * lasts,
        attack: 30,
      })),
    );
  });
}

// --- Drums, one hit after the other. Each time a little different

const METAL = [205.3, 304.4, 369.6, 522.7, 540, 800];
function metal(out, dice, { from = 0, times = 1, above, fade, loud, noise = 0.6 }) {
  const phases = METAL.map(() => dice.next());
  const filter = new Filter(above, 0.8);
  const second = new Filter(above * 0.9, 0.7);
  const start = Math.round(from * RATE);
  for (let i = start; i < out.length; i++) {
    let sum = 0;
    for (let n = 0; n < phases.length; n++) {
      phases[n] += (METAL[n] * times) / RATE;
      if (phases[n] >= 1) phases[n] -= 1;
      sum += phases[n] < 0.5 ? 1 : -1;
    }
    const t = (i - start) / RATE;
    out[i] += second.high(filter.high((sum / 6) * (1 - noise) + dice.both() * noise)) * Math.exp(-t / fade) * loud * Math.min(1, t * 2500);
  }
}

function thump(out, { from, to, slide, fade, loud, drive = 1 }) {
  let phase = 0;
  for (let i = 0; i < out.length; i++) {
    const t = i / RATE;
    phase += (to + (from - to) * Math.exp(-t / slide)) / RATE;
    out[i] += Math.tanh(Math.sin(TURN * phase) * Math.exp(-t / fade) * drive) * loud * Math.min(1, t * 900);
  }
}

function hiss(out, dice, { low, high, fade, loud, from = 0 }) {
  const down = new Filter(low);
  const up = new Filter(high);
  const start = Math.round(from * RATE);
  for (let i = start; i < out.length; i++) {
    const t = (i - start) / RATE;
    out[i] += up.low(down.high(dice.both())) * Math.exp(-t / fade) * loud * Math.min(1, t * 3000);
  }
}

const KIT = {
  kick: [0.5, 0, (out, dice) => {
    thump(out, { from: 230, to: 54, slide: 0.022, fade: 0.12, loud: 0.95, drive: 2.1 });
    hiss(out, dice, { low: 900, high: 5000, fade: 0.006, loud: 0.5 });
  }],
  snare: [0.5, -0.06, (out, dice) => {
    thump(out, { from: 290, to: 178, slide: 0.02, fade: 0.075, loud: 0.62, drive: 1.5 });
    thump(out, { from: 420, to: 331, slide: 0.02, fade: 0.05, loud: 0.25 });
    hiss(out, dice, { low: 1300, high: 9500, fade: 0.1, loud: 0.75 });
    hiss(out, dice, { low: 3500, high: 14000, fade: 0.03, loud: 0.5 });
  }],
  rim: [0.12, 0.2, (out, dice) => {
    thump(out, { from: 1900, to: 1650, slide: 0.01, fade: 0.012, loud: 0.5 });
    thump(out, { from: 540, to: 480, slide: 0.01, fade: 0.022, loud: 0.5 });
    hiss(out, dice, { low: 2000, high: 9000, fade: 0.006, loud: 0.4 });
  }],
  hat: [0.16, 0.32, (out, dice) => metal(out, dice, { times: 1.62, above: 7600, fade: 0.026, loud: 1.5 })],
  open: [0.6, 0.32, (out, dice) => metal(out, dice, { times: 1.62, above: 6900, fade: 0.14, loud: 1.2 })],
  ride: [1.6, -0.36, (out, dice) => {
    metal(out, dice, { times: 1.9, above: 5200, fade: 0.42, loud: 0.5, noise: 0.35 });
    metal(out, dice, { times: 2.7, above: 3800, fade: 0.05, loud: 0.5, noise: 0.1 });
  }],
  crash: [3.4, -0.3, (out, dice) => {
    metal(out, dice, { times: 1.35, above: 3300, fade: 0.75, loud: 1, noise: 0.8 });
    metal(out, dice, { times: 2.1, above: 6200, fade: 0.28, loud: 0.8, noise: 0.7 });
  }],
  tom: [0.9, 0.2, (out, dice) => {
    thump(out, { from: 175, to: 92, slide: 0.05, fade: 0.2, loud: 0.95, drive: 1.6 });
    hiss(out, dice, { low: 300, high: 2600, fade: 0.02, loud: 0.4 });
  }],
  low: [1.1, -0.25, (out, dice) => {
    thump(out, { from: 120, to: 62, slide: 0.06, fade: 0.28, loud: 1, drive: 1.7 });
    hiss(out, dice, { low: 200, high: 1900, fade: 0.024, loud: 0.4 });
  }],
  // the same for metal: a hard beater on a tight skin, a deep snare in a room where somebody shuts the door, and a broken cymbal
  beater: [0.34, 0, (out, dice) => {
    thump(out, { from: 210, to: 50, slide: 0.014, fade: 0.105, loud: 1, drive: 2.8 });
    thump(out, { from: 4200, to: 1500, slide: 0.0035, fade: 0.007, loud: 0.5 });
    hiss(out, dice, { low: 2600, high: 9000, fade: 0.0055, loud: 1.1 });
  }],
  crack: [0.62, -0.04, (out, dice) => {
    thump(out, { from: 330, to: 188, slide: 0.014, fade: 0.085, loud: 0.95, drive: 2.4 });
    thump(out, { from: 560, to: 383, slide: 0.014, fade: 0.045, loud: 0.35 });
    hiss(out, dice, { low: 1700, high: 9000, fade: 0.085, loud: 0.85 });
    hiss(out, dice, { low: 4200, high: 15000, fade: 0.022, loud: 0.9 });
    const room = new Float32Array(out.length);
    hiss(room, dice, { low: 350, high: 5200, fade: 0.32, loud: 0.34, from: 0.011 });
    for (let i = 0; i < out.length; i++) out[i] += room[i] / (1 + Math.exp((i / RATE - 0.2) * 90));
  }],
  china: [1.9, 0.5, (out, dice) => {
    metal(out, dice, { times: 1.13, above: 1900, fade: 0.34, loud: 1.1, noise: 0.72 });
    metal(out, dice, { times: 1.83, above: 4300, fade: 0.12, loud: 0.9, noise: 0.5 });
  }],
  // the middle of the ride cymbal
  cup: [1.2, -0.36, (out, dice) => {
    partials(out, 0, [[1, 1, 0.3], [1.483, 0.8, 0.24], [2.11, 0.7, 0.2], [2.93, 0.5, 0.12], [4.1, 0.35, 0.07]].map(([times, loud, fade]) => ({ hz: 1190 * times, loud: loud * 0.2, fade, attack: 10 })));
    metal(out, dice, { times: 2.3, above: 5200, fade: 0.2, loud: 0.35, noise: 0.3 });
  }],
  // a large drum far back in the hall
  boom: [2.6, 0, (out, dice) => {
    thump(out, { from: 78, to: 38, slide: 0.09, fade: 0.62, loud: 1, drive: 1.6 });
    hiss(out, dice, { low: 60, high: 700, fade: 0.07, loud: 0.8 });
  }],
  // a chain, or a hammer in the cellar
  anvil: [1.3, 0.45, (out) => {
    partials(out, 0, [[1, 1, 0.12], [1.51, 0.8, 0.2], [2.37, 0.7, 0.3], [3.62, 0.5, 0.16], [5.17, 0.4, 0.08]].map(([times, loud, fade]) => ({ hz: 742 * times, loud: loud * 0.32, fade, attack: 12 })));
  }],
};

const hits = {};
export function drum(track, what, at, loud, pan) {
  const [seconds, place, make] = KIT[what];
  hits[what] ??= Array.from({ length: 4 }, (_, i) => {
    const out = new Float32Array(Math.ceil(seconds * RATE));
    make(out, new Dice(77 + i * 13 + what.length * 101));
    for (let n = 0; n < 900; n++) out[out.length - 1 - n] *= n / 900;
    return out;
  });
  const take = hits[what][(track.dice.next() * 4) | 0];
  const [left, right] = sides(pan ?? place);
  const start = Math.max(0, Math.round((at + track.dice.both() * 0.0025) * RATE));
  const strength = loud * (1 + track.dice.both() * 0.09);
  for (let i = 0; i < take.length && start + i < track.length; i++) {
    track.left[start + i] += take[i] * strength * left;
    track.right[start + i] += take[i] * strength * right;
  }
}

/** Something that comes closer, until `at`. */
export function rise(track, { at, length, loud }) {
  const start = Math.max(0, Math.round((at - length) * RATE));
  const end = Math.min(track.length, Math.round(at * RATE));
  const filters = [new Filter(500, 1.4), new Filter(500, 1.4)];
  for (let i = start; i < end; i++) {
    const near = (i - start) / (end - start);
    if ((i - start) % KNOB === 0) filters.forEach((filter, side) => filter.set(400 + 6500 * near ** 2.2 * (1 + side * 0.08), 1.4));
    const level = near ** 2.4 * loud * 0.5 * Math.min(1, (end - i) / 500);
    track.left[i] += filters[0].middle(track.dice.both()) * level;
    track.right[i] += filters[1].middle(track.dice.both()) * level;
  }
}

// --- The room

/**
 * Sound that goes round and round in eight long ways between the walls and gets darker. The ways change their length all the
 * time, by very little, so that nothing rings.
 */
function hall({ left, right }, { seconds, dark, before = 0.02, size = 1 }) {
  const { length } = left;
  const out = { left: new Float32Array(length), right: new Float32Array(length) };
  const WAYS = [1949, 2281, 2647, 3061, 3469, 3911, 4337, 4801].map((way) => Math.round(way * size));
  const lines = WAYS.map((way) => new Float32Array(way + 64));
  const places = WAYS.map(() => 0);
  const keep = WAYS.map((way) => 10 ** ((-3 * way) / RATE / seconds));
  const damp = 1 - Math.exp((-TURN * dark) / RATE);
  const low = new Float32Array(8);
  const got = new Float32Array(8);
  const spread = [0, 1].map((side) => [241, 557, 863, 1201].map((way) => ({ line: new Float32Array(way + side * 29), place: 0 })));
  const wait = Math.round(before * RATE);
  const diffuse = (side, x) => {
    for (const pass of spread[side]) {
      const old = pass.line[pass.place];
      const now = x - old * 0.62;
      pass.line[pass.place] = now;
      x = old + now * 0.62;
      if (++pass.place === pass.line.length) pass.place = 0;
    }
    return x;
  };
  const shifts = new Float32Array(8);
  for (let i = 0; i < length; i++) {
    if (i % KNOB === 0) for (let way = 0; way < 8; way++) shifts[way] = 26 + 22 * Math.sin((i / RATE) * (0.31 + 0.07 * way) * TURN + way);
    const inLeft = diffuse(0, i >= wait ? left[i - wait] : 0);
    const inRight = diffuse(1, i >= wait ? right[i - wait] : 0);
    let sum = 0;
    for (let way = 0; way < 8; way++) {
      const line = lines[way];
      let place = places[way] + shifts[way];
      if (place >= line.length) place -= line.length;
      const first = place | 0;
      const second = first + 1 === line.length ? 0 : first + 1;
      const x = line[first] + (line[second] - line[first]) * (place - first);
      low[way] += (x - low[way]) * damp;
      got[way] = low[way] * keep[way];
      sum += got[way];
    }
    sum /= 4;
    for (let way = 0; way < 8; way++) {
      lines[way][places[way]] = got[way] - sum + (way & 1 ? inRight : inLeft) * 0.4;
      if (++places[way] === lines[way].length) places[way] = 0;
    }
    out.left[i] = got[0] - got[2] + got[4] - got[6];
    out.right[i] = got[1] - got[3] + got[5] - got[7];
  }
  return out;
}

/** From one side to the other and back, softer and darker each time. */
function echo({ left, right }, { seconds, again = 0.42, dark = 2600 }) {
  const { length } = left;
  const out = { left: new Float32Array(length), right: new Float32Array(length) };
  const late = Math.round(seconds * RATE);
  const filters = [new Filter(dark), new Filter(dark)];
  const thin = [new Filter(250), new Filter(250)];
  for (let i = late; i < length; i++) {
    out.left[i] = thin[0].high(filters[0].low((left[i - late] + right[i - late]) * 0.5 + out.right[i - late] * again));
    out.right[i] = thin[1].high(filters[1].low(out.left[i - late] * again * 1.4));
  }
  return out;
}

// --- The mix

/** How loud a track is while it plays, about as an ear hears it: deep tones count less. */
function loudnessOf({ left, right }) {
  const thin = [new Filter(130, 0.6), new Filter(130, 0.6)];
  const sharp = [new Filter(3000, 0.7), new Filter(3000, 0.7)];
  const PART = RATE / 5;
  const parts = [];
  for (let from = 0; from + PART <= left.length; from += PART) {
    let sum = 0;
    for (let i = from; i < from + PART; i++) {
      for (let side = 0; side < 2; side++) {
        const x = thin[side].high((side ? right : left)[i]);
        const y = x + sharp[side].middle(x) * 0.5;
        sum += y * y;
      }
    }
    parts.push(sum / PART / 2);
  }
  // only while it plays
  const top = Math.max(...parts);
  const heard = parts.filter((part) => part > top * 0.01);
  return 10 * Math.log10(heard.reduce((sum, part) => sum + part, 0) / heard.length + 1e-12);
}

export class Mix {
  /** What still sounds after `seconds` is heard at the beginning, because the music goes on for ever. */
  constructor(seconds, { hall: large, room, echo: repeat }) {
    this.seconds = seconds;
    this.effects = { hall: large, room, echo: repeat };
    this.dry = new Track(seconds + Mix.TAIL);
    this.sends = {};
    this.kicks = [];
  }
  static TAIL = 5;

  track(seed) {
    return new Track(this.seconds + Mix.TAIL, seed);
  }

  /** Puts a track into the mix, `db` loud, and some of it into the rooms. `duck` makes way for the kick drum. */
  add(track, { db, duck = 0, ...sends }) {
    const gain = 10 ** ((db - loudnessOf(track)) / 20);
    const { left, right } = track;
    if (duck) {
      const way = new Float32Array(track.length).fill(1);
      for (const at of this.kicks) {
        const start = Math.round(at * RATE);
        for (let i = 0; i < RATE * 0.3 && start + i < way.length; i++) way[start + i] = Math.min(way[start + i], 1 - duck * Math.exp(-i / RATE / 0.075) * Math.min(1, i / 120));
      }
      for (let i = 0; i < way.length; i++) {
        left[i] *= way[i];
        right[i] *= way[i];
      }
    }
    for (const [to, amount] of [['dry', 1], ...Object.entries(sends)]) {
      const target = to === 'dry' ? this.dry : (this.sends[to] ??= new Track(this.seconds + Mix.TAIL));
      for (let i = 0; i < track.length; i++) {
        target.left[i] += left[i] * gain * amount;
        target.right[i] += right[i] * gain * amount;
      }
    }
  }

  /** All of it as 16 bit stereo, and as `sides` before that. Without `wrap` it does not go on for ever. */
  finish({ db, wrap = true }) {
    const { left, right } = this.dry;
    const mixIn = (wet) => {
      for (let i = 0; i < left.length; i++) {
        left[i] += wet.left[i];
        right[i] += wet.right[i];
      }
    };
    if (this.sends.echo) {
      const repeated = echo(this.sends.echo, this.effects.echo);
      mixIn(repeated);
      // the echoes are heard in the hall as well
      if (this.sends.hall) {
        for (let i = 0; i < left.length; i++) {
          this.sends.hall.left[i] += repeated.left[i] * 0.35;
          this.sends.hall.right[i] += repeated.right[i] * 0.35;
        }
      }
    }
    if (this.sends.room) mixIn(hall(this.sends.room, this.effects.room));
    if (this.sends.hall) mixIn(hall(this.sends.hall, this.effects.hall));

    const length = Math.round(this.seconds * RATE);
    for (let i = length; wrap && i < left.length; i++) {
      left[i - length] += left[i];
      right[i - length] += right[i];
    }
    return squeeze(left.subarray(0, length), right.subarray(0, length), db);
  }
}

/** Evens out what is much louder than the rest, and lets nothing get over the edge. */
function squeeze(left, right, db) {
  const { length } = left;
  const gain = 10 ** ((db - loudnessOf({ left, right })) / 20);
  const rumble = [new Filter(40), new Filter(40)];
  const out = [new Float32Array(length), new Float32Array(length)];
  const THRESHOLD = 10 ** ((db + 3) / 20);
  const LOOK = 240; // the limiter knows what comes in the next 5 ms
  const TOP = 0.92;
  let power = 0;
  // it starts two seconds before the beginning, with the end, so that the seam is not heard
  const held = new Float32Array(LOOK);
  const waiting = [new Float32Array(LOOK), new Float32Array(LOOK)];
  let limit = 1;
  let limited = 0;
  for (let n = -2 * RATE; n < length + LOOK; n++) {
    const i = (n + length) % length;
    let x = rumble[0].high(left[i] * gain);
    let y = rumble[1].high(right[i] * gain);
    const now = (x * x + y * y) * 0.5;
    power += (now - power) * (now > power ? 0.0012 : 0.00012);
    const level = Math.sqrt(power);
    if (level > THRESHOLD) {
      const less = (THRESHOLD / level) ** 0.45;
      x *= less;
      y *= less;
    }
    const place = ((n % LOOK) + LOOK) % LOOK;
    const old = n - LOOK;
    // what is needed for everything that waits
    held[place] = Math.min(1, TOP / Math.max(Math.abs(x), Math.abs(y), 1e-9));
    let need = 1;
    if (limit < 1 || held[place] < 1) for (let k = 0; k < LOOK; k++) need = Math.min(need, held[k]);
    limit = need < limit ? limit + (need - limit) * 0.03 : Math.min(1, limit + (need - limit) * 0.0002);
    if (old >= 0 && old < length) {
      if (limit < 0.99) limited++;
      out[0][old] = waiting[0][place] * limit;
      out[1][old] = waiting[1][place] * limit;
    }
    waiting[0][place] = x;
    waiting[1][place] = y;
  }
  const samples = new Int16Array(length * 2);
  let over = 0;
  for (let i = 0; i < length; i++) {
    for (let side = 0; side < 2; side++) {
      const x = out[side][i];
      if (Math.abs(x) > 0.985) over++;
      samples[i * 2 + side] = Math.round(clamp(x, -0.985, 0.985) * 32767);
    }
  }
  return { samples, sides: { left: out[0], right: out[1] }, limited: limited / length, over };
}
