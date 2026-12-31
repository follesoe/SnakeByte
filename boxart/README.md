# Boxes and labels

A box and a label for each console, in the style of the games of its time: the silver band of the European Game Boy boxes, the black covers with fine lines of the first Mega Drive games, and the green stone in the corner of the first Xbox games.

<a href="together.png"><img src="../docs/images/boxes.jpg" width="100%" alt="The Mega Drive case with a green snake in a stone maze below a castle and a full moon, the Game Boy box with a snake around a tower, and both cartridges with their labels."></a>

<a href="xbox.png"><img src="../docs/images/xbox-box.jpg" width="100%" alt="A green Xbox case with a green snake in front of the moon on the roof of a castle, and the disc, where the snake is wound around the hole."></a>

They are for Snake-Byte on [the Mega Drive](../megadrive/README.md), [the Game Boy](../gameboy/README.md) and [the Xbox](../xbox/README.md).

| To print | Paper | Size |
|---|---|---|
| [`labels.pdf`](labels.pdf) | A4 | Game Boy 42 × 37 mm. Mega Drive 74.7 × 67.7 mm, of which the upper 7.7 mm are folded over the top |
| [`megadrive-cover.pdf`](megadrive-cover.pdf) | A4 | 273 × 181 mm, with a spine of 28 mm |
| [`gameboy-box-a4.pdf`](gameboy-box-a4.pdf) | 2 × A4 | 125 × 125 × 21 mm, in two parts to glue together |
| [`gameboy-box-a3.pdf`](gameboy-box-a3.pdf) | A3 | The same box in one piece |
| [`xbox-cover.pdf`](xbox-cover.pdf) | A4 | 273 × 183 mm, with a spine of 14 mm |
| [`xbox-disc.pdf`](xbox-disc.pdf) | A4 | Two labels for the disc, 118 mm across with a hole of 22 mm |

Print at 100 %, not fitted to the page. There is a ruler on every sheet to check that. The sizes of the cartridge labels come from people who make labels, but those of the box, the covers and the disc are my best estimate. So measure yours first, and try it on plain paper. The numbers are at the top of [`tools/layout.py`](tools/layout.py), and `make layout` makes new sheets, or `make xbox` only those for the Xbox.

## The Mega Drive cover

<a href="megadrive-cover.png"><img src="../docs/images/megadrive-cover.jpg" width="100%" alt="The whole cover, unfolded: the back with four pictures of the game and texts in English, German, French and Norwegian, the spine, and the front."></a>

## The Game Boy box

<img src="../docs/images/gameboy-cover.jpg" width="100%" alt="The back with one picture from each of the three consoles and texts in four languages, one side, and the front with GAME BOY in purple on a silver band.">

## The Xbox cover and disc

<a href="xbox-cover.png"><img src="../docs/images/xbox-cover.jpg" width="100%" alt="The whole cover, unfolded: the back with four pictures of the game and texts in four languages, the spine, and the front with the green stone in its corner."></a>

The cover is as large as that of a DVD, so any case for one will do. A green one looks right.

## How they are made

The snake, the castle and the apples are painted by a program too: [`tools/paint.c`](tools/paint.c). The pictures on the back are from the games.

The sheets and the large pictures are in [Git LFS](https://git-lfs.com). Install it before you clone, or run `git lfs pull` afterwards. Without it you get small text files in their place. The pictures on this page are smaller copies in ordinary Git, so that you can read it without loading all of that. [`tools/together.py`](tools/together.py) makes them.

## Rights

This is homebrew. GAME BOY and MEGA DRIVE are drawn after the lettering on European boxes, and XBOX, its X and the green stone after the covers of 2001, to say what the games are for. They are trademarks of Nintendo, SEGA and Microsoft, who have nothing to do with this. Where their own names and seals of quality were, it says HOMEBREW, and the gold seal is our own.
