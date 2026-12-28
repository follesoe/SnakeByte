// A small canvas with the four shades of the Game Boy: 0 is the lightest, 3 the darkest, -1 is see-through.

const NONE = -1;

export class Canvas {
  constructor(width, height, shade = 0) {
    this.width = width;
    this.height = height;
    this.dots = new Int8Array(width * height).fill(shade);
  }

  /** Rows of characters: 0 to 3 are shades, everything else is see-through. */
  static from(text) {
    const rows = Array.isArray(text)
      ? text
      : text
          .trim()
          .split('\n')
          .map((row) => row.trim());
    const canvas = new Canvas(rows[0].length, rows.length, NONE);
    rows.forEach((row, y) => [...row].forEach((dot, x) => canvas.set(x, y, '0123'.includes(dot) ? Number(dot) : NONE)));
    return canvas;
  }

  get(x, y) {
    return x < 0 || y < 0 || x >= this.width || y >= this.height ? NONE : this.dots[y * this.width + x];
  }

  set(x, y, shade) {
    if (x < 0 || y < 0 || x >= this.width || y >= this.height || shade === NONE) return;
    this.dots[y * this.width + x] = shade;
  }

  fill(x, y, width, height, shade) {
    for (let j = y; j < y + height; j++)
      for (let i = x; i < x + width; i++) this.set(i, j, typeof shade === 'function' ? shade(i, j) : shade);
    return this;
  }

  draw(other, x, y, { flipX = false, flipY = false, shade = (value) => value } = {}) {
    for (let j = 0; j < other.height; j++) {
      for (let i = 0; i < other.width; i++) {
        const dot = other.get(flipX ? other.width - 1 - i : i, flipY ? other.height - 1 - j : j);
        if (dot !== NONE) this.set(x + i, y + j, shade(dot));
      }
    }
    return this;
  }

  cut(x, y, width, height) {
    const part = new Canvas(width, height, NONE);
    for (let j = 0; j < height; j++) for (let i = 0; i < width; i++) part.set(i, j, this.get(x + i, y + j));
    return part;
  }

  /** The 16 bytes of the 8 x 8 tile at this place. See-through counts as shade 0. */
  tile(x = 0, y = 0) {
    const bytes = [];
    for (let j = 0; j < 8; j++) {
      let low = 0;
      let high = 0;
      for (let i = 0; i < 8; i++) {
        const dot = Math.max(0, this.get(x + i, y + j));
        low |= (dot & 1) << (7 - i);
        high |= (dot >> 1) << (7 - i);
      }
      bytes.push(low, high);
    }
    return bytes;
  }
}
