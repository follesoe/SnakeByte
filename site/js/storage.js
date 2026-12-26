/** Settings and scores in the browser. Everything still works, but is forgotten, where storage is blocked. */

const PREFIX = 'snake-byte:';

export function read(key) {
  try {
    return localStorage.getItem(PREFIX + key);
  } catch {
    return null;
  }
}

export function write(key, value) {
  try {
    if (value === null) localStorage.removeItem(PREFIX + key);
    else localStorage.setItem(PREFIX + key, value);
  } catch {
    // private browsing, or full
  }
}
