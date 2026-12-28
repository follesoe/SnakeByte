"""Plays recordings of the original program on the Game Boy ROM, and compares every step, picture and pause.

  python3 play_in_console.py CORE MODEL MAZE

CORE is a libretro core, and MODEL is gameboy, color, super or super2: see console.py.
"""

import json
import re
import subprocess
import sys
from pathlib import Path

from console import HERE, PICTURE, Console

# the game's memory, as in rules.h: names and bytes, with a minus if the number can be negative
LAYOUT = [
    ('head_x', 1), ('head_y', 1), ('tail_x', 1), ('tail_y', 1), ('apples', 1), ('extra', -2), ('maze', 1), ('stage', 1),
    ('lives', -2), ('growing', -2), ('timer', -2), ('delay', -2), ('first_delay', -2), ('score', -4), ('seed', 4),
    ('direction', 1), ('tail_direction', 1), ('all_eaten', 1), ('maze_over', 1), ('dead', 1), ('game_over', 1), ('flawless', 1),
]
FIELD = sum(abs(size) for _, size in LAYOUT)
DIRECTION, MAZE = 15, 6
KEYS = {ord('i'): ['up'], ord('j'): ['left'], ord('m'): ['down'], ord('k'): ['right'], 9: ['select', 'up'], 17: ['select', 'right']}
WAYS = [ord(key) for key in 'ijmk']
ROUND = 0.0185  # milliseconds, one round of the counting loop on the Apricot
CLOCKS = 5000 / 1.142  # a millisecond on the Apricot; see STRETCH in site/js/machine.js
PATIENCE = 90  # pictures
FIELD_TOP = 12  # the line of the screen


def expected(line):
    """The words of original.js, as a tuple."""
    _, hx, hy, d, tx, ty, td, apples, extra, maze, stage, lives, growing, timer, delay, first, score = (
        int(v) for v in re.findall(r'(?:(?<=[ ,+/])|^)-?\d+', line.split(' flags ')[0])
    )
    flags = [int(v) for v in re.search(r'flags (\d+)', line)[1]]
    seed = int(re.search(r'seed (\d+)', line)[1])
    field = re.search(r'field (\w+)', line)[1]
    return (hx, hy, tx, ty, apples, extra, maze, stage, lives, growing, timer, delay, first, score, seed, d, td, *flags, field)


def actual(console, wanted):
    """What the Game Boy knows. Adding up the field takes long, so that waits until the rest is as wanted."""
    raw = console.read('game', FIELD + 32 * 26)
    values, at = [], 0
    for _, size in LAYOUT:
        values.append(int.from_bytes(raw[at : at + abs(size)], 'little', signed=size < 0))
        at += abs(size)
    if tuple(values) != wanted[:-1]:
        return tuple(values)
    total = 0
    for x in range(1, 31):
        for y in range(1, 25):
            total = (total * 31 + raw[FIELD + x * 26 + y]) & 0xFFFFFFFF
    return (*values, f'{total:08x}')


def table(name):
    """All numbers of a table in the generated C."""
    for file in 'art', 'rooms', 'colours', 'super':
        found = re.search(rf'\b{name}(?:\[[^]]*\])+ = \{{(.*?)\n\}};', (HERE.parent / 'src' / f'{file}.c').read_text(), re.S)
        if found:
            return [int(value, 0) for value in re.findall(r'0x\w+|\d+', found[1])]
    raise KeyError(name)


