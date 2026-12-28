"""Plays recordings of the original program on the Mega Drive ROM, and compares every step, picture and pause.

  python3 play_in_console.py CORE REGION MAZE...

CORE is a libretro core, Genesis Plus GX or PicoDrive. REGION is pal or ntsc.
"""

import json
import re
import struct
import subprocess
import sys

from console import HERE, Console

NUMBERS = 'head_x head_y tail_x tail_y apples extra maze stage lives growing timer delay first_delay score'.split()
FLAGS = 'all_eaten maze_over dead game_over flawless'.split()
FIELD = len(NUMBERS) * 4 + 4 + 2 + len(FLAGS)
KEYS = {ord('i'): ['up'], ord('j'): ['left'], ord('m'): ['down'], ord('k'): ['right'], 9: ['b', 'up'], 17: ['b', 'right']}
WAYS = [ord(key) for key in 'ijmk']
DIRECTION = len(NUMBERS) + 1
MAZE = NUMBERS.index('maze')
FRAME = {'pal': 20.1203, 'ntsc': 16.6882}  # milliseconds
CLOCKS = 5000 / 1.142  # a millisecond on the Apricot; see STRETCH in site/js/machine.js
PATIENCE = 90  # pictures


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
    """What the console knows. Adding up the field takes long, so that waits until the rest is as wanted."""
    values = struct.unpack(f'>{len(NUMBERS)}iI2B{len(FLAGS)}B', console.read(console.symbols['game'], FIELD))
    if values != wanted[:-1]:
        return values
    raw = console.read(console.symbols['game'], FIELD + 32 * 26)
    total = 0
    for x in range(1, 31):
        for y in range(1, 25):
            total = (total * 31 + raw[FIELD + x * 26 + y]) & 0xFFFFFFFF
    return (*values, f'{total:08x}')


class Art:
    """The generated C, src/art.c and src/art.h."""

    def __init__(self):
        source = HERE.parent / 'src'
        header, text = (source / 'art.h').read_text(), (source / 'art.c').read_text()
        self.first = {name: int(value) for name, value in re.findall(r'TILE_(\w+) = (\d+)', header)}
        table = text.split('const Tile tiles[TILES]')[1].split('};')[0]
        self.tiles = [
            [[int(line, 16) >> 28 - 4 * i & 15 for i in range(8)] for line in re.findall(r'0x(\w{8})', row)]
            for row in re.findall(r'\{([^{}]+)\}', table)
        ]
        self.walls = [self.colours(row) for row in re.findall(r'\{([^{}]+)\}', self.table(text, 'wall_colours'))]
        self.snake = self.colours(self.table(text, 'snake_colours'))

    @staticmethod
    def table(text, name):
        return re.search(name + r'(?:\[\w+\])+ = (\{.*?\});', text, re.S)[1]

    @staticmethod
    def colours(text):
        return [int(value, 16) for value in re.findall(r'0x(\w+)', text)]


EMPTY = 0, 160
APPLE, FIRST_BRICK, LAST_BRICK, POST = 162, 168, 182, 186
FIRST_OF_SNAKE = 188


def is_wall(code):
    return FIRST_BRICK <= code <= LAST_BRICK or code == POST


