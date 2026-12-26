# Inside Snake-Byte

These are my notes from taking apart `SNAKE.EXE` 2.41, dated 19 January 1984, and comparing it with version 2.32 from an Apricot disk.

Each finding is marked with how it was checked:

- **Tested**: an automatic test in [`test/`](../test) checks it against the running program.
- **Tried**: checked by hand in the running program.
- **Read**: read from the program code only.

## How it was made

- **Microsoft Pascal.** The program still holds the names of the compiler's library parts (`FILUXM`, `CONUXM`, `HEAH`, `MISY`, `PASUXM`, `MISHM` and others), and Microsoft's own library listing has the same names. The compiler was sold for the Sirius 1: a copy with a memo dated 28 May 1982 survives. I don't know the exact version.
- **`SNAKE.PAS`** was the source file, on drive A for 2.41 and on drive B for 2.32.
- **One block of 14.2 KB** is his own code, about a third of the program. It has 55 procedures and functions besides the main program, one of which is never used, and no sign of hand-written assembly.
- **The compiler's safety checks are still on.** Every procedure checks that there is room on the stack, and about 150 places check that a sum did not overflow.
- **The characters came first.** `SNAKE.CHR` is signed R. J. and dated 12 September 1983. The program says December 1983.

## A leftover from when it was built

Right after the program on the disk are 256 bytes that do not belong to it: the end of `SNAKE.OBJ`, the half-finished file between compiling and linking. Its code matches 2.41, with blanks where library addresses had yet to be filled in.

The likely explanation is that it was in memory when the finished program was written to disk, and was copied along ever since. No Pascal source was found on any of the disks.

## The mazes

There is no map or table. Each maze is a list of instructions such as "wall across, row 13, column 7 to 24". There are 179 such lines, plus a few loops for the regular patterns. The field is 30 by 24 cells, and all 30 mazes are the same in both versions. *(Tried)*

Each instruction also says which bricks to use, so a maze can mix them. Maze 1 has no walls of its own.

## The apples

The only chance in the game is the minute and second when it starts. The hour and the date play no part, so there are 3,600 possible games. *(Tested)*

```
seed   = 54328 + 100 × minutes + seconds
seed   = seed × 9749 mod 131072              before each draw
number = trunc(seed / 131072 × n) + 1
column = number(28) + 1,  row = number(22) + 1,  again if the cell is taken
```

The number was meant to be 1000. The program reads the clock as text, `09:15:30`, and adds up the digits without turning them from characters into numbers. "15" becomes 49 × 10 + 53 = 543. Nobody would have noticed, because the error cancels out when the start time is subtracted from the end time.

## Speed

- A counting loop sets the pace. It starts at 5,000, loses 3 with every step, and stops at 1,000. It starts over in each maze. *(Tested)*
- On an Apricot that is about 98 ms per step at first and 24 ms at the very fastest, after some 1,330 steps in one maze.
- Stages 2, 3 and 4 start at 4,000, 3,000 and 2,000: about 80, 61 and 43 ms. *(Tested)*
- Once all apples are eaten the snake stops getting faster, so the run to the exit is at a steady pace. *(Read)*
- The loop only counts, so the pace depends on the processor. The Sirius 1, with its 8088, needs about 125 ms for the first step.

## Rules the instructions leave out

- **Enter pauses the game.** The next key continues it. *(Tested)*
- **Ctrl+Q**, next maze, sets the score to zero. **Ctrl+I**, next stage, does not. *(Tested)*
- The time bar allows **70 steps** per apple. It counts steps, not seconds. *(Tested)*
- Each apple makes the snake 6 cells longer. *(Read)*
- After maze 30 comes maze 1 at the next stage *(Tested)*, up to stage 4 *(Tried)*.
- At one million the score starts again from zero. *(Read)*

### Scoring

| | Points |
|---|---|
| An apple | maze × 5 × (stage + 1), so 10 in the first maze |
| Finishing a maze without losing a life in it | maze × 10 × (stage + 1), so 20 in the first maze |

A flawless maze at stage 1 is therefore worth 120 points times its number *(Tested)*, and a flawless first round 55,800. Extra apples and mazes played again after losing a life also count.

The high score list on the disk was led by "* R. J. *" with 65,310 points in a game of 33 minutes. That is more than a flawless first round, but because of the extra points it does not prove that he reached stage 2.

## The plum

The 1982 original has bouncing plums that kill the snake. Jakobs left them out, but he had started on them:

- `SNAKE.CHR` contains a finished drawing of a round fruit without a stalk, right after the apple.
- The program contains a working procedure that puts it in the maze and marks the spot as deadly. Nothing ever calls it, in either version.

Calling it a plum is a guess, based on the other game. The files do not name it, and there is no code to make it bounce. When it is placed in the maze by hand, it costs a life. *(Tested)*

It could also be an apricot. The Apricot PC came out in September 1983, the same month he signed the font. The drawing is too small to tell, and the program never mentions the Apricot.

## Two versions

Version 2.41 has these things that 2.32 lacks:

- The four stages, and Ctrl+I to go to the next
- Points that grow with the stage
- Steering keys that work in both small and capital letters

The copy of 2.32 on an Apricot disk is dated June 1984, later than 2.41, but it is the older program.

## The 1982 original

The rules, and even the standard keys, follow *Snake Byte* by Chuck Sommerville, published by Sirius Software in 1982. (The company had nothing to do with the Sirius 1 computer.) The differences: no plums, and 30 mazes instead of 28. The layouts of the mazes have not been compared.
