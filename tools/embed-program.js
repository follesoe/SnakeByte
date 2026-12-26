/**
 * Writes site/js/program.js from the original files in original/.
 *
 * The page carries the program inside a script, because some networks refuse to load anything called .EXE.
 *
 *   npm run embed
 */

import { readFileSync, writeFileSync } from 'node:fs';

const original = (name) => readFileSync(new URL(`../original/${name}`, import.meta.url)).toString('base64');

// an empty high score list: eight entries of 15 spaces and 11 zero bytes
const empty = Buffer.concat(Array(8).fill(Buffer.concat([Buffer.alloc(15, ' '), Buffer.alloc(11)])));

const source = `/**
 * Snake-Byte 2.41, (C) 1983 Roland Jakobs: the original program files, unmodified.
 * Written by tools/embed-program.js from the files in original/. Do not edit.
 */

export const DISK = {
  exe: '${original('SNAKE.EXE')}',
  chr: '${original('SNAKE.CHR')}',
  // The list on the disk held other players' names. This one is empty, so everyone starts fresh.
  top: '${empty.toString('base64')}',
};

export const decode = (text) => Uint8Array.from(atob(text), (character) => character.charCodeAt(0));
export const encode = (bytes) => btoa(String.fromCharCode(...bytes));
`;

writeFileSync(new URL('../site/js/program.js', import.meta.url), source);
