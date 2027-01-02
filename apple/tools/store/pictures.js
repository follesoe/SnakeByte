// What is on the pictures for the App Store: node tools/store/pictures.js FOLDER [device,device] [language,language] [picture,picture]
// writes the jobs for the painter in the app (Play/Poster.swift), and tools/store/pictures.sh has them painted.
import path from 'node:path';

import { devices, words } from './devices.js';

// Moments of one climb: in this maze, so many seconds after so many apples. See Journey in Poster.swift.
const scenes = {
  climb: { maze: 4, eaten: 8, after: 1.2 },
  worlds: { title: true, lens: 0.9, up: 2.4 },
  tail: { maze: 20, eaten: 9, after: 1.2 },
  gate: { maze: 23, eaten: 10, after: 2.3 },
  mazes: { maze: 9, eaten: 7, after: 1.2 },
  thumb: { maze: 17, eaten: 7, after: 1.2 },
  music: { maze: 12, eaten: 9, after: 1.2 },
  ads: { maze: 27, eaten: 9, after: 1.2 },
  high: { maze: 30, eaten: 9, after: 1.2 },
  two: { duel: 'together', maze: 13, after: 16, seed: 3 },
  side: { duel: 'apart', maze: 8, after: 15, seed: 5 },
  roof: { roof: 15 },
};
scenes.table = scenes.climb;
scenes.hand = scenes.swipe = scenes.keys = scenes.remote = scenes.thumb;

// In the order of the store. The first three are seen in the list of what somebody has searched for.
const sets = {
  iphone: ['climb', 'worlds', 'tail', 'gate', 'mazes', 'thumb', 'music', 'ads', 'high', 'roof'],
  ipad: ['climb', 'worlds', 'tail', 'gate', 'two', 'swipe', 'music', 'ads', 'high', 'roof'],
  mac: ['climb', 'worlds', 'two', 'tail', 'gate', 'keys', 'side', 'music', 'ads', 'roof'],
  vision: ['table', 'tail', 'gate', 'hand', 'mazes', 'music', 'ads', 'high'],
  tv: ['climb', 'worlds', 'two', 'tail', 'gate', 'remote', 'side', 'music', 'ads', 'roof'],
};
// An iPhone Duo has two screens, but only ten pictures for both. These are on the small one outside.
const outside = ['thumb', 'ads', 'high'];
sets.duo = sets.iphone.map(name => outside.includes(name) ? undefined : name);
sets.duo_outer = sets.iphone.map(name => outside.includes(name) ? name : undefined);

/** In a high picture one sees less to the sides, and so it is nearer to the snake. */
const upright = { worlds: { title: true, lens: 0.52, up: 1.6 }, roof: { roof: 16, lens: 0.72, up: 3.2 } };
const special = { iphone: upright, duo: upright };

/** What is behind the purchase says so. The small line is also there where a second player needs something. */
const note = (text, name, scene, device) => {
  if (name === 'two' && device === 'ipad') return text.pads;
  const last = Math.max(scene.maze ?? 0, scene.other ?? 0);
  return last > 6 || scene.roof ? text.buy : undefined;
};

const [folder, onlyDevices, onlyLanguages, onlyPictures] = process.argv.slice(2);
if (!folder) throw new Error('Where to?');
// for the simulator: the moments for -moments, and the languages of the game
if (folder === 'moments') {
  process.stdout.write(sets.vision.map(name => [scenes[name].maze, scenes[name].eaten, scenes[name].after].join('/')).join(','));
  process.exit();
} else if (folder === 'languages') {
  process.stdout.write([...new Set(Object.values(words).map(text => text.app))].join('\n') + '\n');
  process.exit();
}
const wanted = (list, name) => !list || list === 'all' || list.split(',').includes(name), jobs = [];
for (const [name, device] of Object.entries(devices)) {
  if (!wanted(onlyDevices, name)) continue;
  for (const [language, text] of Object.entries(words)) {
    if (!wanted(onlyLanguages, language)) continue;
    sets[name].forEach((picture, i) => {
      if (!picture || !wanted(onlyPictures, picture)) return;
      const { store, file, part, ...rest } = device, scene = { ...scenes[picture], ...special[name]?.[picture] };
      const photo = part && { file: path.resolve(process.env.PHOTOS ?? 'photos', text.app, `${i + 1}.png`), part };
      jobs.push({
        ...rest, ...(photo ? { photo } : { scene }), words: text[picture], note: note(text, picture, scene, name), language: text.app,
        file: path.resolve(folder, store, language, `${String(i + 1).padStart(2, '0')}_${file}_${picture}.jpg`),
      });
    });
  }
}
// At the top of the page of the game, and in the list of what somebody has searched for. They have no words, so they are for everybody,
// and the store may cut off much of their edges.
const wide = {
  header: { size: [1920, 823], file: 'header.png', scene: { title: true, lens: 1.3, up: 3, eye: -2.2, within: [0.29, 0.3, 0.71, 0.7] } },
  // 3840 x 2560 would be allowed too, but is too large for RealityKit
  search: { size: [1920, 1280], scale: 1.5, file: 'search.jpg', scene: { title: true, lens: 1.35, up: 2, eye: -1.8, within: [0.22, 0.3, 0.78, 0.7] } },
};
if (!onlyDevices || onlyDevices === 'all' || onlyDevices.includes('wide')) {
  for (const { file, ...job } of Object.values(wide)) jobs.push({ scale: 2, ...job, device: 'mac', file: path.resolve(folder, '../creative', file) });
}
process.stdout.write(JSON.stringify(jobs));
