<div align="center">

<a href="https://follesoe.github.io/SnakeByte/"><img src="docs/images/title.png" width="760" alt="The opening screen of Snake-Byte on a glowing green monitor. The letters are made of snakes. Version 2.41, (C) Copyrights 12.1983 by Roland Jakobs."></a>

# Snake-Byte

**A snake game from 1983 for the Apricot PC, running in your browser.**<br>
Original program, green screen and all.

<a href="https://follesoe.github.io/SnakeByte/"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/play-button-dark.svg"><img src="docs/images/play-button-light.svg" width="300" alt="Play in your browser"></picture></a>

Now also as a cartridge for the [SEGA Mega Drive](megadrive/README.md) and the [Game Boy](gameboy/README.md), in 3D for the [Xbox](xbox/README.md), and as [Snake Summit](apple/README.md) for iPhone, iPad, Mac, Apple TV and Vision Pro

</div>

Snake-Byte was written in Pascal by **Roland Jakobs** in 1983, and was passed around on disks for the Sirius 1 and the Apricot PC. What you play here is his original program. It runs on an emulated 8086 at the speed of the real machine, with a simulation of the old monitor on top.

I also had a look inside the program, and found a few surprises there. My favourite is [the plum he never used](#the-plum-he-never-used).

## Five ways to play it

<a href="#for-the-mega-drive-the-game-boy-and-the-xbox"><img src="docs/images/boxes.jpg" width="100%" alt="Two game boxes in the style of around 1990, with their cartridges. On the Mega Drive box a green snake hisses in a stone maze below a castle and a full moon. On the Game Boy box it winds around a tower."></a>

| | What it is | Play |
|---|---|---|
| **Apricot PC** | The original program from 1983, on an emulated computer with its green screen | [In your browser](https://follesoe.github.io/SnakeByte/), or read [how to play](#play) |
| **SEGA Mega Drive**, or Genesis | The same mazes, rules and pace in a castle by moonlight, with 16-bit graphics and music | [SnakeByte.bin](https://follesoe.github.io/SnakeByte/cartridges/SnakeByte.bin), 256 KB. [How to play](megadrive/README.md#play) |
| **Game Boy**, Color and Super | The same castle in four shades of green, or in colour, from one cartridge | [SnakeByte.gb](https://follesoe.github.io/SnakeByte/cartridges/SnakeByte.gb), 128 KB. [How to play](gameboy/README.md#play) |
| **Xbox**, the first one | The castle in 3D, with moonlight, shadows and a metal band | [Build the disc](xbox/README.md#build-it) yourself. [How to play](xbox/README.md#play) |
| **iPhone, iPad, Mac**, Apple TV and Vision Pro | *Snake Summit*: a mountain of blocks in the sun, with ten worlds, in one app | [Build the app](apple/README.md#build-it) yourself. [How to play](apple/README.md#play) |

The cartridges run in any good emulator, and the disc in [xemu](https://xemu.app). They are made for the real consoles too, but have not been tried on one yet.

## Why I made this

Playing snake on an Apricot is a core memory from my childhood.

My father was a civilian employee in the Norwegian military, where he was responsible for offering courses to conscripts, in computer use and programming among many other things. When the office closed for Christmas, he brought the Apricot home, so that my two sisters and I could use it and get familiar with computers. This was in 1988, when I was five years old.

The snake game was our favourite. My older sister was the better player. I can't remember exactly how far we got, but I definitely remember seeing [level 21](#the-mazes-are-drawn-by-code).

Those holidays got me interested in computers, and that has shaped my entire life. I have been programming since 1993 and working as a developer since 2004, and today I am the CTO of Blueye Robotics.

I often think back to that computer and that game. It took some detective work just to figure out which computer it was, and then, with great help from Claude, I tracked down the exact game. It is from 1983, and so am I.

## Play

Type `SNAKE` at the DOS prompt and press <kbd>Enter</kbd>. Eat ten apples, then leave through the gap in the top wall. If you take too long, three more apples appear. You have three lives, and get another one for every maze you finish.

| Keys | What they do |
|---|---|
| <kbd>↑</kbd> <kbd>←</kbd> <kbd>↓</kbd> <kbd>→</kbd> or <kbd>I</kbd> <kbd>J</kbd> <kbd>M</kbd> <kbd>K</kbd> | Steer |
| <kbd>1</kbd> and <kbd>3</kbd> | Turn left and right, seen from the snake. Two quick presses make a tight U-turn |
| <kbd>Enter</kbd> | Pause. The original instructions don't mention this one |
| <kbd>Ctrl</kbd>+<kbd>Q</kbd>, <kbd>Ctrl</kbd>+<kbd>I</kbd>, <kbd>Ctrl</kbd>+<kbd>E</kbd> | Next maze, next stage, end the game |
| <kbd>Esc</kbd> | Settings |

On a phone, tap to start and swipe to steer.

<div align="center">
<img src="docs/images/play.gif" width="760" alt="Fourteen seconds of play in maze 19: a long snake winds through nested walls, eats the last apples, and the exit opens at the top.">
</div>

<table>
<tr>
<td width="50%"><img src="docs/images/instructions.png" alt="The original instructions, in German"></td>
<td width="50%"><img src="docs/images/menu.png" alt="The settings menu, drawn on the monitor in the game's own characters"></td>
</tr>
<tr>
<td>The original instructions. The page starts with an English translation, and you can switch to the German text in the settings.</td>
<td>The settings menu uses the game's own characters.</td>
</tr>
</table>

## For the Mega Drive, the Game Boy and the Xbox

The other machine of my childhood was a SEGA Mega Drive, so there is a version for that one too, and one for the Game Boy. They have the same 30 mazes, the same rules and the same pace, but everything you see is new. The mazes have become the floors of a castle, and you climb it from the gate to the moon above the roof. There is music by Bach, Grieg, Mussorgsky and Chopin, and one piece written for the game.

**[On the Mega Drive](megadrive/README.md)** the clouds drift past the moon, and each part of the castle has its own colours and instruments.

<a href="megadrive/README.md"><img src="docs/images/megadrive.png" width="100%" alt="The title screen on a Mega Drive, where snakes spell the name in front of a castle in the moonlight, and maze 11 in the chapel of the castle."></a>

**[On the Game Boy](gameboy/README.md)** one cartridge fits three consoles: dark walls in light rooms on the first one, and a dark castle in colour on a Game Boy Color and a Super Game Boy.

<a href="gameboy/README.md"><img src="docs/images/gameboy-color.png" width="100%" alt="The title screen and two mazes on a Game Boy Color: green snakes in front of a castle, bookshelves and a large clock."></a>

**[On the Xbox](xbox/README.md)** the mazes are the floors of a tower in three dimensions, and the classics are turned up to metal.

<a href="xbox/README.md"><img src="docs/images/xbox.jpg" width="100%" alt="The title on the Xbox with a castle in front of the moon, a maze seen from the tower, a long snake up close, and the end of the climb."></a>

If you would like them on your shelf, there are [boxes, covers and labels to print](boxart/README.md).

## For iPhone, iPad, Mac, Apple TV and Vision Pro

The newest one is for the machines around me today, and has a name of its own: *Snake Summit*. It is one app in Swift, with the same 30 mazes. They lead up a mountain of blocks with [ten worlds](apple/README.md#ten-worlds), from a green meadow past an island, a volcano and a cave of crystals to a castle at night.

<a href="apple/README.md"><img src="docs/images/apple.jpg" width="100%" alt="Six pictures of the game: the title, with a mountain of blocks and a castle on its top, and mazes on a beach, between tulips, between streams of lava, in the snow and at night."></a>

On a phone you swipe, on an iPhone Duo the numbers get a half of their own when it is [half open](apple/README.md#on-iphone-duo), on a television you use the remote, and on Vision Pro the maze stands in your living room. [Two can play](apple/README.md#two-players) against each other: in the same maze, side by side, or each for the high score.

## The machine

The goal is to get as close as possible to playing Snake-Byte on an **ACT Apricot PC** from 1983.

ACT was a British company that had been selling the American Victor 9000 in Britain, under the name Sirius 1. The Apricot was the first computer they designed themselves. It ran MS-DOS but was not IBM compatible. It had more in common with the Sirius, including a very sharp screen for its time, where programs could replace the characters with their own drawings. Snake-Byte uses that for all its graphics.

| The Apricot PC | On this page |
|---|---|
| Intel 8086 processor at 5 MHz | Emulated, at the original speed |
| 9 inch green screen, 800 × 400 dots | Simulated, including the glow and the curved glass |
| MS-DOS 2.11 | Only the parts the game needs, and a small prompt where you can type `SNAKE` |
| 256 KB of memory, two 3.5 inch disk drives of 315 KB | Plenty of memory, and no disks to wait for |
| Keyboard with a small display of its own, 2 lines of 40 characters | Your own keyboard. As far as I can tell, the game never used the display |

## The other Snake Byte

If you had a home computer in the 1980s, you may know another [*Snake Byte*](https://en.wikipedia.org/wiki/Snake_Byte). Chuck Sommerville wrote it for the Apple II, and Sirius Software published it in 1982. It also came out for the Atari and the VIC-20, and for the Commodore 64 the year after. Sirius Software and the Sirius 1 computer have nothing to do with each other, confusingly enough.

Roland Jakobs almost certainly knew that game, because his version has the same rules and even the same keys. He wrote his own program in Pascal, made his own drawings and ended up with 30 mazes, two more than the original. I have found no sign that it was ever sold.

## Getting the feel right

| | How it works here | Where it comes from |
|---|---|---|
| **Speed** | 98 ms per step at the start of a maze | Intel's tables say the program's delay loop takes 81 clocks a round. [Recordings of real chips](https://github.com/SingleStepTests/8086) show 91, so I used that |
| **Ghosting** | Light builds up over a few redraws, then leaves a long faint tail | A model of the monitor's P39 phosphor, adjusted until it looked the way I remember it |
| **Flicker** | Odd and even lines take turns | 71.9 half pictures a second, from the Apricot service manual |
| **Size** | Same size as the original, in millimetres | The picture was 150 × 120 mm on a 9 inch tube. You can hold a bank card against the screen to get it exact |
| **Keys** | Each step uses one key, and quick presses wait their turn | The program itself |

Some of it is still guesswork, like the exact shade of green. All the sources, and what I used them for, are in [docs/references.md](docs/references.md).

## Inside the program

`SNAKE.EXE` is 47,872 bytes, and about a third of that is code Jakobs wrote himself. Most of the rest came with the Pascal compiler.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="docs/images/anatomy-dark.svg">
<img src="docs/images/anatomy-light.svg" alt="What SNAKE.EXE is made of: 14.2 KB of his own code, 19.9 KB of Microsoft's Pascal library, 9.7 KB of texts and data, and a 3 KB header.">
</picture>

### The drawings are a font

The snake, the apples and the bricks are all characters in a font that he drew. The file is signed *R. J.* and dated 12 September 1983, about three months before the game itself.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="docs/images/characters-dark.svg">
<img src="docs/images/characters-light.svg" alt="The characters in SNAKE.CHR: parts of the snake, the apple, the plum, six kinds of brick, the time bar and the alphabet.">
</picture>

### The plum he never used

[The other *Snake Byte*](#the-other-snake-byte) has plums that bounce around and kill the snake. Jakobs' game has no plums, but it looks like he planned them. Next to the apple in his font there is a round fruit without a stalk. The program also has a finished procedure that places this fruit in the maze and makes it deadly, but it is never used. We tried putting one in front of the snake, and it did cost a life.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="docs/images/apple-and-plum-dark.svg">
<img src="docs/images/apple-and-plum-light.svg" alt="The apple and, beside it, the unused plum, enlarged from the font.">
</picture>

I call it a plum because of the other game. The Apricot came out the same month that he signed his font though, so maybe it was meant to be an apricot.

### The mazes are drawn by code

The program has no maps of the mazes. It draws them wall by wall, with instructions like "a wall across, row 13, from column 7 to 24". There are 179 of these. Here are all 30 mazes, taken from the running game:

<picture>
<source media="(prefers-color-scheme: dark)" srcset="docs/images/mazes-dark.svg">
<img src="docs/images/mazes-light.svg" alt="All 30 mazes, from an empty room to a grid of 16 small chambers.">
</picture>

### You can predict the apples

Where the apples land depends only on the minute and second you start the game. Start at the same minute and second another day and you get the same apples, which means there are only 3,600 different games. This is how to find the first apple:

```js
let seed = 54328 + 100 * minutes + seconds;

function random(n) {
  seed = (seed * 9749) % 131072;
  return Math.trunc((seed / 131072) * n) + 1;
}

const column = random(28) + 1;
const row = random(22) + 1;
```

The strange number 54328 comes from a bug. The program reads the clock as text and forgets to convert the digits to numbers, so 15 minutes becomes 543. Nobody would have noticed. The clock is also used to show how long you played, but there the error cancels out.

### The snake speeds up with every step

The snake speeds up a tiny bit with every step it takes, and starts over at normal speed in the next maze. If you stay in the same maze long enough, it ends up about four times as fast.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="docs/images/speed-dark.svg">
<img src="docs/images/speed-light.svg" alt="Milliseconds per step, by steps taken in a maze. Stage 1 starts at 98, stage 2 at 80, stage 3 at 61 and stage 4 at 43. All fall in a straight line to 24.">
</picture>

### A leftover from when it was built

The disk has 256 extra bytes right after the end of the program. They turned out to be the last part of `SNAKE.OBJ`, a temporary file the compiler makes along the way. The addresses of Microsoft's library are still missing in it:

```diff
- SNAKE.OBJ   50 50 9a 00 00 00 00 e8 31 ca    call ????:????
+ SNAKE.EXE   50 50 9a c5 01 56 06 e8 31 ca    call the library, to write some text
```

My best guess is that it was still in memory when he built the game, and that it has followed along from disk to disk since then.

> [!TIP]
> [docs/inside-the-program.md](docs/inside-the-program.md) has more details, like how the scoring works and what changed between versions.

## How this project works

<picture>
<source media="(prefers-color-scheme: dark)" srcset="docs/images/how-it-works-dark.svg">
<img src="docs/images/how-it-works-light.svg" alt="Your keys go to the Apricot, where the DOS calls in machine.js talk to SNAKE.EXE, running on an 8086 in cpu.js. It writes to the screen memory, 80 by 25 characters. From there the picture goes to the monitor: 800 by 400 dots in tube.js, the P39 phosphor in shaders.js, and the glass with its glow, lines and curve. That is what you see on your screen.">
</picture>

Everything is written in plain JavaScript and WebGL, without libraries or a build step. You don't need any ROMs from the original machine, because the emulator handles the DOS calls itself.

```sh
npm start    # then open http://localhost:8000
npm test
```

The tests run the original program and check most of the claims in this README, including the apples, the speeds and the plum.

| Folder | What is in it |
|---|---|
| [`site/`](site) | The web page |
| [`original/`](original) | The original program and font from 1983 |
| [`test/`](test) | The tests |
| [`tools/`](tools) | The autopilot that plays the game, and the scripts behind the pictures |
| [`megadrive/`](megadrive) | [The same game for the SEGA Mega Drive](megadrive/README.md) |
| [`gameboy/`](gameboy) | [The same game for the Game Boy](gameboy/README.md), with colours on a Game Boy Color and a Super Game Boy |
| [`xbox/`](xbox) | [The same game for the Xbox](xbox/README.md), in 3D |
| [`apple/`](apple) | [Snake Summit](apple/README.md), the game for iPhone, iPad, Mac, Apple TV and Vision Pro, in Swift |
| [`boxart/`](boxart) | [Boxes, covers and labels](boxart/README.md) for all three consoles, ready to print |
| [`docs/`](docs) | [Details about the program](docs/inside-the-program.md) and [references](docs/references.md) |

Every push to `main` runs the tests. They also play all 30 mazes on both cartridges, on four emulated consoles, and compare every step with the original. If all is well, `site/` is published to GitHub Pages. The cartridges in it are links to the ones in the folders of the consoles.

## Who was Roland Jakobs?

I wish I knew. The instructions are in German, so he probably lived in a German-speaking country. The title screen says "R. J. Comp. Inc. proudly present", which I think is a joke. I have searched for him and the company, but found nothing apart from the game.

If you are Roland Jakobs, or know him, [please get in touch](https://github.com/follesoe/SnakeByte/issues). I would love to say thank you, and to ask about that plum.

## Rights

Snake-Byte is © 1983 Roland Jakobs. I have not found any licence for it. The game is included here to preserve it, and the licence of this project does **not** cover it.

The rest is under the [MIT licence](LICENSE).
