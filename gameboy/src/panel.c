/* The panel on the right: points, maze, time, the tower, apples, lives and stage. */

#include "art.h"
#include "colour.h"
#include "machine.h"
#include "rules.h"
#include "screens.h"
#include "video.h"
#include "view.h"

/* Rows of the panel */
#define ROW_SCORE 1
#define ROW_BEST 2
#define ROW_MAZE 4
#define FIRST_ROW 5 /* of the glass, the tower and the apples */
#define LAST_ROW 12
#define ROW_LIVES 14
#define ROW_STAGE 16
#define PLACE(column, row) (PANEL_MAP + (row) * 32 + (column))

#define FLOORS 30
#define GLASS_HEIGHT 64
#define APPLES_A_MAZE 10

/* --- Numbers --- */

uint8_t digits[6];

uint8_t find_digits(uint32_t value)
{
    /* the processor cannot divide, but it does not take many subtractions either */
    static const uint32_t POWERS[2] = {100000UL, 10000UL};
    static const uint16_t SMALL_POWERS[3] = {1000, 100, 10};
    for (uint8_t i = 0; i < 2; i++) {
        uint8_t digit = 0;
        while (value >= POWERS[i]) {
            value -= POWERS[i];
            digit++;
        }
        digits[i] = digit;
    }
    uint16_t rest = value;
    for (uint8_t i = 0; i < 3; i++) {
        uint8_t digit = 0;
        while (rest >= SMALL_POWERS[i]) {
            rest -= SMALL_POWERS[i];
            digit++;
        }
        digits[2 + i] = digit;
    }
    digits[5] = rest;
    uint8_t zeros = 0;
    while (zeros < 5 && !digits[zeros]) zeros++;
    return zeros;
}

/* --- Rows that the game draws itself: five tiles with one bit for each dot --- */

static uint8_t live[5][8]; /* tiles, lines */
static uint8_t pale[5][8]; /* the dots that are only grey */

static void clear_live(void)
{
    for (uint8_t i = 0; i < 40; i++) live[0][i] = pale[0][i] = 0;
}

/* Something of up to 8 dots across, at x from the left edge of the panel */
static void stamp(uint8_t (*to)[8], const uint8_t *dots, uint8_t height, uint8_t x, uint8_t y)
{
    uint8_t *left = &to[x >> 3][y];
    uint8_t shift = x & 7;
    for (; height; height--) {
        uint16_t line = (uint16_t)*dots++ << 8;
        for (uint8_t i = shift; i; i--) line >>= 1;
        left[0] |= line >> 8;
        left[8] |= (uint8_t)line;
        left++;
    }
}

static void put_live(uint8_t first)
{
    static uint8_t tiles[80];
    uint8_t *to = tiles;
    for (uint8_t i = 0; i < 40; i++) {
        uint8_t dark = live[0][i];
        uint8_t low = dark | pale[0][i];
        if (in_the_dark) {
            /* 1 is the paper, and 0 is what is only grey */
            low = ~pale[0][i];
            if (i < 8) low &= 0x7F;
            else if (i >= 32) low &= 0xFE;
        } else if (i < 8) {
            dark |= 0x80;
            low |= 0xC0;
        } else if (i >= 32) {
            dark |= 0x01;
            low |= 0x03;
        }
        *to++ = low;
        *to++ = dark;
    }
    blit_count = 40;
    blit(TILES + ((uint16_t)first << 4), tiles);
}

/* A number that ends at x */
static void put_number(uint32_t value, uint8_t x)
{
    uint8_t zeros = find_digits(value);
    x -= (6 - zeros) * 6;
    for (uint8_t i = zeros; i < 6; i++, x += 6) stamp(live, number_dots[digits[i]], 7, x, 1);
}

/* --- What there is to show, a part of it with each picture --- */

static uint8_t drawn; /* the first tile of a row that is ready. It goes to the screen with the next picture, because both take long. */

enum { SCORE, BEST, MAZE, COUNTERS, FLOORS_LIT, LIVES, STAGE, PARTS };
static uint8_t next_part = PARTS;

static struct {
    int32_t score, best;
    uint8_t maze, apples, stage;
    int16_t extra, lives;
} shown;

void update_panel(void)
{
    next_part = 0;
}

static uint8_t floors_lit[8]; /* in each row */

static void light_floors(uint8_t row, uint8_t lit)
{
    /* the lowest row has floors 1 to 4 */
    int8_t here = lit - ((LAST_ROW - row) << 2);
    if (here < 0) here = 0;
    if (here > 4) here = 4;
    row -= FIRST_ROW;
    if (!row && here == 2) here = 4; /* the last floor, and the roof */
    if (floors_lit[row] == (uint8_t)here) return;
    floors_lit[row] = (uint8_t)here;
    /* each row has its own two tiles, put together from a dark and a lit castle */
    static uint8_t tiles[32];
    uint8_t dark = (4 - here) << 2; /* bytes, from above */
    const uint8_t *from = castle_tiles[in_the_dark][0] + ((uint16_t)row << 5);
    const uint8_t *bright = castle_tiles[in_the_dark][1] + ((uint16_t)row << 5);
    for (uint8_t i = 0; i < 32; i++) tiles[i] = (i & 15) < dark ? from[i] : bright[i];
    blit_count = 16;
    blit(TILES + ((uint16_t)(uint8_t)(TILE_FLOORS + (row << 1)) << 4), tiles);
}

