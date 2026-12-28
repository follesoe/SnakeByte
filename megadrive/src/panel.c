/* The panel on the right: points, time, the tower of mazes, apples, lives and stage. */

#include "art.h"
#include "machine.h"
#include "rules.h"
#include "screens.h"
#include "video.h"
#include "view.h"

#define WHITE (LIT | PALETTE(LETTERS) | TILE_WHITE)
#define GOLD (LIT | PALETTE(LETTERS) | TILE_GOLD)
#define PLAIN (LIT | PALETTE(LETTERS))
#define ICON (LIT | PALETTE(SNAKE))

/* Rows and columns of the panel */
#define FIRST_ROW 7 /* of the tube, the tower and the apples: two mazes to a row */
#define LAST_ROW 21
#define TUBE 1
#define TOWER 3
#define APPLES 7

#define APPLES_A_MAZE 10

static void label(int column, int row, uint16_t font, const char *text)
{
    for (; *text; text++) put_panel(column++, row, font + *text - ' ');
}

/* A number, from its last digit to the left */
static void digits(int column, int row, uint32_t value, int width, bool tall, char fill)
{
    for (; width; width--, column--) {
        int digit = value % 10;
        bool empty = !value && fill == ' ';
        if (tall) {
            put_panel(column, row, empty ? PLAIN | TILE_PANEL : (PLAIN | TILE_TALL) + digit * 2);
            put_panel(column, row + 1, empty ? PLAIN | TILE_PANEL : (PLAIN | TILE_TALL) + digit * 2 + 1);
        } else put_panel(column, row, empty ? PLAIN | TILE_PANEL : WHITE + '0' - ' ' + digit);
        value /= 10;
        if (!value && fill == ' ') value = 0;
    }
}

static void number(int column, int row, uint32_t value, int width, bool tall)
{
    digits(column, row, value, 1, tall, '0');
    if (width > 1) digits(column - 1, row, value / 10, width - 1, tall, ' ');
}

static void icon(int column, int row, uint16_t first)
{
    for (int i = 0; i < 4; i++) put_panel(column + (i & 1), row + (i >> 1), ICON | (first + i));
}

static void line(int row)
{
    put_panel(0, row, PLAIN | (TILE_PANEL + 4));
    for (int column = 1; column < PANEL_COLUMNS - 1; column++) put_panel(column, row, PLAIN | (TILE_PANEL + 3));
    put_panel(PANEL_COLUMNS - 1, row, PLAIN | (TILE_PANEL + 5));
}

/* A part of the panel with each picture, because all of it takes too long */
enum { POINTS, COUNTS, APPLES_LEFT, MAZES_DONE, PARTS };
static int next_part = PARTS;

void update_panel(void)
{
    next_part = 0;
}

static void update_part(int part)
{
    int32_t best = best_score();
    int cell = 0;
    switch (part) {
    case POINTS:
        number(8, 2, game.score, 6, true);
        number(8, 4, game.score > best ? game.score : best, 6, false);
        break;
    case COUNTS:
        number(8, 6, game.maze, 2, false);
        number(4, 23, game.apples + game.extra, 2, true);
        number(8, 23, game.lives, 2, true);
        number(8, 25, game.stage, 1, false);
        for (int i = 0; i < 4; i++) {
            uint16_t lamp = PLAIN | (TILE_LAMP + (i < game.stage ? 2 * i + 2 : 0));
            put_panel(1 + 2 * i, 26, lamp);
            put_panel(2 + 2 * i, 26, lamp + 1);
        }
        break;
    case APPLES_LEFT:
        /* ten apples, of which the eaten ones leave an empty place, and below them those that came because it took too long */
        for (int row = FIRST_ROW; row <= LAST_ROW; row++) {
            for (int column = APPLES; column < APPLES + 2; column++, cell++) {
                bool eaten = cell >= game.apples;
                uint16_t tile = PLAIN | TILE_PANEL;
                if (cell < APPLES_A_MAZE) tile = ICON | (eaten ? TILE_ICON_EATEN : TILE_ICON_APPLE);
                else if (cell - APPLES_A_MAZE < game.extra) tile = ICON | TILE_ICON_APPLE;
                put_panel(column, row, tile);
            }
        }
        break;
    case MAZES_DONE:
        /* the mazes behind you are lit */
        for (int row = FIRST_ROW; row <= LAST_ROW; row++) {
            int upper = 2 * (LAST_ROW - row) + 2;
            int lit = (upper < game.maze ? 2 : 0) | (upper - 1 < game.maze ? 1 : 0);
            const uint16_t *tiles_of_row = tower_map[lit == 3 ? 2 : lit][row - FIRST_ROW];
            for (int i = 0; i < 4; i++) put_panel(TOWER + i, row, PLAIN | tiles_of_row[i]);
        }
        break;
    }
}

bool in_a_hurry(void)
{
    return !game.all_eaten && game.timer <= 20;
}

void animate_panel(void)
{
    if (next_part < PARTS) update_part(next_part++);
    /* the time, in pixels of the tube: red at the bottom, green at the top */
    static int level;
    if (!game.all_eaten && game.timer >= 0) {
        int wanted = game.timer * 12 / 7; /* 70 steps for each apple, and 120 pixels */
        level += level < wanted ? (wanted - level + 7) >> 3 : wanted - level; /* it fills up in a moment */
    }
    bool blink = in_a_hurry() && frames & 8;
    for (int row = LAST_ROW, from = 0; row >= FIRST_ROW; row--, from += 8) {
        int part = level - from;
        int juice = from < 32 ? 2 : from < 64 ? 1 : 0;
        if (blink) juice = 1;
        put_panel(TUBE, row, PLAIN | (TILE_TUBE + juice * 9 + (part < 0 ? 0 : part > 8 ? 8 : part)));
    }
    /* an arrow at the maze you are in */
    int y = (LAST_ROW + 1) * 8 - 4 * game.maze;
    add_sprite(PANEL_COLUMN * 8 + 18 - ((frames >> 3) & 1), y - 1, 1, 1, PLAIN | (TILE_FREE + '>' - ' '));
}

void open_panel(void)
{
    for (int row = 0; row < SCREEN_ROWS; row++) {
        put_panel(0, row, PLAIN | (TILE_PANEL + 1));
        for (int column = 1; column < PANEL_COLUMNS - 1; column++) put_panel(column, row, PLAIN | TILE_PANEL);
        put_panel(PANEL_COLUMNS - 1, row, PLAIN | (TILE_PANEL + 2));
    }
    for (int column = 1; column < PANEL_COLUMNS - 1; column++) {
        put_panel(column, 0, PLAIN | (TILE_PANEL + 6));
        put_panel(column, SCREEN_ROWS - 1, PLAIN | (TILE_PANEL + 7));
    }
    put_panel(0, 0, PLAIN | (TILE_PANEL + 8));
    put_panel(PANEL_COLUMNS - 1, 0, PLAIN | (TILE_PANEL + 9));
    put_panel(0, SCREEN_ROWS - 1, PLAIN | (TILE_PANEL + 10));
    put_panel(PANEL_COLUMNS - 1, SCREEN_ROWS - 1, PLAIN | (TILE_PANEL + 11));
    label(1, 1, GOLD, "SCORE");
    label(1, 4, GOLD, "HI");
    line(5);
    label(1, 6, GOLD, "MAZE");
    line(22);
    icon(1, 23, TILE_ICON_BIG_APPLE);
    icon(5, 23, TILE_ICON_SNAKE);
    label(1, 25, GOLD, "STAGE");
    for (int part = 0; part < PARTS; part++) update_part(part);
    animate_panel();
}