def check_picture(console, picture, maze, art):
    """
    Every pixel of the walls and the apples, and no wall or apple anywhere else. How a colour looks depends on the
    emulator, so that is learned on the way: a colour must always look the same, and two colours never do.
    """
    _, _, rows = console.pixels()
    looks = {}
    zone = art.walls[(maze - 1) // 5]

    def pixel(x, y):
        return rows[y][x * 3 : x * 3 + 3]

    def code_at(x, y):
        if 0 <= x < 30 and 0 <= y < 24:
            return picture[y][x]
        return POST if x in (14, 16) else 0  # above and below, the shaft goes on from the doors

    def wall_tile(code, x, y):
        if code == POST:
            return art.tiles[art.first['POST']]
        beside = sum(bit << i for i, bit in enumerate(is_wall(code_at(x + i, y + j)) for i, j in ((0, -1), (-1, 0), (0, 1), (1, 0))))
        tile = art.tiles[art.first['WALL'] + (code - FIRST_BRICK) * 8 + beside]
        if code <= FIRST_BRICK + 4:
            if beside & 10 == 10 and x + 1 & 1:
                tile = [row[::-1] for row in tile]
            if beside & 5 == 5 and y & 1:
                tile = tile[::-1]
        return tile

    # a sprite of 16 by 16 pixels, whose four tiles go down first; the apple is in the middle of it
    apple = [(art.tiles[art.first['APPLE'] + x // 8 * 2 + y // 8][y % 8][x % 8], x, y) for x in range(16) for y in range(16)]
    solid_apple = [(shade, x - 4, y - 4) for shade, x, y in apple if shade]

    cells = [(x, y, code_at(x, y)) for y in range(24) for x in range(30)]
    for x, y, code in cells:
        left, top = x * 8, (y + 2) * 8
        if is_wall(code):
            shades = [(zone[shade], i, j) for j, line in enumerate(wall_tile(code, x, y)) for i, shade in enumerate(line) if shade]
        elif code == APPLE:
            shades = [(art.snake[shade], i, j) for shade, i, j in solid_apple]
        else:
            assert code in EMPTY or code >= FIRST_OF_SNAKE, f'what is {code}?'
            continue
        for colour, i, j in shades:
            # an apple is larger than its cell, but it is in front of the walls
            if is_wall(code) and any(code_at(x + a, y + b) == APPLE for a in (-1, 0, 1) for b in (-1, 0, 1)):
                break
            look = pixel(left + i, top + j)
            assert looks.setdefault(colour, look) == look, f'pixel {i}, {j} in cell {x + 1}, {y + 1} of maze {maze}'
    assert len(set(looks.values())) == len(looks), 'two colours that look the same'

    red = [(looks.get(art.snake[shade]), i, j) for shade, i, j in solid_apple if 0 <= i < 8 and 0 <= j < 8]
    for x, y, code in cells:
        if code not in EMPTY:
            continue
        inside = [pixel(x * 8 + i, (y + 2) * 8 + j) for j in range(8) for i in range(8)]
        for brick in range(FIRST_BRICK, LAST_BRICK + 1, 2):
            tile = wall_tile(brick, x, y)
            wanted = [looks.get(zone[shade]) for line in tile for shade in line]
            assert inside != wanted, f'a wall in cell {x + 1}, {y + 1} of maze {maze}'
        assert not all(pixel(x * 8 + i, (y + 2) * 8 + j) == look for look, i, j in red), f'an apple in cell {x + 1}, {y + 1}'


def interval(game, at):
    """How long the original took from one pause to the next, in milliseconds."""
    counting = 0.062 + 0.0185 * int(game['lines'][at].split()[0])
    return counting + (game['cycles'][at + 1] - game['cycles'][at]) / CLOCKS


def begin(console, moment):
    """Through the title and the choice of music. When START goes down is the game's only chance, so that is put in here."""
    while console.long('frames') < 200:
        console.run()
    console.press('start')
    console.run(80)
    console.run(1, 'start')
    console.write('started_at', moment.to_bytes(4, 'big'))


def watch_ending(console):
    """The original has none, so its time does not count. Returns how many pictures that is."""
    before = console.long('frames')
    console.run(60)
    console.press('start')
    for _ in range(PATIENCE):
        if not console.read(console.symbols['ending'], 1)[0]:
            return console.long('frames') - before
        console.run()
    raise AssertionError('the ending does not end')


def play(core, region, maze):
    text = subprocess.run(['node', HERE / 'recording.js', str(maze)], capture_output=True, check=True).stdout
    game = json.loads(text)
    lines, typed = game['lines'], dict(map(tuple, game['typed']))
    art = Art()

    console = Console(core, region)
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
            plan.extend([buttons[:-1], buttons] if last == buttons else [buttons])
        elif not plan:
            # let go, but hold B as soon as it is needed
            plan.append(['b'] if len(KEYS.get(typed.get(pause + 1, 0), [])) == 2 else [])

    moments, compared, checked, waited, aside = [], set(), 0, 0, 0
    while len(lines) - 1 not in compared:
        if console.read(console.symbols['ending'], 1)[0]:
            aside += watch_ending(console)
        changes = console.long('pauses')  # it counts the beginning and the end of each
        at, pausing = (changes + 1) // 2 - 1, changes & 1
        if at < len(moments):
            waited += 1
            assert waited < PATIENCE, f'nothing happens after pause {at}'
        else:
            waited = 0
            moments += [console.long('frames') - aside] * (at + 1 - len(moments))
        # A picture can end while the console is busy with a step. At top speed the next one may be over by the next picture.
        if pausing and at not in compared:
            wanted = expected(lines[at])
            state = actual(console, wanted)
            assert state == wanted, f'pause {at}:\n  console  {state}\n  original {wanted}'
            compared.add(at)
            if str(at) in game['pictures'] and ' head 16,24' in lines[at]:
                while console.long('event_until') - console.long('now') > 80000:
                    console.run()  # until the light is on everywhere, but before the snake is in front of the door
                check_picture(console, game['pictures'][str(at)], wanted[MAZE], art)
                checked += 1
        if at >= 0:
            # After a pause the console looks for a key at once, so what is pressed from then on is for the one after that.
            # By its clock a pause can be over a moment before it gets there.
            over = not pausing or (console.long('now') - console.long('due')) & 0xFFFFFFFF < 0x80000000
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
    here = (moments[-1] - moments[start]) * FRAME[region]
    # how far ahead or behind the original the game ever is, compared to the first step
    times = [(moment - moments[start]) * FRAME[region] for moment in moments[start:]]
    drift = max(abs(time - sum(intervals[:i])) for i, time in enumerate(times))
    print(f'maze {maze:2} stage {(maze % 4) + 1} {region:4}: {len(lines) - start} pauses the same ({unseen} not seen), {checked} pictures checked, '
          f'{original / 1000:6.2f} s on the Apricot, {here / 1000:6.2f} s here ({(here / original - 1) * 100:+.2f} %), '
          f'never more than {drift:.0f} ms apart', flush=True)
    assert abs(here / original - 1) < 0.01, 'the pace is more than 1 % off'
    assert console.sound, 'not a sound'


if __name__ == '__main__':
    _, core, region, *mazes = sys.argv
    if len(mazes) == 1:
        play(core, region, int(mazes[0]))
    else:
        # a process for each, because there can only be one console in a process
        failed = [m for m in mazes if subprocess.run([sys.executable, __file__, core, region, m], stderr=subprocess.PIPE).returncode]
        sys.exit(f'failed: {failed}' if failed else 0)
