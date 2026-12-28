/** Pads the ROM to a whole number of 64 KB, and writes its size and checksum into the header. */

import { readFileSync, writeFileSync } from 'node:fs';

const [, , from, to] = process.argv;
const program = readFileSync(from);
const rom = Buffer.alloc(Math.ceil(program.length / 0x10000) * 0x10000, 0xff);
program.copy(rom);
if (rom.toString('latin1', 0x100, 0x110) !== 'SEGA MEGA DRIVE ')
  throw new Error('The header is not where it should be');
rom.writeUInt32BE(rom.length - 1, 0x1a4);
let sum = 0;
for (let i = 0x200; i < rom.length; i += 2) sum = (sum + rom.readUInt16BE(i)) & 0xffff;
rom.writeUInt16BE(sum, 0x18e);
writeFileSync(to, rom);
console.log(`${to}: ${program.length} bytes used of ${rom.length}, checksum ${sum.toString(16)}`);
