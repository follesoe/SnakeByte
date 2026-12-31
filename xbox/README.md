<div align="center">

<img src="../docs/images/xbox-box.jpg" width="760" alt="A green Xbox case and its disc. On the cover a green snake rears up in front of the moon on the roof of a castle. On the disc it is wound around the hole.">

# Snake-Byte for the Xbox

**30 mazes in a castle by moonlight, in 3D and with metal.**

[How to play](#play) · [Build the disc](#build-it) · [Print the cover and the disc](../boxart/README.md#the-xbox-cover-and-disc)

</div>

This is a complete game for the original Xbox from 2001. The mazes have walls, the snake has scales, and the moon throws shadows. Underneath are the same 30 mazes, the same rules and the same pace as in [the other versions](../README.md), from the same C files as [the one for the Mega Drive](../megadrive/README.md).

<img src="../docs/images/xbox.jpg" width="100%" alt="Four pictures of the game: the title with a castle in front of the moon, a maze with a floor of cobbles seen from the tower, a long snake up close, and the end, where the snake raises its head in front of the moon.">

It is tested in the emulator xemu, but has not been tried on a real Xbox yet.

## Play

Eat ten apples, and the bars in the north wall go down. Every apple makes you longer, and if you take too long, three more appear. The way out leads up the stairs to the next maze, which is a floor higher in the castle. You have three lives, and get another one for every maze you finish.

After maze 30 there is only the roof, the moon and some fireworks. Then new apples have fallen at the gate, and it all begins again at the next stage, which is faster. There are four.

| Controller | What it does |
|---|---|
| Left stick or pad | Steer |
| X and B, or the triggers | Turn left and right, seen from the snake |
| Y | The next of the three cameras |
| Right stick | Look around |
| START | Pause. From there BACK ends the game, and left and right choose the music |
| BLACK and WHITE | Next stage and next maze, as Ctrl+I and Ctrl+Q did in the original |

With more than one controller, the one that pressed START last is the one that steers. When it is pulled out the game waits.

The three cameras:

1. **From the tower** shows the whole maze, as the original does. The game starts with this one, as it is the easiest to play with.
2. **Close** follows the snake and looks a little ahead. Up on the stick is still up on the screen.
3. **Behind the snake** turns with it. Here left and right on the stick are the snake's own left and right.

The last two show a small map, and a red arrow on the ground points to an apple that is not in the picture.

### High scores

The eight best scores are kept on the hard disk of the Xbox, with the name and the time. When yours is one of them you leave your name: up and down choose a letter, A goes to the next one, B goes back, and START is for when you are done. The title shows the list when you leave it alone for a while, and on a wide screen the one to beat is on the left while you play. The console also remembers which music you chose.

### Up the tower

The tower has five parts of six mazes, and each was built by somebody else: pale stone and flagstones, sandstone and bricks, damp stone and cobbles, the tiles of the great halls, and marble near the moon. The walls are always pale and the floors always dark, so that a maze is as easy to read at the top as at the bottom.

Each part also has its own music, unless you choose a tune while the game is paused. All but one of the tunes are classical music, and all are played by a metal band: four guitars, two lead guitars, a bass and two bass drums, with an orchestra behind them.

| | |
|---|---|
| Title | The *Moonlight Sonata* by Ludwig van Beethoven, 1801. Not the quiet beginning but the furious last movement, with two lead guitars where the piano was |
| Mazes 1 to 6 | *In the Hall of the Mountain King* by Edvard Grieg, 1875. It creeps in with bassoons and a guitar with the hand on its strings, gets faster and faster, and ends with everything the band has |
| 7 to 12 | *Slither*, the game's own tune from [the Mega Drive](../megadrive/README.md), slow and very heavy |
| 13 to 18 | The *Little Fugue* in G minor by Johann Sebastian Bach. Three lead guitars and the bass have a voice each, and come in one after the other |
| 19 to 24 | The storm from *Summer* by Antonio Vivaldi, 1725. The violins have guitars to race, and there is thunder |
| 25 to 30 | The last movement of the symphony *From the New World* by Antonín Dvořák, 1893, for horns and galloping guitars |

### In an emulator

[xemu](https://xemu.app) plays it on Mac, Windows and Linux. It needs a BIOS and a hard disk: [OXOS](https://github.com/kooscode/oxos) is an open one that comes with a disk. On the keyboard the pad is the arrow keys, A, B, X and Y are themselves, START is <kbd>Return</kbd> and BACK is <kbd>Backspace</kbd>.

## How the steps became a snake

The rules know nothing about 3D. Ten times a second, and later forty, they move the head from one cell into the next, all at once. The view in [`src/view.cpp`](src/view.cpp) makes this one movement without changing how long it takes:

- During a step the nose goes through the cell that the rules have the head in, from one edge to the other. A key in that time turns the snake in this very cell, so what you see is where a key works. When the snake runs into a wall, its nose touches the stone.
- The rules take a key at the end of a step, but the nose does not wait for them: it turns as soon as the key is pressed. In the first version the nose was a cell behind the rules, and every turn felt late.
- The body follows exactly the way of the head, with the small waves of a snake on top. A swallowed apple travels down as a bulge.
- The tail leaves a cell when the rules say so. What looks free is free.

## What the console does

- **Light for every dot.** The stones and the scales are flat, but each dot has a direction of its own. The register combiners, eight small steps for each dot, work out the moonlight, the green light around the snake's head and the shine on the scales, all in one go.
- **Shadows** come from a map that is drawn from where the moon is. The chip compares it for every dot by itself.
- **Glow** around flames, eyes and the light on the stairs: everything that shines is drawn once more into a small picture, blurred, and added on top.
- **The hall** that you hear around the effects is the reverb of the sound chip.
- **Music from the disc.** The Mega Drive has to play every note itself. Here there is room for whole recordings, 48,000 dots of sound a second for each ear, which are read while you play.
- **The controller** shakes when you bite, crash, or open the gate.

Everything you see is worked out from numbers by the console itself. The stones for the next part of the tower are cut while you play below it, one row of dots in each picture, so that nothing has to stop for them.

Everything you hear is made when the disc is made. [`tools/band.js`](tools/band.js) is the band: guitars with their amplifiers, a bass, drums, strings, horns, bassoons and voices, each of them worked out from numbers too. [`tools/music.js`](tools/music.js) tells it what to play. All the composers have been dead for more than a hundred years, and the arrangements belong to this game.

## Build it

You need [XODK](https://github.com/kooscode/xodk), an open toolkit for the Xbox, with LLVM 21, and [Node.js](https://nodejs.org):

```sh
make iso XODK=/path/to/xodk
```

The disc is `build/Snake-Byte/Snake-Byte.iso`. The first time takes about a minute longer, because the band has to play.

`XODK_CXXFLAGS_EXTRA` changes what is built: `-DFIRST_MAZE=13` begins in the third part of the tower, `-DSHOW_ENDING` goes straight to the roof, `-DSHOW_RESULT=12345` to the end of a game with so many points, and `-DSMALL_SCREEN=true` draws the picture for an old television. Give these a `BUILD` folder of their own.

## Test it

```sh
make test-iso XODK=/path/to/xodk PLAY="1 12:1"
```

This makes a disc in `build/test/` that holds recordings of the original program, one for each maze. Before the title appears, the console plays them all and compares every pause of the game with the original, including where everything is, the points and the chance. Then it plays the mazes in `PLAY` once more as a game, to measure the pace and how long it takes from a key to a head that turns: here maze 1, and maze 12 with camera 1, the close one. 0 is the tower, and 2 is behind the snake. The result is in the console's log.

## Files

| | |
|---|---|
| `src/machine.cpp` | The clock, the controller, and the recordings |
| `src/view.cpp` | From steps to movement, the cameras, and the signs on the screen |
| `src/render.cpp` | Light, shadows and glow, and what is drawn on top of the picture |
| `src/mazes3d.cpp`, `src/pictures.cpp` | The shapes and the pictures on them |
| `src/sound.cpp` | Effects and music |
| `src/scores.cpp` | The high scores on the hard disk |
| `tools/sounds.js` | Makes the effects, and has the music made |
| `tools/band.js`, `tools/music.js`, `tools/scores.js` | The band, the arrangements, and the notes |

© 2026 Claude & Jonas Follesoe. Xbox is a trademark of Microsoft, who have nothing to do with this.
