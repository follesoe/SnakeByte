// What is in the films for the App Store: node tools/store/films.js FOLDER [device,device] [language,language]
// writes the jobs for the film maker in the app (Play/Film.swift), and tools/store/films.sh has them made.
import path from 'node:path';

import { devices, words } from './devices.js';

// The films have the end of the music of the volcano, from its 20th bar on, and every scene begins with a bar. Its tempo is in
// tools/music/songs.js.
const FIRST = 20, tempo = [[8, 120], [8, 130], [8, 140], [8, 150], [4, 154]];
/** When this bar begins, in seconds */
const time = bar => tempo.reduce(([sum, left], [bars, beats]) => [sum + Math.min(left, bars) * 240 / beats, Math.max(0, left - bars)], [0, bar])[0];

// The moments are those of the climb in pictures.js, chosen so that the snake eats something in them, or goes through the gate.
const meadow = { scene: { maze: 3, eaten: 0, after: 3 } };
const two = { words: 'two', scene: { duel: 'together', maze: 13, after: 9, seed: 3 } };
const start = [
  { bar: 20, words: 'worlds', scene: { title: true, lens: 0.9, up: 2.4 } },
  { bar: 22, words: 'climb', scene: { maze: 4, eaten: 5, after: 1.4 } },
];
const middle = [
  { bar: 26, words: 'gate', scene: { maze: 23, eaten: 9, after: 0.2 } },
  { bar: 29, words: 'tail', scene: { maze: 20, eaten: 8, after: 2 } },
  // six of them, each with an apple on the beat
  ...[[9, 8, 0.65], [12, 7, 0.45], [13, 7, 0.25], [18, 5, 0.75], [27, 8, 0.35], [30, 8, 0.75]].map(([maze, eaten, after], i) => ({ bar: 31 + i / 2, words: 'mazes', scene: { maze, eaten, after } })),
];
const roof = { bar: 34, words: 'roof', scene: { roof: 12.5 } };
// a little longer than the music
const END = time(36) + 0.7;

const upright = take => take.scene.title ? { ...take, scene: { title: true, lens: 0.52, up: 1.6 } } : take.scene.roof ? { ...take, scene: { ...take.scene, lens: 0.72, up: 3.2 } } : take;
const films = {
  // the one of the large iPhones is for all of them
  iphone: { file: 'iphone_67', size: [443, 960], scale: 2, high: 128, takes: [...start, { bar: 24, words: 'thumb', ...meadow }, ...middle, roof].map(upright) },
  ipad: { file: 'ipad_pro_3gen_129', size: [1376, 1032], scale: 1600 / 1376, takes: [...start, { bar: 24, words: 'swipe', ...meadow }, ...middle, roof] },
  mac: { file: 'desktop', size: [1440, 810], scale: 4 / 3, high: 116, takes: [...start, { bar: 24, ...two }, ...middle, roof] },
  tv: { file: 'apple_tv', size: [1920, 1080], scale: 1, takes: [...start, { bar: 24, ...two }, ...middle, roof] },
  vision: {
    file: 'apple_vision_pro', size: [1920, 1080], scale: 2,
    takes: [
      { bar: 20, words: 'table', scene: { maze: 6, eaten: 0, after: 2.3 } }, start[1], { bar: 24, words: 'hand', ...meadow }, ...middle,
      { bar: 34, words: 'high', scene: { maze: 30, eaten: 9, after: 2.1 } },
    ],
  },
};

const [folder, onlyDevices, onlyLanguages] = process.argv.slice(2);
if (!folder) throw new Error('Where to?');
const wanted = (list, name) => !list || list === 'all' || list.split(',').includes(name), jobs = [];
const seconds = (takes, i) => (i + 1 < takes.length ? time(takes[i + 1].bar) : END) - time(takes[i].bar);
// for the simulator: the same scenes for -moments, each with how many pictures it has, counted as in Film.swift
if (folder === 'moments') {
  const { takes } = films.vision, until = i => Math.round(((takes[i] ? time(takes[i].bar) : END) - time(FIRST)) * 30);
  process.stdout.write(takes.map(({ scene }, i) => [scene.maze, scene.eaten, scene.after, until(i + 1) - until(i)].join('/')).join(','));
  process.exit();
}
for (const [name, film] of Object.entries(films)) {
  if (!wanted(onlyDevices, name)) continue;
  const { store, part, ...device } = devices[name], { takes, file, ...rest } = film;
  for (const [language, text] of Object.entries(words)) {
    if (!wanted(onlyLanguages, language)) continue;
    jobs.push({
      ...device, ...rest, language: text.app, tune: 'volcano', from: time(FIRST), file: path.resolve(folder, store, language, `${file}.mp4`),
      takes: takes.map((take, i) => ({
        seconds: seconds(takes, i), scene: take.scene, words: text[take.words], note: take.scene.maze > 6 || take.scene.roof ? text.buy : undefined,
        ...(part && { photos: path.resolve(process.env.FRAMES ?? 'frames', text.app, String(i + 1)), part }),
      })),
    });
  }
}
process.stdout.write(JSON.stringify(jobs));