/* Returns whether there was anything to do. */
static bool update_part(uint8_t part)
{
    switch (part) {
    case SCORE:
        if (game.score == shown.score) return false;
        shown.score = game.score;
        clear_live();
        put_number(shown.score, 38);
        drawn = LIVE_SCORE;
        return true;
    case BEST: {
        int32_t best = best_score();
        if (game.score > best) best = game.score;
        if (best == shown.best) return false;
        shown.best = best;
        clear_live();
        stamp(live, small_dots[10], 5, 4, 1);
        stamp(live, small_dots[11], 5, 8, 1);
        uint8_t zeros = find_digits(best);
        for (uint8_t i = zeros; i < 6; i++) stamp(live, small_dots[digits[i]], 5, 14 + (i << 2), 1);
        drawn = LIVE_BEST;
        return true;
    }
    case MAZE:
        if (game.maze == shown.maze) return false;
        clear_live();
        put_number(game.maze, game.maze > 9 ? 26 : 23);
        /* the glass begins right below */
        (in_the_dark ? pale : live)[0][7] |= 0x1F;
        drawn = LIVE_MAZE;
        return true;
    case FLOORS_LIT:
        if (game.maze == shown.maze) return false;
        shown.maze = game.maze;
        for (uint8_t row = FIRST_ROW; row <= LAST_ROW; row++) light_floors(row, game.maze);
        return true;
    case COUNTERS: {
        if (game.apples == shown.apples && game.extra == shown.extra) return false;
        shown.apples = game.apples;
        shown.extra = game.extra;
        /* ten apples, of which the eaten ones leave a dot, and below them those that came because it took too long */
        uint8_t place = 0;
        for (uint8_t row = FIRST_ROW; row <= LAST_ROW; row++) {
            for (uint8_t right = 0; right < 2; right++, place++) {
                uint8_t tile;
                if (place < APPLES_A_MAZE) tile = place < shown.apples ? TILE_COUNTER + 2 : TILE_COUNTER;
                else if (place - APPLES_A_MAZE < shown.extra) tile = TILE_COUNTER + 2;
                else {
                    poke(PLACE(3 + right, row), panel_map[FIRST_ROW][3 + right]);
                    continue;
                }
                poke(PLACE(3 + right, row), tile + right);
            }
        }
        return true;
    }
    case LIVES:
        if (game.lives == shown.lives) return false;
        shown.lives = game.lives;
        clear_live();
        stamp(live, number_dots[10], 7, 17, 1);
        put_number(shown.lives, shown.lives > 9 ? 36 : 30);
        drawn = LIVE_LIVES;
        return true;
    default:
        if (game.stage == shown.stage) return false;
        shown.stage = game.stage;
        clear_live();
        for (uint8_t i = 0; i < 4; i++) stamp(i < shown.stage ? live : pale, chevron_dots, 7, 5 + (i << 3), 0);
        drawn = LIVE_STAGE;
        return true;
    }
}

bool in_a_hurry(void)
{
    return !game.all_eaten && game.timer <= 20;
}

/* A part takes the time of 60 lines, and there are pictures with a long step of the game in them. */
__sfr __at(0xFF44) LINE;
#define TIME_LEFT (LINE < 76 || LINE > 143)

static uint8_t level; /* of the glass */

static void fill_glass(uint8_t wanted)
{
    /* only the tiles between the old level and the new one */
    while (level != wanted) {
        uint8_t row = level < wanted ? level >> 3 : (uint8_t)(level - 1) >> 3;
        uint8_t from = row << 3;
        if (level < wanted) level = wanted > from + 8 ? from + 8 : wanted;
        else level = wanted < from ? from : wanted;
        poke(PLACE(0, LAST_ROW - row), TILE_GLASS + level - from);
    }
}

void animate_panel(void)
{
    if (!(frames & 15)) {
        /* the floor you are on */
        light_floors(LAST_ROW - ((uint8_t)(shown.maze - 1) >> 2), frames & 16 ? shown.maze : shown.maze - 1);
    } else if (TIME_LEFT) {
        if (drawn) {
            put_live(drawn);
            drawn = 0;
        } else {
            while (next_part < PARTS && !update_part(next_part++)) {
            }
        }
    }
    if (!game.all_eaten && game.timer >= 0) {
        /* 70 steps for each apple */
        uint8_t wanted = (uint16_t)((uint8_t)game.timer * 235U) >> 8;
        if (wanted > level + 6) wanted = level + 6; /* it fills up in a moment */
        fill_glass(wanted);
    }
}

/* While the screen is off */
void open_panel(void)
{
    for (uint8_t row = 0; row < 18; row++) {
        copy(PLACE(0, row), panel_map[row], 5);
        colour_tiles(PLACE(0, row), panel_palettes[row], 5);
    }
    for (uint8_t row = FIRST_ROW; row <= LAST_ROW; row++) poke(PLACE(0, row), TILE_GLASS);
    level = 0;
    for (uint8_t i = 0; i < 8; i++) floors_lit[i] = 255;
    shown.score = shown.best = -1;
    shown.maze = shown.apples = shown.stage = 0;
    shown.extra = shown.lives = -1;
    for (uint8_t part = 0; part < PARTS; part++) {
        update_part(part);
        if (drawn) put_live(drawn);
        drawn = 0;
    }
}
