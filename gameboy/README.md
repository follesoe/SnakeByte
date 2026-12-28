# Snake-Byte for the Game Boy

Snake-Byte for the first Game Boy, from 1989: four shades of green and four voices. In a Game Boy Color the same cartridge has colours, and in a Super Game Boy it has colours and a frame on the television. It has the same 30 mazes, the same rules and the same pace as the original.

<img src="../docs/images/gameboy.png" width="100%" alt="The title screen, where snakes spell the name of the game above a castle and the moon. Maze 20 in the library with a long snake in it. Maze 21 in front of a large clock.">

<img src="../docs/images/gameboy-color.png" width="100%" alt="The same three pictures on a Game Boy Color: green snakes in a blue night, brown bookshelves with light walls in front of them, and a golden clock.">

[`SnakeByte.gb`](SnakeByte.gb) is the cartridge, for all three. It is tested in the emulators SameBoy, Gambatte and mGBA. It is written for the real machines too, but has not been tried on one yet.

To play it on a Mac, `brew install --cask sameboy` and open the file. On the keyboard the pad is the arrow keys, A and B are <kbd>X</kbd> and <kbd>Z</kbd>, START is <kbd>Enter</kbd> and SELECT is <kbd>Backspace</kbd>. Under *Emulation*, *Emulated Model* you choose the console.

| Button | What it does |
|---|---|
| START | Starts the game. While you play: pause |
| Pad | Steer |
| A and B | Turn right and left, seen from the snake |
| SELECT + right, SELECT + up, SELECT + START | Next maze, next stage, end the game |
| A + B + SELECT + START | Back to the title, as in many games of the time |

If you leave the title alone, it shows the instructions, a game that plays itself, and the high scores. Those are kept in the battery memory of the cartridge, together with your choice of music.

## The castle

The mazes are the floors of a castle, from the gate to the roof. When you leave through the top, the snake climbs the shaft and the camera follows it to the next maze.

The original goes from the last maze straight back to the first one, a little faster. So does this game, but the way up has an end now: whoever finishes maze 30 sees the snake wind its way around the highest tower, up to the moon. It takes no time from the game, and skipping mazes doesn't lead there.

<img src="../docs/images/gameboy-mazes.png" width="100%" alt="All 30 mazes in four shades of green, with the rooms of the castle behind them and the panel beside them.">

The panel on the right shows the points, the best score, the maze, the time until more apples come, how far up the tower you are, the apples that are left, your lives and the stage. When the last life is gone, the field is walled up.

## In colour

The first Game Boy has dark walls in light rooms, because its screen was hard to read. In colour it is the other way round: light walls in a dark castle. Each part of the castle has its own colours, and they change while the snake climbs from one part to the next.

<img src="../docs/images/gameboy-color-mazes.png" width="100%" alt="All 30 mazes on a Game Boy Color: light walls in front of the dark rooms of the castle, a green snake and red apples.">

A Super Game Boy only has four palettes for the whole screen, so the apples there are green. In return there is a wall of the castle around the picture.

<img src="../docs/images/gameboy-super.png" width="100%" alt="The title screen and maze 20 on a Super Game Boy, in a frame of bricks and torches with a snake around it.">

## The music

Before a game you choose the music, and that changes while you choose.

| | |
|---|---|
| A-TYPE | *Slither*, written for this game. It creeps by semitones like a snake |
| B-TYPE | *In the Hall of the Mountain King* by Edvard Grieg, from 1875. It suits a snake too: it creeps, and it gets wilder |
| C-TYPE | The little *Fugue in G minor* by Johann Sebastian Bach, from between 1703 and 1707. All 68 bars. Bach was the C-type in Tetris as well |
| OFF | Only the effects |

The title has the first bars of Bach's *Toccata in D minor* and then *The Old Castle* by Modest Mussorgsky. A new high score and the ending get his *Great Gate of Kiev*, and the end of a game Chopin's funeral march.

