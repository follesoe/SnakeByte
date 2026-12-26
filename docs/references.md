# References

Everything used to identify Snake-Byte and rebuild how it ran on an ACT Apricot PC.
Collected 26 December 2026. "Used for" says what each source settled.

## The game

| Source | Used for |
|---|---|
| [actapricot.org disk list](https://actapricot.org/disks/aprid5ks.htm), disk image [apr00267](https://actapricot.org/disks/apr00267.zip) ("Games 1 Menu Snake Grib Bridge Sue 22") | Snake-Byte 2.32: SNAKE.EXE (15 Jun 1984, MD5 cf3c3b9cb559eb2d5f608439bad5c71c), SNAKE.CHR, SNAKE.TOP |
| Same list, disk image [apr00253](https://actapricot.org/disks/apr00253.zip) ("Tunes 1") | Second, byte-identical copy of the 2.32 program |
| [Victor Games Disk](https://archive.org/details/victor-games-disk), Internet Archive | Snake-Byte 2.41: SNAKE.EXE (19 Jan 1984, MD5 bae93680b4b72e8d2806040204d72812), SNAKE.CHR, SNAKE.TOP |
| [Victor 9000 Games and Graphics v1.0](https://archive.org/details/victor-games-and-graphics-v-1.0), Internet Archive | Second, byte-identical copy of 2.41; its GAME.LST notes that the instructions are in German |
| [Snake Byte](https://en.wikipedia.org/wiki/Snake_Byte) (Wikipedia) and [COMPUTE! review, March 1984](https://www.atarimagazines.com/compute/issue46/045_1_REVIEWS_Snake_Byte_For_VIC_64_Apple_And_Atari.php) | The commercial 1982 game by Chuck Sommerville that this one follows |

High scores: each disk's SNAKE.TOP held eight real entries from 1984 and 1985. The best on the 2.41 disk was the author's own, "* R. J. *" 65,310 in 33:09. The page leaves them all out and starts with an empty list. That score is not in the program code of either version.

MS-DOS message wording for the imitation prompt follows COMMAND.COM on disk apr00267 (version 2.01) and the 2.11 release named for the Apricot PC on Wikipedia. No Microsoft code is included.

### Author and origin

The program names its author as Roland Jakobs, "R. J. Comp. Inc.", with "( C ) Copyrights 12.1983". No licence, address, price or public domain notice is in the files. Web searches on 26 December 2026 found no other trace of him or the company.

| Evidence | What it shows |
|---|---|
| Header of SNAKE.CHR (same in both versions) | Character set "Snake", signed R. J., dated 83/09/12, three months before the program's own date |
| Runtime messages and SNAKE.PAS in SNAKE.EXE | Written in Microsoft Pascal: its library part names match Microsoft's own listing, below |
| [PASCAL.PEM, library listing of Microsoft Pascal 3.11](http://bitsavers.informatik.uni-stuttgart.de/bits/SeattleComputerProducts/MSPAS311/PASCAL.PEM) (seen as a search extract only) | The part names conuxm, filuxm, heah, misy, ordc, mishm and pasuxm |
| [Sirius MS-DOS MS-Pascal](https://archive.org/details/008_sirius-dos-pascal) and the [Victor MS-Pascal manual](https://bitsavers.org/pdf/victor/victor9000/MS-PASCAL_Volume_I.pdf) | Microsoft Pascal was sold for this computer; memo of 28 May 1982 |
| 256 bytes after SNAKE.EXE on both Victor disk images (offset 39900 hex) | The end of SNAKE.OBJ, not yet linked, matching 2.41 |
| Instructions, menus and messages in the program | Originally German, signed "gez.: R. J. 12-83". Country not stated |
| GAME.LST on both Victor disks | An English-speaking disk compiler noted that the instructions are in German |
| [Snake Byte manual, Sirius Software 1982](https://archive.org/stream/sirius_snakebyte_manual/sirius_snakebyte_manual_djvu.txt) | Same rules as this game: 10 apples, 3 lives, 3 penalty apples when the side bar runs out, exit at the top, a life per maze, keys I J K M plus two turning keys. Differences: 28 rooms against 30, and the original has bouncing plums |

Not established: that he lived in Germany, that it was a hobby project, that it was sold or given away, or that Sirius Software knew of it.

## Apricot PC hardware

| Source | Used for |
|---|---|
| [ACT Apricot Service Manual](https://img1.wsimg.com/blobby/go/506014a9-2c9f-4f01-88ff-bc2143f01714/downloads/apricot.pdf?ver=1662626334244) (PDF, 305 pages) | 8086 at 5 MHz; memory shared by screen and processor, with one wait state when needed (IC34); 15 MHz crystal |
| Same manual, Panasonic K-907A9 monitor section (PDF pages 168 to 170) | Tube 240AMB39, 9 inch, 90 degrees, polished; character area 150 x 120 mm; 71.9 Hz fields, interlaced (two fields per picture, so each line is redrawn 36 times a second); 15.79 kHz lines; at least 800 lines resolution; geometry limits |
| [Apricot Technical Reference Manual 1983](https://archive.org/details/bitsavers_appliedComcotTechnicalReferenceManual1983_11705777) | Long-persistence P39 phosphor; 800 x 400 pixels, 80 x 25 cells of 10 x 16; reverse, highlight, underline, strike-through; Sirius-compatible screen |
| [Apricot F1 Technical Reference](https://archive.org/stream/Apricot_F1_Technical_Reference_1983_Apricot/Apricot_F1_Technical_Reference_1983_Apricot_djvu.txt) | Key repeat of 8 or 18 per second (sister model, not the PC itself) |
| [MAME apricot.cpp](https://github.com/mamedev/mame/blob/master/src/mame/act/apricot.cpp) (Dirk Best, BSD-3-Clause) | Screen memory layout, character cell format, attribute bits, clocks. Read for facts; no code copied |

**4.77 or 5 MHz?** Many web pages give the Apricot's processor speed as 4.77 MHz, which is that of the IBM PC. The service manual says 5 MHz in several places and shows how it is made, from a 15 MHz crystal divided by three. This project follows the manual.

## Sirius 1 / Victor 9000 hardware

| Source | Used for |
|---|---|
| [Sirius 1 / Victor 9000 specification](https://www.commodore.ca/history/people/chuck_peddle/Sirius_1_Victor_9000_Specification.pdf) | 12 inch tube, P39 phosphor, 10 x 16 cell |
| [MAME victor9k.cpp](https://github.com/mamedev/mame/blob/master/src/mame/act/victor9k.cpp) | 8088 clock; attribute bit 14 means low intensity there |
| [Sirius Systems Technology](https://en.wikipedia.org/wiki/Sirius_Systems_Technology) (Wikipedia) | 8088 at 5 MHz, history and markets |
| [jmp start ;microcomputers](https://www.jmpstartmicrocomputers.au/sirius-one-victor-9000/) | Eyewitness description of the screen as very sharp |

## Timing

| Source | Used for |
|---|---|
| [SingleStepTests/8086](https://github.com/SingleStepTests/8086) (Daniel Balsom) | Clock-by-clock recordings of a real Intel 8086. The delay loop takes 91 clocks, not the 81 of the printed tables |
| [SingleStepTests/8088](https://github.com/SingleStepTests/8088) (Daniel Balsom) | The same for the 8088: about 119 clocks instead of 97 |
| Intel 8086 published instruction timings | Clock counts in [`cpu.js`](../site/js/cpu.js) |

Result for 2.41, stage 1: about 98 ms per move on the Apricot PC (96 to 99 expected; 110 at the very most, if every memory access had waited) and about 125 ms on the Sirius 1, where possible memory waits are unknown.

## Phosphor and glass

| Source | Used for |
|---|---|
| [HP Application Note 115](https://www.qsl.net/iv3cve/hp/an/pdf/an_115.pdf), Table 3-1 (PDF page 12) | P39 fades to 10% in 150 ms. Checked against the page image. Used on devices that cannot do the full model |
| [BuyingZebra/lcds-and-crts](https://github.com/BuyingZebra/lcds-and-crts) (all rights reserved: read for facts, no code copied) | The idea behind the phosphor model: P39 light fed by energy traps, trap time 26.9 ms solved from the flicker ratio in US patent 4,315,190. Also lists colour coordinates x 0.205, y 0.715 (credited to the Philips T16 data book, 1987) and a 510 mm face radius for a comparable Philips 12 inch tube |
| [`tools/phosphor.py`](../tools/phosphor.py) in this project | Own calculation of that model. A single flash falls to 10% in 106 ms, matching the project above. With the spot redrawn continuously, it falls to 10% in 242 ms. The page's standard keeps this shape but runs it at 120 ms, chosen by eye from memory of the real screen; that is inside the 100 ms to 1 s class and near HP's 150 ms |
| [Cathode Ray Tube Phosphors](http://www.labguysworld.com/crt_phosphor_research.pdf) | P39 peaks at 525 nm, long persistence |
| [FIVRE monochrome tube catalogue](https://frank.pocnet.net/other/Fivre/Fivre_MonochromeCathodeRayTubes.pdf) | Useful area of a comparable 9 inch, 90 degree tube: 183 x 140 mm; classes P39 as long persistence, 100 ms to 1 s |

## Context

| Source | Used for |
|---|---|
| [DigitaltMuseum EFM.00146](https://digitaltmuseum.no/021027838839/datatastatur) | Apricot keyboard in a Norwegian museum, indexed under "Forsvaret" |
| [Apricot PC](https://en.wikipedia.org/wiki/Apricot_PC) (Wikipedia), [GameTrooper's Collection](https://trooper.se/hardware/computers/apricot-pc/), [Centre for Computing History: PC Xi](https://www.computinghistory.org.uk/det/6095/Apricot-PC-XI/) | History, models, memory, floppy drives, keyboard display |
| [Centre for Computing History: Apricot PC](https://www.computinghistory.org.uk/det/1374/Apricot-PC/) | Followed the success of the Sirius 1, which ACT distributed in the UK; Sony 3.5 inch drives |
| [Norwegian video of an Apricot PC](https://www.youtube.com/watch?v=bAU4uzxEGSI) | Listed for viewing; not checked in detail |

## Still estimates

Shape of the phosphor's fade (modelled; no published curve was found), shade of green, strength of glow, scan line depth, radius of the glass, brightness of highlighted characters, time DOS takes to print, and the delay before a held key repeats.

## Checks made on the emulator

- Both versions were run from start to finish: no port access, no bell characters, no unhandled DOS calls. The game is silent.
- 48,748 consecutive screens of a recorded 2.32 game match an independent run in the Unicorn CPU emulator exactly.
- An [autopilot](../tools/autopilot.js) cleared 23 mazes of 2.41 in one game, losing lives along the way. All 30 mazes were compared and are the same in both versions.

What the program's own code shows is collected in [inside-the-program.md](inside-the-program.md). It was disassembled with [Capstone](https://www.capstone-engine.org/).
