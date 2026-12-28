// The way of the snake in the ending, for both consoles: around the highest tower of the castle, up to its top.

export const [UP, LEFT, DOWN, RIGHT] = [0, 1, 2, 3];
const STEP = [
  [0, -1],
  [-1, 0],
  [0, 1],
  [1, 0],
];

/** For each row of cells, the first free columns on the left and on the right of what is drawn there. */
function besideOf(tower) {
  return Array.from({ length: tower.height / 8 }, (_, row) => {
    let [left, right] = [Infinity, -Infinity];
    for (let y = row * 8; y < row * 8 + 8; y++) {
      for (let x = 0; x < tower.width; x++) {
        if (!tower.has(x, y)) continue;
        left = Math.min(left, (x >> 3) - 1);
        right = Math.max(right, (x >> 3) + 1);
      }
    }
    return { left, right };
  });
}

/**
 * It goes to the right in front of the tower, up beside it, to the left behind it, and up again.
 *
 * @param {{width: number, height: number, has: (x: number, y: number) => boolean}} tower where it is, dot by dot
 * @param {number} bottom the row where it first goes in front of the tower. It comes from the one below that
 * @param {number} top the last row in which it goes behind the tower
 * @param {[number, number][]} neck and then these: a way and how many cells
 * @returns {{x: number, y: number, from: number, way: number, behind: boolean}[]} cells: the side where it comes in and the
 *   one where it leaves. The last one is for the head
 */
export function climb(tower, bottom, top, neck) {
  const beside = besideOf(tower);
  const rows = (row) => beside.slice(row - 2, row + 1);
  const cells = [];
  let [x, y] = [beside[bottom].left, bottom + 1];
  const go = (way, count, behind = false) => {
    for (; count > 0; count--) {
      cells.push({ x, y, way, behind });
      x += STEP[way][0];
      y += STEP[way][1];
    }
  };
  go(UP, 1);
  while (y - 2 >= top) {
    go(RIGHT, Math.max(...rows(y).map(({ right }) => right)) - x);
    go(UP, 2);
    go(LEFT, x - Math.min(...rows(y).map(({ left }) => left)), true);
    go(UP, 2);
  }
  neck.forEach(([way, count]) => go(way, count));
  cells.push({ x, y, way: cells.at(-1).way, behind: false });
  return cells.map((cell, i) => ({ ...cell, from: ((i ? cells[i - 1].way : cell.way) + 2) & 3 }));
}
