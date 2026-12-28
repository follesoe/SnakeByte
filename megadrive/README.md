<div align="center">

<img src="../docs/images/megadrive-box.jpg" width="760" alt="A Mega Drive box in black with fine lines, and its cartridge. A green snake hisses in a stone maze below a castle and a full moon.">

# Snake-Byte for the SEGA Mega Drive

**30 mazes from 1983, in a castle by moonlight.**

[Download the cartridge](https://follesoe.github.io/SnakeByte/cartridges/SnakeByte.bin) · [Print the box and the label](../boxart/README.md) · [Play the original in your browser](https://follesoe.github.io/SnakeByte/)

</div>

The other machine of my childhood was the Mega Drive. This is [Snake-Byte](../README.md) made for it: the same 30 mazes, the same rules and the same pace, but with the colours, sprites and music of a 16-bit console. In North America it is called the Genesis, and the cartridge is for that one too.

<img src="../docs/images/megadrive.png" width="100%" alt="The title screen, where snakes spell the name of the game in front of a castle in the moonlight. Beside it maze 11 in the chapel, with a long green snake on its way to the exit.">

## Play

You are a snake in a maze. Eat ten apples, and an exit opens at the top. Every apple makes you longer, and you must not run into a wall or into yourself. If you take too long, three more apples appear. You have three lives, and get another one for every maze you finish.

After maze 30 it starts again at the next stage, which is faster. There are four. The points for an apple go up with the maze and the stage, and there is a bonus for a maze without a crash.

| Button | What it does |
|---|---|
| Pad | Steer, and choose the music |
| A and C | Turn left and right, seen from the snake. Two quick presses make a tight U-turn |
| START | From the title: choose the music. Once more: start the game. In the game: pause |
| B + right, B + up, B + START | Next maze, next stage, end the game |

If you leave the title alone, it shows the instructions, a game that plays itself, and the high scores. Those are kept in the battery memory of the cartridge.

### On a computer

Download [SnakeByte.bin](https://follesoe.github.io/SnakeByte/cartridges/SnakeByte.bin), 256 KB, and open it in an emulator. It is tested in Genesis Plus GX and PicoDrive, as a European and as an American console. Both are in [RetroArch](https://www.retroarch.com), which is free for Windows, Mac and Linux: get the core "Genesis Plus GX" from its Online Updater, and load the file with that. On a Mac this installs it:

```sh
brew install --cask retroarch-metal
```

In RetroArch the pad is the arrow keys, A, B and C are <kbd>A</kbd>, <kbd>Z</kbd> and <kbd>X</kbd>, and START is <kbd>Enter</kbd>. If the snake suddenly races off, you have pressed <kbd>Space</kbd>, which is fast forward there. Press it again.

### On a real Mega Drive

The game is written for the real machine, but **it has not been tried on one yet**. If you have a cartridge that takes files from a memory card, this is what it may ask about: 256 KB without any switching of banks, made for all regions and for 50 and 60 Hz, with 8 KB of battery memory at 200001 to 203FFF, on the odd addresses. If you try it, [please tell me how it went](https://github.com/follesoe/SnakeByte/issues).

## The castle

The mazes are the floors of a castle. When you leave through the top, the snake climbs the shaft and the camera follows it to the next maze. It starts at the gate on a night with a full moon, and goes through the great hall, the chapel, the library and the clockwork up to the roof. Every five mazes the walls get other colours.

The original goes from the last maze straight back to the first one, a little faster. So does this game, but the way up has an end now: whoever finishes maze 30 sees the snake wind its way around the highest tower, up to the moon. It takes no time from the game, and skipping mazes doesn't lead there.

<img src="../docs/images/megadrive-mazes.png" width="100%" alt="All 30 mazes, from the gate of the castle to the moon above its roof.">

The panel on the right shows the points, the time until more apples come, how far up the tower you are, the apples that are left, your lives and the stage.

## The music

You choose between three pieces, or none, before the game starts. The cartridge remembers it.

| | |
|---|---|
| Mountain King | *In the Hall of the Mountain King* by Edvard Grieg, from 1875. It creeps in with a bassoon and plucked strings, climbs a fifth, and ends with the whole band. Every round of the theme is faster than the one before, from 108 to 150 beats a minute. The few bars that lead back to the start are new |
| Little Fugue | The *Fugue in G minor* that Johann Sebastian Bach wrote for the organ between 1703 and 1707, BWV 578. All 68 bars of it, with all four voices |
| Slither | Written for this game. Dark, and always on the prowl. It creeps by semitones like a snake, and has borrowed its harmonies from the time of the harpsichord |

They change key on the way up through the castle, and get a little faster with every stage, and a lot faster when the time is running out. Slither and the fugue also change instruments: a harpsichord and a choir at the gate, an organ in the great hall, bells in the clockwork, brass on the roof. The effects are always in the key of the music.

The rest of the castle has music too:

- **The title** opens with the first bars of Bach's *Toccata in D minor*. Then a troubadour sings below the walls: *The Old Castle* from *Pictures at an Exhibition* by Modest Mussorgsky, from 1874.
- **The end of a game** is the funeral march by Frédéric Chopin, from 1839.
- **A new high score and the ending** get *The Great Gate of Kiev*, also by Mussorgsky.

The notes are in [`tools/score.js`](tools/score.js), written so that you can read and change them. This is the start of Slither:

```
A3:1 G#3:1 A3:2 C4:4 E4:1 D#4:1 E4:2 A4:4 | G#4:6 E4:2 F4:2 D4:2 B3:4
```

## What the Mega Drive does for it

| The hardware | What it is used for |
|---|---|
| Two planes | The mazes move four times as fast as the castle behind them, and the highest tower in the ending twice as fast |
| Scrolling line by line | The clouds drift past the moon while the castle stands still |
| An interrupt between the lines | The night has other colours behind each storey and between the clouds, but takes up only one place in the palettes. The change is made while the beam jumps back to the left, so it is never seen |
| Shadow and highlight | The light that goes on in a new maze and out when you crash, the pause, the shadows under the snake and the apples, and the beam at the exit |
| Sprites | The head glides from cell to cell instead of jumping. Apples, crumbs, points and large letters |
| DMA while the beam goes back up | The pattern on the snake moves along all of its body at once: only 16 tiles are replaced, however long it is |
| The window plane | The panel stays where it is while the maze moves |
| Four palettes | They fade from one part of the castle to the next, a step for each colour |
| Both sound chips | Nine voices at once: four of the FM chip and three of the PSG for the music, and two FM voices for the effects. That is enough for a fugue in four voices with drums. The effects can borrow the noise from the hi-hat |

It runs at 50 or 60 pictures a second. It stops for two or three of them while a new maze is built, and now and then it misses a single one.

## How close is it?

The rules in [`src/rules.c`](src/rules.c) are a translation of the program from 1983, procedure by procedure, with the addresses in `SNAKE.EXE` as comments. The mazes are not redrawn: [`tools/extract.js`](tools/extract.js) runs the original on the emulated 8086 and writes down every wall it draws. The view only decides how things look, never what happens or how long it takes.

Two tests compare the result with the original, and one tries what is around the mazes:

| Test | What it does | Result |
|---|---|---|
| [`rules.test.js`](test/rules.test.js) | Plays the same keys in both programs and compares everything after every step: the snake, the field, the points, the time and where the apples land. All 30 mazes, all four stages, and 24 careless games until the last life is lost | The same |
| [`play_in_console.py`](test/play_in_console.py) | Plays all 30 mazes on the finished ROM by pressing buttons on an emulated console, PAL and NTSC, and leaves maze 30 through the ending. Compares the state after every step, every pixel of the walls and apples in each new maze, and the time it takes | 12,818 steps and 495 pictures on each console, all the same. A maze takes as long as on the Apricot, to within 0.6 %. More than 1 % is a failure |
| [`screens_in_console.py`](test/screens_in_console.py) | The demo, and that nobody gets to the ending by skipping | As they should be |

GitHub runs them on every push too, with the cartridge as it is in this folder.

At the highest speeds a step can be over between two pictures, so that the second test can't look at it. That happens to 8 of the 12,818 steps at 50 Hz and to none at 60, and the next one has to be right all the same.

The demo is a recording of the original. The console gets the same keys, and the same things happen.

The apples come from the same 3,600 possible games. There is no clock in a Mega Drive, so the moment you press START takes the place of the minute and second.

### The pace

The original sets its pace with a counting loop, 98 ms per step at first and 24 ms at the very end. A television shows a new picture every 20 ms (PAL) or 16.7 ms (NTSC), so a step can't always be exactly as long as it was. What is left over counts towards the next step, and the pace is right on average. The time the 8086 needed for other things is included, like the short hitch when an apple is eaten.

### What is different

- **Everything you see** is new, except for the mazes and the way the snakes spell the title.
- **The ending.** The original has none.
- **A cell** is square, 8 × 8 dots. On the Apricot it is a little taller than wide.
- **Music and sounds.** The original is silent.
- **The texts** are the English ones from the web page, set in shorter lines.
- **You can't choose your keys**, and you write your name with the pad.

## Building it

```sh
brew install m68k-elf-gcc
make          # SnakeByte.bin
make test     # the rules, next to the original. Needs only node and a C compiler
make console CORE=path/to/genesis_plus_gx_libretro.dylib
```

No SDK is needed. `make` also writes `SnakeByte.sym`, which tells the tests where the variables are, so they don't need the compiler. `make data` takes the mazes out of the original, draws the artwork, writes the music and records the demo again.

| File | What is in it |
|---|---|
| [`rules.c`](src/rules.c) | The game. It knows nothing about the Mega Drive |
| [`view.c`](src/view.c) | The field: turns the steps of the rules into movement and light |
| [`panel.c`](src/panel.c) | The panel on the right |
| [`screens.c`](src/screens.c) | The title, the instructions, the demo, the ending, the result and the high scores |
| [`video.c`](src/video.c) | The video chip: planes, sprites, colours, sky and copying |
| [`music.c`](src/music.c) | The band: instruments, drums, and who plays what |
| [`sound.c`](src/sound.c) | The effects |
| [`chip.c`](src/chip.c) | The two sound chips |
| [`machine.c`](src/machine.c) | Pad, clock and battery memory |
| [`boot.s`](src/boot.s) | Waking up the console |
| [`draw-art.js`](tools/draw-art.js) | Draws all the artwork, and makes `art.c` |
| [`score.js`](tools/score.js) | The notes, for the Game Boy too |
| [`compose.js`](tools/compose.js) | Who plays them, and makes `tune.c` |
| [`climb.js`](tools/climb.js) | The way of the snake in the ending, for the Game Boy too |
| [`extract.js`](tools/extract.js) | Gets the mazes, and makes `mazes.c` |
| [`record-demo.js`](tools/record-demo.js) | Plays the demo on the original, for the Game Boy too, and makes `demo.c` |

## The box and the label

The cartridge has a cover and a label in the style of the first European Mega Drive games, [ready to print](../boxart/README.md).

<a href="../boxart/README.md"><img src="../docs/images/megadrive-cover.jpg" width="100%" alt="The whole cover, unfolded: the back with four pictures of the game and texts in English, German, French and Norwegian, the spine, and the front."></a>

## Rights

This version is © 2026 Claude & Jonas Follesoe, under the [MIT licence](../LICENSE). The rules, the mazes and the texts come from the program that Roland Jakobs wrote in 1983, which was a version of [an older game](../README.md#the-other-snake-byte) itself. [What applies to the original](../README.md#rights) still applies to those.

The composers have all been dead for more than a hundred years, so their music belongs to everybody. The arrangements are made for this game. The notes of the fugue and of *The Old Castle* were compared with the free scores of the [Mutopia Project](https://www.mutopiaproject.org).

This is homebrew, made for fun. Mega Drive and Genesis are trademarks of SEGA, who have nothing to do with it.
