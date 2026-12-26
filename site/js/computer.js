/** The computer on the desk: switches between the DOS prompt and the game, and keeps the two in time. */

import { CLOCK, Machine, SCREEN, SCREEN_BYTES, STRETCH } from './machine.js';
import { DISK, decode, encode } from './program.js';
import { Prompt } from './prompt.js';
import { read, write } from './storage.js';
import { replaceOnScreen, translate } from './translation.js';

const FONT = decode(DISK.chr).subarray(128); // the first 128 bytes describe the character set
const CODES = 127;
const LONGEST_STEP = 100; // milliseconds; after a pause, continue instead of catching up
const TYPED_AHEAD = 16;

const LOADED_FONT = 0x800;
const LOADED_FONT_END = 0x3400;

/** What is on the screen, by a piece of its text. The first match counts. */
const SCREENS = [
  ['scores', /B E S T/],
  ['again', /Noch ein Spiel|Another game/],
  ['keys', /T A S T E N|C H O O S E/],
  ['instructions', /S P I E L A N|H O W   T O/],
  ['play', /BILDNR|MAZE /],
  ['title', /proudly/],
];

export { FONT };

export class Computer {
  constructor({ language, speed }) {
    this.language = language;
    this.speed = speed; // 1 is the speed of the real machine
    this.machine = null;
    this.prompt = null;
    this.mode = '';
    this.time = 0; // when the machine last ran
    this.paused = 0; // when the pause began, or 0
    this.lost = 0; // total time paused, which the machine's clock leaves out
    this.typing = 0;
  }

  /** Starts at the DOS prompt, with a clear screen and a hint, or below what the game left behind. */
  boot(hint) {
    clearTimeout(this.typing);
    const before = this.machine;
    this.savedScores = read('scores') || '';
    this.machine = new Machine(
      { exe: decode(DISK.exe), chr: decode(DISK.chr), top: this.loadScores() },
      { glyphs: FONT.subarray(0, CODES * 32), now: () => new Date(Date.now() - this.lost) },
    );
    if (this.language === 'en') translate(this.machine, 'en');
    if (!hint && before) {
      const { mem } = before;
      this.machine.mem.set(mem.subarray(SCREEN, SCREEN + SCREEN_BYTES), SCREEN);
      this.machine.mem.set(mem.subarray(LOADED_FONT, LOADED_FONT_END), LOADED_FONT);
      this.machine.x = before.x;
      this.machine.y = before.y;
    }
    this.prompt = new Prompt(this.machine, hint, () => {
      this.prompt = null;
      this.time = 0;
    });
    this.mode = 'dos';
  }

  /**
   * Runs the machine up to a moment on the page's clock. Called for every frame and before every key, so that a
   * key press reaches the game at the point in its loop where it was made.
   */
  advance(now) {
    const elapsed = this.time ? Math.min(now - this.time, LONGEST_STEP) : 0;
    this.time = Math.max(this.time, now);
    if (elapsed > 0 && !this.prompt && !this.paused) {
      this.machine.run(((elapsed / 1000) * CLOCK * this.speed) / STRETCH);
      // the suggested answer after a game blinks, so the program keeps writing its J
      if (this.language === 'en') replaceOnScreen(this.machine, '<J>', '<Y>');
    }
  }

  /** @param {number} code of the character. @param {number} now when it was pressed */
  press(code, now) {
    if (this.prompt) {
      this.prompt.key(code);
      return;
    }
    const yes = this.language === 'en' && this.mode === 'again' && (code | 32) === 121;
    this.advance(now);
    if (this.machine.keys.length < TYPED_AHEAD) this.machine.keys.push(yes ? 106 : code); // the game expects J
  }

  /** Types a line at a human pace. */
  type(text) {
    clearTimeout(this.typing);
    if (!text || !this.prompt) return;
    this.press(text.charCodeAt(0));
    this.typing = setTimeout(() => this.type(text.slice(1)), 130);
  }

  pause(now) {
    this.advance(now);
    this.paused = Date.now();
  }

  resume() {
    if (this.paused) this.lost += Date.now() - this.paused;
    this.paused = 0;
    this.time = 0;
  }

  speak(language) {
    this.language = language;
    translate(this.machine, language);
  }

  /** Notes which screen is showing, saves new scores, and goes back to DOS when the game has ended. */
  look() {
    if (!this.prompt) {
      const text = this.machine.text();
      const match = SCREENS.find(([, pattern]) => pattern.test(text));
      if (match) [this.mode] = match;
      if (this.mode === 'again') this.saveScores();
      if (this.machine.done) this.boot('');
    }
  }

  loadScores() {
    const { top } = DISK;
    const table = decode(this.savedScores || top);
    return table.length === decode(top).length ? table : decode(top);
  }

  saveScores() {
    const table = encode(this.machine.scoreTable());
    if (table === this.savedScores || table === DISK.top) return;
    this.savedScores = table;
    write('scores', table);
  }

  clearScores() {
    write('scores', null);
  }
}
