// Plays the music, and writes it as sound files.
//
//     node tools/music/render.js FOLDER [--wav] [song ... | effects]
//
// With --wav the songs are also written as they are before they are packed. Each song has a process of its own, so all of them take about as long as the slowest one.

import { execFileSync, spawn } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { EFFECTS } from "./effects.js";
import { RATE, SONGS } from "./songs.js";

/** 16 bit samples as a WAV file */
export function wav(samples, rate, channels) {
    const data = Buffer.from(samples.buffer, samples.byteOffset, samples.byteLength);
    const header = Buffer.alloc(44);
    header.write("RIFF", 0);
    header.writeUInt32LE(36 + data.length, 4);
    header.write("WAVEfmt ", 8);
    header.writeUInt32LE(16, 16);
    header.writeUInt16LE(1, 20);
    header.writeUInt16LE(channels, 22);
    header.writeUInt32LE(rate, 24);
    header.writeUInt32LE(rate * channels * 2, 28);
    header.writeUInt16LE(channels * 2, 32);
    header.writeUInt16LE(16, 34);
    header.write("data", 36);
    header.writeUInt32LE(data.length, 40);
    return Buffer.concat([header, data]);
}

const [folder, ...rest] = process.argv.slice(2), keeps = rest.includes("--wav"), names = rest.filter((name) => name !== "--wav");
if (!folder) throw new Error("where to?");
fs.mkdirSync(folder, { recursive: true });
if (names[0] === "effects") {
    for (const [name, make] of Object.entries(EFFECTS)) fs.writeFileSync(path.join(folder, name + ".wav"), wav(make(), RATE, 1));
} else if (names.length === 1) {
    const [name] = names, started = Date.now(), { samples, limited, over } = SONGS[name]();
    const file = path.join(folder, name + ".wav");
    fs.writeFileSync(file, wav(samples, RATE, 2));
    execFileSync("afconvert", ["-f", "m4af", "-d", "aac", "-b", "192000", "-q", "127", "-s", "2", file, path.join(folder, name + ".m4a")]);
    if (!keeps) fs.unlinkSync(file);
    console.log(`${name}: ${(samples.length / 2 / RATE).toFixed(1)} s, limited ${(limited * 100).toFixed(1)} %, over ${over}, made in ${((Date.now() - started) / 1000).toFixed(0)} s`);
} else {
    const waiting = names.length ? names : Object.keys(SONGS);
    const next = () => {
        const name = waiting.shift();
        if (name) spawn(process.execPath, [fileURLToPath(import.meta.url), folder, name, ...(keeps ? ["--wav"] : [])], { stdio: "inherit" }).on("exit", (code) => { process.exitCode ||= code; next(); });
    };
    for (let i = 0; i < 5; i++) next();
}