class Art:
    """What the field has to look like, dot by dot: shades of grey, or red, green and blue."""

    CELL = 5  # bytes
    CELLS = 38 * CELL
    ROOM = 15 * 128
    PALETTES = 8 * 4
    APPLE_PALETTE = 1
    SHADES = 1, 0, 2, 3  # of the four colours on a Super Game Boy

    def __init__(self, model):
        self.model = model
        pictures = table('cell_pictures')[0 if model == 'gameboy' else self.CELLS :][: self.CELLS]
        # for each of the original's characters 5 rows of 4 dots
        self.cells = {
            160 + 2 * i: [[(byte >> 7 - x & 1) | (byte >> 3 - x & 1) << 1 for x in range(4)] for byte in pictures[i * 5 : i * 5 + 5]]
            for i in range(38)
        }
        self.rooms = table('rooms')
        colours = lambda name: [(v & 31, v >> 5 & 31, v >> 10) for v in table(name)]
        if model == 'color':
            self.zones, self.apple = table('zone_maps'), table('apple_tile')
            self.scenes, self.sprites = colours('scene_colours'), colours('sprite_colours')
        elif model != 'gameboy':
            self.scenes = colours('super_colours')
            self.layouts = [byte >> 6 - i * 2 & 3 for byte in table('layouts') for i in range(4)]

    def field(self, picture, maze):
        """The original's picture, as rows of dots."""
        number = (maze - 1) // 5
        room, rows = self.rooms[number * self.ROOM :], []
        for y in range(120):
            row = []
            for x in range(120):
                code = picture[y // 5][x // 4] or 160
                row.append(room[x // 8 * 128 + y] >> (7 - x % 8) & 1 if code == 160 else self.cells[code][y % 5][x % 4])
            rows.append(row)
        if self.model == 'gameboy':
            return rows
        if self.model != 'color':
            palettes, layout = self.scenes[number * 16 :], self.layouts[number * 20 * 18 :]
            return [
                [palettes[layout[(y + FIELD_TOP) // 8 * 20 + x // 8] * 4 + self.SHADES[dot]] for x, dot in enumerate(row)]
                for y, row in enumerate(rows)
            ]
        palettes = self.scenes[number * self.PALETTES :]
        zones = self.zones[number * 15 * 16 :]
        rows = [[palettes[zones[y // 8 * 16 + x // 8] * 4 + dot] for x, dot in enumerate(row)] for y, row in enumerate(rows)]
        # and the red apples in front of it
        for i in range(30 * 24):
            if picture[i // 30][i % 30] != 162:
                continue
            left, top = i % 30 * 4 - 1, i // 30 * 5 - 1
            for y in range(8):
                for x in range(8):
                    dot = (self.apple[y * 2] >> 7 - x & 1) | (self.apple[y * 2 + 1] >> 7 - x & 1) << 1
                    if dot:
                        rows[top + y][left + x] = self.sprites[self.APPLE_PALETTE * 4 + dot]
        return rows


def check_picture(console, picture, maze, art):
    """Every dot of the field, except where the head is, in the door."""
    rows, field = console.shades() if art.model == 'gameboy' else console.colours(), art.field(picture, maze)
    checked, wrong = 0, []
    for y in range(24):
        for x in range(30):
            if 14 <= x <= 16 and y >= 22:
                continue
            here = [list(rows[FIELD_TOP + y * 5 + j][x * 4 : x * 4 + 4]) for j in range(5)]
            if here != [field[y * 5 + j][x * 4 : x * 4 + 4] for j in range(5)]:
                wrong.append((x + 1, y + 1))
            checked += 1
    assert not wrong, f'{len(wrong)} cells of maze {maze} are not as they should be: {wrong[:30]}'
    return checked


def interval(game, at):
    """How long the original took from one pause to the next, in milliseconds."""
    counting = 0.062 + ROUND * int(game['lines'][at].split()[0])
    return counting + (game['cycles'][at + 1] - game['cycles'][at]) / CLOCKS


def begin(console, moment):
    """Through the title and the choice of music. When START goes down is the game's only chance, so that is put in here."""
    console.run(240)  # the logo. Until it is gone there is anything at all in the memory
    while console.number('frames', 2) < 300:
        console.run()
    console.press('start')
    console.run(80)
    console.press('start')
    console.write('started_at', moment.to_bytes(2, 'little'))


def watch_ending(console):
    """The original has none, so its time does not count. Returns how many pictures that is."""
    before = console.number('frames', 2)
    console.run(60)
    console.press('start')
    for _ in range(PATIENCE):
        if not console.number('ending', 1):
            return console.number('frames', 2) - before
        console.run()
    raise AssertionError('the ending does not end')


def play(core, model, maze):
    text = subprocess.run(['node', HERE.parents[1] / 'megadrive' / 'test' / 'recording.js', str(maze)], capture_output=True, check=True).stdout
    game = json.loads(text)
    lines, typed = game['lines'], dict(map(tuple, game['typed']))
    art, frame = Art(model), PICTURE[model]

    console = Console(core, model)
    begin(console, game['time'][0] * 60 + game['time'][1])

    held, plan, pressed = [], [], 0  # the buttons now, and for the next pictures, and up to which pause

    def press_for(pause):
        """Plans the button that the console has to find when it looks for a key on its way to this pause."""
        key = typed.get(pause, 0)
        # The autopilot types all the time. No thumb is that fast, and a key for straight on does nothing.
        if key in WAYS and WAYS.index(key) == expected(lines[pause - 1])[DIRECTION]:
            key = 0
        if key:
            buttons = KEYS[key]
            last = plan[-1] if plan else held
            plan.extend([buttons[:-1]] * 2 + [buttons] if last == buttons else [buttons])
        elif not plan:
            # let go, but hold SELECT as soon as it is needed
            plan.append(['select'] if len(KEYS.get(typed.get(pause + 1, 0), [])) == 2 else [])

    def left():
        """How much of the step is left, in rounds."""
        return (console.number('due', 4) - console.number('now', 4) + 2**31) % 2**32 - 2**31

    moments, compared, checked, waited, aside = [], set(), 0, 0, 0
    while len(lines) - 1 not in compared:
        if console.number('ending', 1):
            aside += watch_ending(console)
        changes = console.number('pauses', 2)  # it counts the beginning and the end of each
        at, pausing = (changes + 1) // 2 - 1, changes & 1
        if at < len(moments):
            waited += 1
            assert waited < PATIENCE, f'nothing happens after pause {at}'
        else:
            waited = 0
            moments += [console.number('frames', 2) - aside] * (at + 1 - len(moments))
        # A picture can end while the console is busy with a step. At top speed the next one may be over by the next picture.
        if pausing and at not in compared:
            wanted = expected(lines[at])
            state = actual(console, wanted)
            assert state == wanted, f'pause {at}:\n  console  {state}\n  original {wanted}'
            compared.add(at)
            if str(at) in game['pictures'] and ' head 16,24' in lines[at]:
                while left() > 1810:
                    console.run()  # until the camera has arrived
                try:
                    check_picture(console, game['pictures'][str(at)], wanted[MAZE], art)
                except AssertionError:
                    console.screenshot(HERE.parent / 'build' / f'maze-{maze}-{model}.png')
                    raise
                checked += 1
        if at >= 0:
            # After a pause the console looks for a key at once, so what is pressed from then on is for the one after that.
            # By its clock a pause can be over a moment before it gets there.
            over = not pausing or left() <= 0
            following = min(at + 2 if over else at + 1, len(lines) - 1)
            while pressed < following:
                pressed += 1
                press_for(pressed)
        if plan:
            held = plan.pop(0)
        console.run(1, *held)
    moments = moments[: len(lines)]
    unseen = len(lines) - len(compared)
    assert bool(aside) == (maze == 30), 'the ending is for those who have done the last maze'

    # the time the original needs from the first pause to the last, and the time it took here
    start = next(i for i, line in enumerate(lines) if f'maze {maze} ' in line and line.startswith('30000 head 16,24'))
    intervals = [interval(game, i) for i in range(start, len(lines) - 1)]
    original = sum(intervals)
    here = (moments[-1] - moments[start]) * frame
    # how far ahead or behind the original the game ever is, compared to the first step
    times = [(moment - moments[start]) * frame for moment in moments[start:]]
    drift = max(abs(time - sum(intervals[:i])) for i, time in enumerate(times))
    print(f'{model:7} maze {maze:2} stage {(maze % 4) + 1}: {len(lines) - start} pauses the same ({unseen} not seen), {checked} pictures checked, '
          f'{original / 1000:6.2f} s on the Apricot, {here / 1000:6.2f} s here ({(here / original - 1) * 100:+.2f} %), '
          f'never more than {drift:.0f} ms apart', flush=True)
    assert abs(here / original - 1) < 0.01, 'the pace is more than 1 % off'
    assert console.sound, 'not a sound'
    spare = console.spare_stack()
    assert spare > 100, f'only {spare} bytes between the stack and the variables'


if __name__ == '__main__':
    play(sys.argv[1], sys.argv[2], int(sys.argv[3]))
