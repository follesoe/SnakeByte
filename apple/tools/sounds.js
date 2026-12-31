// Turns the music and the effects of the Xbox version into files for the app. The music is composed and played by
// ../../xbox/tools, and "make" in ../../xbox writes it to xbox/sounds.
//
//     node tools/sounds.js
//
// Needs a Mac, for afconvert.

import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

const here = import.meta.dirname, from = path.join(here, "../../xbox/sounds"), to = path.join(here, "../SnakeByte/Sounds");
const TUNES = ["king", "slither", "fugue", "storm", "newworld", "moonlight"];
const EFFECTS = ["bite", "gate", "late", "crash", "climb", "perfect", "over", "tick", "start"];

function wav(samples, rate, channels) {
    const header = Buffer.alloc(44);
    header.write("RIFF", 0);
    header.writeUInt32LE(36 + samples.length, 4);
    header.write("WAVEfmt ", 8);
    header.writeUInt32LE(16, 16);
    header.writeUInt16LE(1, 20);
    header.writeUInt16LE(channels, 22);
    header.writeUInt32LE(rate, 24);
    header.writeUInt32LE(rate * channels * 2, 28);
    header.writeUInt16LE(channels * 2, 32);
    header.writeUInt16LE(16, 34);
    header.write("data", 36);
    header.writeUInt32LE(samples.length, 40);
    return Buffer.concat([header, samples]);
}

fs.mkdirSync(to, { recursive: true });
for (const tune of TUNES) {
    const file = path.join(os.tmpdir(), `snakebyte-${process.pid}-${tune}.wav`);
    fs.writeFileSync(file, wav(fs.readFileSync(path.join(from, tune + ".pcm")), 48000, 2));
    execFileSync("afconvert", ["-f", "m4af", "-d", "aac", "-b", "160000", "-q", "127", "-s", "2", file, path.join(to, tune + ".m4a")]);
    fs.unlinkSync(file);
}
const all = fs.readFileSync(path.join(from, "effects.pcm"));
let at = EFFECTS.length * 4;
EFFECTS.forEach((name, i) => {
    const length = all.readUInt32LE(i * 4) * 2;
    fs.writeFileSync(path.join(to, name + ".wav"), wav(all.subarray(at, at + length), 22050, 1));
    at += length;
});
if (at !== all.length)
    throw new Error("effects.pcm has another length");
