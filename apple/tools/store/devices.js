// What the pictures and the films for the App Store have in common
import fs from 'node:fs';

/** In all the languages of the store */
export const words = JSON.parse(fs.readFileSync(new URL('words.json', import.meta.url)));

/** Sizes in points, how many pixels make one, what the system keeps free, and how high the place for the words is. The names of the
 * files tell fastlane what they are for where the size alone does not. */
export const devices = {
  iphone: { store: 'ios', file: 'iphone', device: 'phone', size: [440, 956], scale: 3, free: [62, 0, 34, 0], high: 128 },
  duo: { store: 'ios', file: 'duo_inner', device: 'phone', size: [669, 951], scale: 3, free: [34, 0, 21, 0], high: 150 },
  duo_outer: { store: 'ios', file: 'duo_outer', device: 'phone', size: [466, 678], scale: 3, free: [30, 0, 21, 0], high: 118 },
  ipad: { store: 'ios', file: 'ipad', device: 'pad', size: [1376, 1032], scale: 2, free: [24, 0, 20, 0], high: 122 },
  mac: { store: 'osx', file: 'mac', device: 'mac', size: [1440, 900], scale: 2, free: [10, 0, 0, 0], high: 128 },
  // the game is a photo of the simulator there, see vision.sh
  vision: { store: 'xros', file: 'vision', device: 'tv', size: [1920, 1080], scale: 2, free: [30, 0, 22, 0], high: 128, part: [0.174, 0.2, 0.66, 0.66] },
  tv: { store: 'appletvos', file: 'tv', device: 'tv', size: [1920, 1080], scale: 2, free: [44, 80, 50, 80], high: 150 },
};