Each part of the castle has its own key and its own sound. The music gets a little faster with every stage, and a lot faster when the time is running out. The notes are the same as in the [Mega Drive version](../megadrive/README.md#the-music), in [`score.js`](../megadrive/tools/score.js). Bach wrote his fugue for four voices, and there are three here beside the drums. So the bass takes the lowest voice, and the second voice always the one of the others that has more to say.

## How it fits

A Game Boy shows 160 × 144 dots and the original has 30 × 24 cells beside its panel. A cell here is 4 × 5 dots, so the whole maze is on the screen and there are 40 dots left for the panel. The cells are a little taller than wide, as they are on the Apricot.

| The hardware | What it is used for |
|---|---|
| 256 tiles for each picture | They are not enough: every place in the field has its own tile, 240 of them, and then there are walls, panel and sprites. So the meaning of the tile numbers is changed on the way down the screen, by an interrupt between the lines |
| 1,140 steps of the processor in which the screen can be changed | The game draws in ordinary memory and puts what has changed in a queue. The queue is emptied with the stack pointer, the fastest way there is. That is enough for four lines of the field in every picture, which is the speed of the camera |
| The background | The mazes. The next one is written into it above the screen, while the camera is on its way. In the ending it is one tall picture that the screen moves up on, and the snake grows on it tile by tile |
| The window | The panel, which stays where it is |
| Sprites | The head glides from cell to cell instead of jumping. Apples that sparkle, crumbs, points and large letters. In the ending they can be behind the tower, because that is never black |
| Scrolling line by line | The snakes on the title wriggle until they lie still |
| Two square voices, a wave and noise | Melody, chords or second voice, bass and drums. The effects borrow the second voice and the noise |
| The switch in the cartridge | It has 128 KB, and the processor sees only 32 KB at a time. The rooms of the castle have a part of the cartridge, the notes and the ending another one, and there are three more for the title and the colours. They are switched in for a moment when they are needed |
| The timer | Keeps the beat while the screen is off |

The other two consoles leave a mark in the processor when they start, and that is how the game knows them.

| The colours | What they are used for |
|---|---|
| Game Boy Color: eight palettes for the tiles | Three for the room, one for the floors between the mazes and four for the panel. Which one a tile has is in the second half of the video memory. Between two parts of the castle there are eight steps from one set to the next |
| Game Boy Color: eight palettes for the sprites | The head, the points, the bats and the apples. A red apple is a sprite in front of a green one |
| Super Game Boy: four palettes for places on the screen | Three for the room and one for the panel. While the screen moves up, the rooms have to do with one. The game sends its orders over the lines that the buttons are read with, bit by bit |
| Super Game Boy: the frame | 64 tiles and a map. The console reads them from the screen, which stands still for that moment |

## How close is it?

The rules in [`src/rules.c`](src/rules.c) are a translation of the program from 1983, procedure by procedure, with the addresses in `SNAKE.EXE` as comments. The mazes are taken from the running program and not redrawn. The view only decides how things look, never what happens or how long it takes.

| Test | What it does | Result |
|---|---|---|
| [`rules.test.js`](../megadrive/test/rules.test.js) | Plays the same keys in both programs and compares everything after every step. All 30 mazes, all four stages, and 24 careless games until the last life is lost | The same |
| [`play_in_console.py`](test/play_in_console.py) | Plays all 30 mazes on the finished cartridge by pressing buttons on each of the three consoles in an emulator, and leaves maze 30 through the ending. Compares the state after every step, every dot of the walls and apples in each new maze with its colour, and the time it takes | 12,818 steps and 495 pictures on each console, all the same. A maze takes as long as on the Apricot, to within 0.8 %. More than 1 % is a failure |
| [`screens_in_console.py`](test/screens_in_console.py) | The demo, the choice of music, a high score, the battery memory and the reset | As they should be |

GitHub runs them on every push too, with the cartridge as it is in this folder.

The demo is a recording of the original too. The Game Boy gets the same keys, and the same things happen.

The original sets its pace with a counting loop, 98 ms per step at first and 24 ms at the very end. The Game Boy shows a new picture every 16.7 ms, so a step can't always be exactly as long as it was. What is left over counts towards the next step, and the pace is right on average.

The apples come from the same 3,600 possible games. There is no clock in a Game Boy, so the moment you press START takes the place of the minute and second.

### What is different

- **Everything you see** is new, except for the mazes and the way the snakes spell the title.
- **The ending.** The original has none.
- **Music and sounds.** The original is silent.
- **The texts** are the English ones from the web page, shorter, because a line has room for 18 letters.
- **The list of high scores** has room for six, with names of nine letters. You write yours with the pad.

## Building it

```sh
brew install sdcc rgbds
make          # SnakeByte.gb
make test     # the rules, next to the original. Needs node and a C compiler
make console CORE=path/to/sameboy_libretro.dylib
make console CORE=path/to/gambatte_libretro.dylib MODELS="gameboy color"
make console CORE=path/to/mgba_libretro.dylib MODELS=super
```

`make` also writes `SnakeByte.sym`, which tells the tests where the variables are, so they don't need the compiler. `make data` takes the mazes out of the original, draws the artwork, writes the music and records the demo again.

| File | What is in it |
|---|---|
| [`rules.c`](src/rules.c) | The game. It knows nothing about the Game Boy |
| [`view.c`](src/view.c) | The field and the castle: turns the steps of the rules into movement |
| [`panel.c`](src/panel.c) | The panel on the right |
| [`screens.c`](src/screens.c) | The title, the instructions, the choice of music, the demo, the ending, the result and the high scores |
| [`sound.c`](src/sound.c) | Music and effects |
| [`machine.c`](src/machine.c) | Buttons, clock and battery memory |
| [`video.s`](src/video.s), [`video.c`](src/video.c) | Waking up, the interrupts, and drawing in the field |
| [`colour.c`](src/colour.c) | The colours of the other two consoles, and the frame |
| [`draw-art.js`](tools/draw-art.js), [`pictures.js`](tools/pictures.js), [`rooms.js`](tools/rooms.js), [`letters.js`](tools/letters.js), [`ending.js`](tools/ending.js) | Draw all the artwork, and make `art.c`, `rooms.c`, `ending.c` and `pictures.c` |
| [`colour.js`](tools/colour.js), [`super.js`](tools/super.js) | The same for the Game Boy Color and the Super Game Boy: `colours.c` and `super.c` |
| [`compose.js`](tools/compose.js) | Who plays which notes, and makes `tune.c` and `notes.c` |
| [`record-demo.js`](../megadrive/tools/record-demo.js) | Plays the demo on the original, and makes `demo.c` |

## Rights

This version is © 2026 Claude & Jonas Follesoe, under the [MIT licence](../LICENSE). The rules, the mazes and the texts come from the program that Roland Jakobs wrote in 1983, which was a version of [an older game](../README.md#the-other-snake-byte) itself. [What applies to the original](../README.md#rights) still applies to those. The music by Bach, Mussorgsky, Chopin and Grieg belongs to everybody.
