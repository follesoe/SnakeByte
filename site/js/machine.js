/**
 * A stand-in for the Apricot PC around the processor: DOS calls, console and screen memory.
 * It contains no manufacturer ROM code. The game program itself runs unmodified.
 */

import { CPU, AX, BX, CX, DX, SP, CS, DS, ES, SS } from './cpu.js';

/** Screen memory: 80 x 25 words. The low 11 bits pick a character cell, the top four are attributes. */
export const SCREEN = 0xf0000;
export const COLUMNS = 80;
export const ROWS = 25;
export const SCREEN_BYTES = COLUMNS * ROWS * 2;

export const REVERSE = 0x8000;
export const HIGHLIGHT = 0x4000;
export const UNDERLINE = 0x2000;

/** 15 MHz crystal divided by three. */
export const CLOCK = 5e6;

/**
 * Real clocks per published clock.
 *
 * Intel's tables assume that every instruction byte is already waiting in the queue. The delay loop that makes
 * up 94% of each move jumps back every few instructions, which empties the queue: recordings of real chips
 * (github.com/SingleStepTests/8086) show 91 clocks a round instead of 81. The Apricot adds a wait state when the
 * screen is using the memory, about 1.5 clocks more.
 */
export const STRETCH = 1.142;

/** Where version 2.41 keeps its high score table: 8 entries of 26 bytes. */
const SCORES = 0x26372;
const SCORES_BYTES = 8 * 26;

const PSP = 0x1000; // segment of the DOS program prefix; the program follows 16 paragraphs later
const STUB = 0xe000; // segment that unused interrupt vectors point at
const COST_CHARACTER = 2000; // estimated clocks DOS spends per printed character
const COST_CALL = 800; // and per call

export class Machine {
  /**
   * @param {{exe: Uint8Array, chr: Uint8Array, top: Uint8Array}} disk the files on the game disk
   * @param {object} options
   * @param {Uint8Array} options.glyphs character shapes to use until the game loads its own
   * @param {() => Date} [options.now] the machine's clock
   * @param {number} [options.fontBase] the character cell that holds character 0
   */
  constructor(disk, { glyphs, now = () => new Date(), fontBase = 100 }) {
    this.mem = new Uint8Array(0x100000);
    this.cpu = new CPU(this.mem);
    this.cpu.onInt = (n) => this.interrupt(n);
    this.now = now;
    this.fontBase = fontBase;
    this.files = { 'SNAKE.CHR': disk.chr.slice(), 'SNAKE.TOP': disk.top.slice() };

    this.keys = []; // typed but not yet read by the program
    this.waiting = false; // stopped until a key arrives
    this.done = false; // the program has ended
    this.debt = 0; // clocks still owed from the previous run()

    this.x = this.y = this.attributes = 0;
    this.escape = '';
    this.transfer = (PSP << 4) + 0x80;

    this.mem.set(glyphs, fontBase * 32);
    this.clearFrom(0);
    this.load(disk.exe);
  }

  /** Loads a DOS .EXE file: copy the image, then add the load address to every relocated word. */
  load(exe) {
    const view = new DataView(exe.buffer, exe.byteOffset);
    const header = (i) => view.getUint16(i * 2, true);
    const { cpu, mem } = this;
    const segment = PSP + 16;
    const end = header(2) * 512 - (header(1) ? 512 - header(1) : 0);

    mem.set(exe.subarray(header(4) * 16, end), segment * 16);
    for (let i = 0; i < header(3); i++) {
      const entry = header(12) + 4 * i;
      const address = (segment + view.getUint16(entry + 2, true)) * 16 + view.getUint16(entry, true);
      this.writeWord(address, this.readWord(address) + segment);
    }
    for (let i = 0; i < 256; i++) {
      this.writeWord(i * 4, i);
      this.writeWord(i * 4 + 2, STUB);
      mem[STUB * 16 + i] = 0xcf; // iret
    }
    mem.set([0xcd, 0x20, 0, 0x90, 0, 0xcd, 0x21, 0xcb], PSP * 16);
    mem[PSP * 16 + 0x81] = 13;

    cpu.segs[CS] = segment + header(11);
    cpu.ip = header(10);
    cpu.segs[SS] = segment + header(7);
    cpu.regs[SP] = header(8);
    cpu.segs[DS] = cpu.segs[ES] = PSP;
  }

  /** Runs for a number of clocks, or until the program waits for a key or ends. */
  run(clocks) {
    const { cpu, keys } = this;
    const start = cpu.cycles;
    let budget = clocks + this.debt;
    while (!this.done && cpu.cycles - start < budget) {
      if (this.waiting && !keys.length) {
        budget = cpu.cycles - start;
        break;
      }
      this.waiting = false;
      cpu.step();
    }
    this.debt = this.done || this.waiting ? 0 : budget - (cpu.cycles - start);
  }

