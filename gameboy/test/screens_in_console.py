"""Tries what is around the mazes: the demo, a high score, the battery memory and the reset.

  python3 screens_in_console.py CORE MODEL
"""

import sys

from console import Console

MAZE, LIVES, SCORE = 7, 9, 19  # where they are in the game's memory, see rules.h
FIRST_PLACE = 4  # and in the table of high scores, see screens.c
WANTED = b'AB       \0' + (4711).to_bytes(4, 'little')


def until(console, what, patience=6000):
    for _ in range(patience):
        if what():
            return
        console.run()
    raise AssertionError('it never happens')


def start(console):
    console.run(240)
    until(console, lambda: console.number('frames', 2) > 300)
    console.press('start')
    console.run(80)


console = Console(*sys.argv[1:3])
console.run(240)

# The demo is a recording from the original. If it stays in step, it ends in the next maze with one life more.
until(console, lambda: console.number('demo', 1) == 1)
console.run(60)
first = console.number('game', 1, MAZE)
until(console, lambda: console.number('demo', 1) == 0)
assert console.number('game', 1, MAZE) == first + 1, 'the demo does not get to the next maze'
assert console.number('game', 2, LIVES) == 4, 'the demo loses a life'

# START ends a demo, and B-TYPE is the second choice
until(console, lambda: console.number('demo', 1) == 1)
console.run(200)
console.press('start')
until(console, lambda: console.number('demo', 1) == 0, 120)
console.run(80)
console.press('down')
assert console.number('music_type', 1) == 1, 'the music cannot be chosen'
console.press('start')

# to the left until all three lives are gone, and a name for the high score
console.run(60)
until(console, lambda: console.number('game', 2, LIVES) < 3)
console.write('game', (4711).to_bytes(4, 'little'), SCORE)
until(console, lambda: console.number('game', 2, LIVES) == 0)
# through the wall and the result, to where the name goes
for _ in range(3):
    console.run(200)
until(console, lambda: console.read('table', 4, FIRST_PLACE + 10) == WANTED[10:])
console.run(260)
for button in ('up', 'right', 'up', 'up'):
    console.press(button)
console.run(10)
console.press('start')
console.run(30)
assert console.read('table', 14, FIRST_PLACE) == WANTED, 'the name is not in the list'

# off and on again: the name, the points and the music are still there
console.turn_on_again()
start(console)
assert console.read('table', 14, FIRST_PLACE) == WANTED, 'the battery memory has lost the high score'
assert console.number('music_type', 1) == 1, 'the battery memory has lost the music'

# all four buttons: the game begins again from the title
before = console.number('frames', 2)
console.run(4, 'a', 'b', 'select', 'start')
console.run(4)
assert console.number('frames', 2) < before, 'no reset'

# memory that makes no sense is thrown away
console.battery()[8] ^= 0xFF
console.turn_on_again()
start(console)
assert console.read('table', 14, FIRST_PLACE) == bytes(b' ' * 9 + b'\0' * 5), 'the checksum does not work'
print(f'{sys.argv[2]:7} demo, music, high scores, battery memory and reset: all fine')
