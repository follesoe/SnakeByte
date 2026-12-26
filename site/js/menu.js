/**
 * The settings menu, drawn on the tube in the game's own characters over a frozen picture of the game.
 *
 * Rows come in three kinds:
 *   { label, key, options: [[value, text], ...] }     a choice; text may be a function
 *   { label, key, min, max, step, unit }              a slider
 *   { label, action }                                 a command
 */

import { COLUMNS, HIGHLIGHT, REVERSE, SCREEN, SCREEN_BYTES } from './machine.js';

const FONT_CELL = 1024; // the menu keeps its own copy of the characters here, clear of the game's
const GAME_FONT_BYTES = 0x4000;

const LEFT = 9;
const TOP = 1;
const WIDTH = 62;
const FIRST_ROW = 5;
const VALUE = 24; // where values start, counted from the left edge
const SLIDER = 20;

const HEAD = '\xc2\xc3';
const BODY = '\xda\xdb';
const TAIL = '\xca\xcb';
const SAMPLE_LENGTH = 9;

export class Menu {
  /**
   * @param {object[]} rows
   * @param {Uint8Array} font the game's characters
   * @param {{get: (key) => any, set: (key, value) => void, close: () => void}} actions
   */
  constructor(rows, font, actions) {
    this.rows = rows;
    this.actions = actions;
    this.mem = new Uint8Array(0x100000);
    this.mem.set(font, FONT_CELL * 32);
    this.selected = 0;
    this.dragging = null;
    this.open = false;
  }

  /** Opens over a copy of the machine's screen. */
  show(machine) {
    this.mem.set(machine.mem.subarray(0, GAME_FONT_BYTES));
    this.refresh(machine);
    this.selected = 0;
    this.open = true;
  }

  refresh(machine) {
    this.mem.set(machine.mem.subarray(SCREEN, SCREEN + SCREEN_BYTES), SCREEN);
  }

  // --- Drawing ---------------------------------------------------------------------------------------------

  put(x, y, text, attributes = 0) {
    let address = SCREEN + (y * COLUMNS + x) * 2;
    for (let i = 0; i < text.length; i++, address += 2) {
      const word = (FONT_CELL + text.charCodeAt(i)) | attributes;
      this.mem[address] = word;
      this.mem[address + 1] = word >> 8;
    }
  }

  /** @param {number} now milliseconds. @param {number} pace milliseconds per move of the game */
  draw(now, pace) {
    const height = this.rows.length + 8;
    const bottom = TOP + height - 1;

    for (let y = TOP; y <= bottom; y++) {
      const edge = y === TOP || y === bottom;
      this.put(LEFT, y, ' '.repeat(WIDTH), edge ? REVERSE : 0);
      this.put(LEFT, y, '  ', REVERSE);
      this.put(LEFT + WIDTH - 2, y, '  ', REVERSE);
    }
    this.put(LEFT + 5, TOP + 1, 'S E T T I N G S', HIGHLIGHT);
    this.put(LEFT + 5, TOP + 2, TAIL + BODY.repeat(24) + HEAD, HIGHLIGHT);
    this.rows.forEach((row, i) => this.drawRow(row, FIRST_ROW + i, i === this.selected));
    this.drawSample(bottom - 2, Math.floor(now / pace));
    this.put(LEFT + 5, bottom - 1, 'Arrows choose and change    Esc goes back to the game');
  }

  drawRow(row, y, selected) {
    const attributes = selected ? REVERSE : 0;
    const value = row.key && this.actions.get(row.key);
    this.put(LEFT + 4, y, ` ${row.label}`.padEnd(WIDTH - 8), attributes);
    if (row.options) {
      const [, text] = row.options.find(([option]) => option === value) || row.options[0];
      const shown = typeof text === 'function' ? text() : text;
      this.put(LEFT + VALUE, y, selected ? `< ${shown} >` : `  ${shown}`, attributes);
    } else if (row.key) {
      const filled = Math.round(((value - row.min) / (row.max - row.min)) * SLIDER);
      this.put(LEFT + VALUE, y, '.'.repeat(SLIDER), attributes);
      this.put(LEFT + VALUE, y, ' '.repeat(filled), attributes ^ REVERSE);
      this.put(LEFT + VALUE + SLIDER + 2, y, `${value}${row.unit}`, attributes);
    }
  }

  /** A snake that keeps moving at the game's pace, so that ghosting and speed can be judged while tuning. */
  drawSample(y, move) {
    const lane = WIDTH - 8;
    const step = move % (lane / 2 + SAMPLE_LENGTH);
    for (let i = 0; i < SAMPLE_LENGTH; i++) {
      const x = (step - i) * 2;
      if (x < 0 || x >= lane) continue;
      this.put(LEFT + 4 + x, y, i === 0 ? HEAD : i === SAMPLE_LENGTH - 1 ? TAIL : BODY, HIGHLIGHT);
    }
  }

  // --- Choosing --------------------------------------------------------------------------------------------

  change(direction) {
    const row = this.rows[this.selected];
    const { get, set } = this.actions;
    if (row.options) {
      const { length } = row.options;
      const current = row.options.findIndex(([option]) => option === get(row.key));
      set(row.key, row.options[(current + direction + length) % length][0]);
    } else if (row.key) {
      set(row.key, Math.min(row.max, Math.max(row.min, get(row.key) + direction * row.step)));
    }
  }

  choose() {
    const row = this.rows[this.selected];
    if (row.action) row.action();
    else if (row.options) this.change(1);
  }

  key(name) {
    const { length } = this.rows;
    switch (name) {
      case 'Escape':
        this.actions.close();
        break;
      case 'ArrowUp':
        this.selected = (this.selected + length - 1) % length;
        break;
      case 'ArrowDown':
        this.selected = (this.selected + 1) % length;
        break;
      case 'ArrowLeft':
        this.change(-1);
        break;
      case 'ArrowRight':
        this.change(1);
        break;
      case 'Enter':
      case ' ':
        this.choose();
        break;
    }
  }

  /** Mouse or finger over a character cell. */
  hover(column, line) {
    if (this.dragging) this.slide(column);
    else if (this.rowAt(column, line)) this.selected = Math.floor(line) - FIRST_ROW;
  }

  press(column, line) {
    const row = this.rowAt(column, line);
    if (!row) return;
    this.selected = Math.floor(line) - FIRST_ROW;
    if (!row.key || row.options) this.choose();
    else if (column >= LEFT + VALUE - 1 && column <= LEFT + VALUE + SLIDER + 1) {
      this.dragging = row;
      this.slide(column);
    }
  }

  release() {
    this.dragging = null;
  }

  rowAt(column, line) {
    return column >= LEFT + 2 && column <= LEFT + WIDTH - 2 ? this.rows[Math.floor(line) - FIRST_ROW] : undefined;
  }

  slide(column) {
    const { key, min, max, step } = this.dragging;
    const part = Math.min(1, Math.max(0, (column - LEFT - VALUE) / SLIDER));
    this.actions.set(key, Math.round((min + part * (max - min)) / step) * step);
  }
}