  readWord(address) {
    return this.mem[address] | (this.mem[address + 1] << 8);
  }

  writeWord(address, value) {
    this.mem[address] = value;
    this.mem[address + 1] = value >> 8;
  }

  /** The program's live high score table. */
  scoreTable() {
    return this.mem.slice(SCORES, SCORES + SCORES_BYTES);
  }

  /** The screen as plain text, 25 lines. */
  text() {
    let text = '';
    for (let i = 0; i < COLUMNS * ROWS; i++) {
      const code = (this.readWord(SCREEN + i * 2) & 0x7ff) - this.fontBase;
      text += code > 32 && code < 127 ? String.fromCharCode(code) : ' ';
      if (i % COLUMNS === COLUMNS - 1) text += '\n';
    }
    return text;
  }

  // --- Console: 80 x 25 with VT52-style escape codes -------------------------------------------------------

  setCell(x, y, word) {
    this.writeWord(SCREEN + (y * COLUMNS + x) * 2, word);
  }

  clearFrom(cell) {
    for (let i = cell; i < COLUMNS * ROWS; i++) this.writeWord(SCREEN + i * 2, this.fontBase + 32);
  }

  lineFeed() {
    if (this.y < ROWS - 1) {
      this.y++;
      return;
    }
    this.mem.copyWithin(SCREEN, SCREEN + COLUMNS * 2, SCREEN + SCREEN_BYTES);
    this.clearFrom(COLUMNS * (ROWS - 1));
  }

  print(code) {
    this.cpu.cycles += COST_CHARACTER;
    if (this.escape) this.escapeCode(code);
    else if (code === 27) this.escape = '\x1b';
    else if (code === 13) this.x = 0;
    else if (code === 10) this.lineFeed();
    else if (code === 8) this.x = Math.max(0, this.x - 1);
    else if (code >= 32) {
      this.setCell(this.x, this.y, (this.fontBase + code) | this.attributes);
      if (++this.x === COLUMNS) {
        this.x = 0;
        this.lineFeed();
      }
    }
  }

  escapeCode(code) {
    const sequence = (this.escape += String.fromCharCode(code));
    switch (sequence[1]) {
      case 'Y': // move to row, column
        if (sequence.length < 4) return;
        this.y = Math.min(ROWS - 1, Math.max(0, sequence.charCodeAt(2) - 32));
        this.x = Math.min(COLUMNS - 1, Math.max(0, sequence.charCodeAt(3) - 32));
        break;
      case 'x': // set and reset modes: nothing the game depends on
      case 'y':
        if (sequence.length < 3) return;
        break;
      case 'E':
        this.clearFrom(0);
        this.x = this.y = 0;
        break;
      case 'H':
        this.x = this.y = 0;
        break;
      case 'J':
        this.clearFrom(this.y * COLUMNS + this.x);
        break;
      case 'K':
        for (let x = this.x; x < COLUMNS; x++) this.setCell(x, this.y, this.fontBase + 32);
        break;
      case 'A':
        this.y = Math.max(0, this.y - 1);
        break;
      case 'B':
        this.y = Math.min(ROWS - 1, this.y + 1);
        break;
      case 'C':
        this.x = Math.min(COLUMNS - 1, this.x + 1);
        break;
      case 'D':
        this.x = Math.max(0, this.x - 1);
        break;
      case 'p':
        this.attributes |= REVERSE;
        break;
      case 'q':
        this.attributes &= ~REVERSE;
        break;
      case '(':
        this.attributes |= HIGHLIGHT;
        break;
      case ')':
        this.attributes &= ~HIGHLIGHT;
        break;
      case '0':
        this.attributes |= UNDERLINE;
        break;
      case '1':
        this.attributes &= ~UNDERLINE;
        break;
    }
    this.escape = '';
  }

  // --- Interrupts ------------------------------------------------------------------------------------------

  /** Returns false for interrupts the program handles itself: 34h to 3Dh, its floating point library. */
  interrupt(n) {
    if (n === 0x20) this.done = true;
    else if (n === 0x21) this.dos();
    else return this.readWord(n * 4 + 2) === STUB;
    return true;
  }

