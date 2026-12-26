/**
 * How large the picture must be to match the Apricot's 9 inch tube.
 *
 * A browser can't ask how many pixels make a millimetre. The first guess comes from known screens. Holding a bank
 * card against the screen makes it exact, and that is remembered for each screen.
 */

import { read, write } from './storage.js';

const CARD_MM = 85.6;
const MM_PER_INCH = 25.4;

/** Pixels per inch, by the size the system reports: mostly Macs and common monitors. */
const KNOWN_SCREENS = {
  '1352x878': 114,
  '1440x900': 128,
  '1470x956': 129,
  '1496x967': 110,
  '1512x982': 127,
  '1680x1050': 148,
  '1710x1107': 133,
  '1728x1117': 127,
  '1792x1120': 132,
  '1800x1169': 151,
  '1920x1080': 92,
  '1920x1200': 94,
  '2056x1329': 151,
  '2240x1260': 109,
  '2560x1440': 109,
  '2560x1600': 101,
  '3008x1692': 109,
  '3440x1440': 109,
  '3840x2160': 138,
};
const PHONE = 155;
const TABLET = 132;
const UNKNOWN = 100;

const screenName = () => `${screen.width}x${screen.height}`;
const storageKey = () => `pixels-per-mm-${screenName()}`;

function guessedPixelsPerInch() {
  const shortSide = Math.min(screen.width, screen.height);
  if (navigator.maxTouchPoints > 1) {
    if (shortSide < 500) return PHONE;
    if (shortSide >= 700 && shortSide < 1100) return TABLET;
  }
  return KNOWN_SCREENS[screenName()] || UNKNOWN;
}

/** On a Mac the pixel ratio also tells how far the page is zoomed. Elsewhere it is mixed with system scaling. */
function pageZoom() {
  if (!/Mac/.test(navigator.platform) || navigator.maxTouchPoints > 1) return 1;
  return devicePixelRatio >= 1.5 ? devicePixelRatio / 2 : devicePixelRatio;
}

/** CSS pixels per millimetre on this screen. */
export function pixelsPerMm() {
  const measured = Number(read(storageKey())); // in the screen's own pixels, so that zooming doesn't matter
  return measured > 0 ? measured / devicePixelRatio : guessedPixelsPerInch() / MM_PER_INCH / pageZoom();
}

export const cardWidth = () => CARD_MM * pixelsPerMm();

/** Makes the measured size larger or smaller by a fraction. */
export function adjust(fraction) {
  const value = Math.min(12, Math.max(1.5, pixelsPerMm() * (1 + fraction)));
  write(storageKey(), value * devicePixelRatio);
}
