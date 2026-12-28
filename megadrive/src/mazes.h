/* What comes out of the original program: the drawing instructions of the 30 mazes, and the title. */

#ifndef MAZES_H
#define MAZES_H

#include <stdint.h>

#define MAZES 30

enum { ACROSS, DOWN, BRICK, GAP, END };

typedef struct {
    uint8_t kind;
    uint8_t brick;      /* which of the bricks; 0 for a gap */
    uint8_t a, b, c;    /* ACROSS: row, from, to. DOWN: column, from, to. BRICK and GAP: column, row */
} Wall;

extern const Wall frame[];
extern const Wall *const mazes[MAZES];

#define LOGO_ROWS 15
#define LOGO_COLUMNS 30
extern const uint8_t logo[LOGO_ROWS][LOGO_COLUMNS];

#endif