  dos() {
    const { cpu, keys } = this;
    const { regs, segs } = cpu;
    const call = regs[AX] >> 8;
    const al = regs[AX] & 255;
    const dl = regs[DX] & 255;
    const pointer = (segs[DS] << 4) + regs[DX];
    cpu.cycles += COST_CALL;

    switch (call) {
      case 0x00:
      case 0x4c:
        this.done = true;
        break;
      case 0x01: // wait for a key, with echo
      case 0x07: // and without
      case 0x08:
        if (!keys.length) {
          cpu.ip = (cpu.ip - 2) & 0xffff; // try again when a key arrives
          this.waiting = true;
          break;
        }
        cpu.setReg8(0, keys.shift());
        if (call === 1 && (regs[AX] & 255) >= 32) this.print(regs[AX] & 255);
        break;
      case 0x02:
        this.print(dl);
        break;
      case 0x06: // direct console: this is how the game reads the keyboard once per move
        if (dl !== 255) this.print(dl);
        else {
          cpu.zf = keys.length ? 0 : 1;
          cpu.setReg8(0, keys.length ? keys.shift() : 0);
        }
        break;
      case 0x09:
        for (let a = pointer; this.mem[a] !== 36; a++) this.print(this.mem[a]);
        break;
      case 0x0b:
        cpu.setReg8(0, keys.length ? 255 : 0);
        break;
      case 0x0c:
        keys.length = 0;
        cpu.setReg8(0, 0);
        break;
      case 0x19:
        cpu.setReg8(0, 1);
        break;
      case 0x1a:
        this.transfer = pointer;
        break;
      case 0x25:
        this.writeWord(al * 4, regs[DX]);
        this.writeWord(al * 4 + 2, segs[DS]);
        break;
      case 0x35:
        regs[BX] = this.readWord(al * 4);
        segs[ES] = this.readWord(al * 4 + 2);
        break;
      case 0x2a: {
        const date = this.now();
        regs[CX] = date.getFullYear();
        regs[DX] = ((date.getMonth() + 1) << 8) | date.getDate();
        cpu.setReg8(0, date.getDay());
        break;
      }
      case 0x2c: {
        const time = this.now();
        regs[CX] = (time.getHours() << 8) | time.getMinutes();
        regs[DX] = (time.getSeconds() << 8) | (time.getMilliseconds() / 10);
        break;
      }
      case 0x30:
        regs[AX] = 0x0b02; // version 2.11
        regs[BX] = regs[CX] = 0;
        break;
      case 0x0f:
      case 0x10:
      case 0x13:
      case 0x14:
      case 0x15:
      case 0x16:
      case 0x21:
      case 0x22:
      case 0x27:
      case 0x28:
        this.fileCall(call, pointer);
        break;
    }
  }

  /** File access through DOS 1 file control blocks, against the files kept in this.files. */
  fileCall(call, block) {
    const { cpu, files, mem } = this;
    const field = (offset, length) =>
      String.fromCharCode(...mem.subarray(block + offset, block + offset + length))
        .trim()
        .toUpperCase();
    const name = `${field(1, 8)}.${field(9, 3)}`;
    const status = (value) => cpu.setReg8(0, value);
    status(0);

    if (call === 0x0f || call === 0x16) {
      // open, create
      if (call === 0x16) files[name] = new Uint8Array(0);
      else if (!files[name]) return status(255);
      this.writeWord(block + 12, 0);
      this.writeWord(block + 14, 128);
      this.writeWord(block + 16, files[name].length);
      this.writeWord(block + 18, 0);
      return;
    }
    if (call === 0x10) return; // close
    if (call === 0x13) {
      delete files[name];
      return;
    }
    if (!files[name]) return status(1);

    const sequential = call === 0x14 || call === 0x15;
    const blockwise = call === 0x27 || call === 0x28;
    const writing = call === 0x15 || call === 0x22 || call === 0x28;
    const size = this.readWord(block + 14) || 128;
    const count = blockwise ? cpu.regs[CX] : 1;
    const record = sequential
      ? this.readWord(block + 12) * 128 + mem[block + 32]
      : this.readWord(block + 33) + mem[block + 35] * 65536;
    const from = record * size;
    const bytes = count * size;
    let done = count;

    if (call === 0x28 && count === 0) {
      files[name] = resized(files[name], Math.min(from, 65536)); // writing nothing sets the length
      return;
    }
    if (writing) {
      if (from + bytes > 65536) return status(1);
      if (files[name].length < from + bytes) files[name] = resized(files[name], from + bytes);
      files[name].set(mem.subarray(this.transfer, this.transfer + bytes), from);
    } else {
      const data = files[name].subarray(from, from + bytes);
      if (!data.length) {
        if (blockwise) cpu.regs[CX] = 0;
        return status(1);
      }
      done = Math.ceil(data.length / size);
      mem.fill(0, this.transfer, this.transfer + done * size);
      mem.set(data, this.transfer);
      if (data.length < bytes) status(3);
    }

    const next = record + done;
    if (blockwise) {
      cpu.regs[CX] = done;
      this.writeWord(block + 33, next);
      mem[block + 35] = next >> 16;
    } else if (sequential) {
      this.writeWord(block + 12, next >> 7);
      mem[block + 32] = next & 127;
    }
  }
}

function resized(bytes, length) {
  const copy = new Uint8Array(length);
  copy.set(bytes.subarray(0, length));
  return copy;
}
