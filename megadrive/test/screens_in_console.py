"""Tries what is around the mazes: the demo, and that nobody gets to the ending without playing for it.

  python3 screens_in_console.py CORE REGION
"""

import sys

from console import Console

MAZE, STAGE, LIVES = 6, 7, 8  # where they are in the game's memory, see rules.h


def number(name, index):
    return int.from_bytes(console.read(console.symbols[name] + index * 4, 4), 'big', signed=True)


def is_on(name):
    return console.read(console.symbols[name], 1) != b'\0'


def until(what, patience=4000):
    for _ in range(patience):
        if what():
            return
        console.run()
    raise AssertionError('it never happens')


console = Console(*sys.argv[1:3])

# The demo is a recording from the original. If it stays in step, it ends in the next maze with one life more.
until(lambda: is_on('demo'))
console.run(60)
first = number('game', MAZE)
until(lambda: not is_on('demo'))
assert number('game', MAZE) == first + 1, 'the demo does not get to the next maze'
assert number('game', LIVES) == 4, 'the demo loses a life'

# START ends a demo, and leads to the choice of music
until(lambda: is_on('demo'))
console.run(200)
console.press('start')
until(lambda: not is_on('demo'), 120)
console.run(80)
console.press('start')
console.run(60)
assert (number('game', MAZE), number('game', LIVES)) == (1, 3), 'the game does not begin'

# with B and right through all mazes and back to the first one, which is no reason for an ending
seen = False
for maze in [*range(2, 31), 1]:
    for _ in range(100):
        console.run(3, 'b')
        console.run(3, 'b', 'right')
        seen = seen or is_on('ending')
        if number('game', MAZE) == maze:
            break
    assert number('game', MAZE) == maze, f'maze {maze} does not come'
for _ in range(120):
    console.run()
    seen = seen or is_on('ending')
assert number('game', STAGE) == 2, 'no second stage'
assert not seen, 'an ending for somebody who has not done anything'
print(f'demo and the way around the ending, {sys.argv[2]}: all fine')
