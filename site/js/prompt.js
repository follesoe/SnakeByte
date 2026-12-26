/**
 * A small imitation of the MS-DOS prompt: just enough to type SNAKE.
 * The wording follows the MS-DOS 2 files on the original disks. No Microsoft code is included.
 */

import { REVERSE } from './machine.js';

/** The files as they were on the disk, with their real sizes and dates. */
const DIRECTORY = [
  'SNAKE    EXE     47872   1-19-84   5:21p',
  'SNAKE    TOP       208   1-29-84   1:33p',
  'SNAKE    CHR      8320  12-12-83   6:17p',
];

const BACKSPACE = 8;
const ENTER = 13;
const LONGEST_LINE = 60;

export class Prompt {
  /**
   * @param {Machine} machine whose console to use
   * @param {string} hint shown under the version, or '' to continue on the current screen
   * @param {() => void} start called when SNAKE is entered
   */
  constructor(machine, hint, start) {
    this.machine = machine;
    this.start = start;
    this.line = '';
    this.cursorOn = false;
    this.print(hint ? `MS-DOS Version 2.11\r\n\r\n${hint}\r\n` : '\r\n');
    this.ask('\r\nA>');
  }

  print(text) {
    for (let i = 0; i < text.length; i++) this.machine.print(text.charCodeAt(i));
  }

  ask(prompt) {
    this.line = '';
    this.print(prompt);
  }

  /** Shows or hides the block after the text. */
  cursor(on) {
    if (on === this.cursorOn) return;
    this.cursorOn = on;
    const { machine } = this;
    machine.setCell(machine.x, machine.y, (machine.fontBase + 32) | (on ? REVERSE : 0));
  }

  key(code) {
    this.cursor(false);
    if (code === ENTER) this.enter();
    else if (code === BACKSPACE && this.line) {
      this.line = this.line.slice(0, -1);
      this.print('\b \b');
    } else if (code >= 32 && this.line.length < LONGEST_LINE) {
      const character = String.fromCharCode(code);
      this.line += character;
      this.print(character);
    }
  }

  enter() {
    const command = this.line.trim().toUpperCase().replace(/\s+/g, ' ');
    this.print('\r\n');
    switch (command) {
      case 'SNAKE':
      case 'SNAKE.EXE':
        this.start();
        return;
      case 'CLS':
        this.print('\x1bE');
        this.ask('A>');
        return;
      case 'DIR':
        this.print('\r\n Volume in drive A has no label\r\n Directory of  A:\\\r\n\r\n');
        this.print(`${DIRECTORY.join('\r\n')}\r\n        ${DIRECTORY.length} File(s)\r\n`);
        break;
      case 'VER':
        this.print('\r\nMS-DOS Version 2.11\r\n');
        break;
      case '':
        break;
      default:
        this.print('Bad command or file name\r\n');
    }
    this.ask('\r\nA>');
  }
}
