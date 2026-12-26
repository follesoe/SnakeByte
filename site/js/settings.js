/** The player's settings. Only what differs from the standard is stored. */

import { read, write } from './storage.js';

const STANDARD = {
  size: 'original',
  language: 'de',
  ghosting: 120, // milliseconds until a spot has faded to a tenth
  glow: 30, // the rest are percentages
  brightness: 100,
  scanLines: 70,
  curve: 30,
  interlace: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'off' : 'on',
  speed: 100,
  repeat: 0, // milliseconds between repeats of a held key; 0 for none
};

const settings = { ...STANDARD };
try {
  const stored = JSON.parse(read('settings')) || {};
  for (const key of Object.keys(STANDARD)) {
    if (typeof stored[key] === typeof STANDARD[key]) settings[key] = stored[key];
  }
} catch {
  // unreadable: keep the standard
}

export { settings };

export function change(key, value) {
  settings[key] = value;
  const changed = Object.entries(settings).filter(([name, current]) => current !== STANDARD[name]);
  write('settings', changed.length ? JSON.stringify(Object.fromEntries(changed)) : null);
}

/** Back to the standard, apart from the language. */
export function reset() {
  const { language } = settings;
  Object.assign(settings, STANDARD);
  change('language', language);
}
