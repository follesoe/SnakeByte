/* The video chip. See video.h. */

#include "video.h"
#include "art.h"
#include "machine.h"

#define DATA (*(volatile uint16_t *)0xC00000)
#define CONTROL (*(volatile uint16_t *)0xC00004)
#define CONTROL_LONG (*(volatile uint32_t *)0xC00004)

/* The video memory. Everything before this is for tiles. */
#define SPRITES 0xA800
#define SCROLL 0xAC00
#define WINDOW 0xB000
#define PLANE_A 0xC000
#define PLANE_B 0xE000

#define VRAM 0x40000000
#define CRAM 0xC0000000
#define VSRAM 0x40000010
#define BY_DMA 0x80

#define DISPLAY_OFF 0x34
#define DISPLAY_ON 0x74
#define NO_WINDOW 0
#define WINDOW_ON_THE_RIGHT (0x80 | PANEL_COLUMN / 2)

#define LINES (SCREEN_ROWS * 8)
#define BANDS (SCREEN_ROWS + 1) /* of the sky, each as high as a row */

/* --- Copying by DMA: a list that is worked through while the beam goes back up --- */

typedef struct {
    const void *from;
    uint16_t to, words;
} Copy;
#define COPIES 64
static Copy copies[COPIES];
static int copy_count;
static volatile bool ready;

static void set_register(int number, int value)
{
    CONTROL = 0x8000 | (number << 8) | value;
}

static uint32_t address_of(uint32_t kind, uint16_t address)
{
    return kind | ((uint32_t)(address & 0x3FFF) << 16) | (address >> 14);
}

static void copy_now(uint32_t kind, uint16_t to, const void *from, uint16_t words)
{
    uint32_t source = (uint32_t)from >> 1;
    uint32_t command = address_of(kind, to) | BY_DMA;
    volatile uint16_t start = command; /* early consoles want the word that starts it to come from memory */
    set_register(19, words & 0xFF);
    set_register(20, words >> 8);
    set_register(21, source & 0xFF);
    set_register(22, source >> 8 & 0xFF);
    set_register(23, source >> 16 & 0x7F);
    CONTROL = command >> 16;
    CONTROL = start;
}

static void copy_later(uint16_t to, const void *from, int words)
{
    if (copy_count < COPIES) copies[copy_count++] = (Copy){from, to, words};
}

void change_tiles(int first, const void *from, int count)
{
    copy_later(first * 32, from, count * 16);
}

/* --- Planes --- */

static uint16_t plane[PLANE_SIZE][PLANE_SIZE];
static bool plane_changed[PLANE_SIZE], any_plane_changed;
static uint16_t panel[SCREEN_ROWS][PANEL_COLUMNS];
static bool panel_changed[SCREEN_ROWS], any_panel_changed;
static bool window_shown;
int scroll_x, scroll_y;

void put_tile(int column, int row, uint16_t tile)
{
    row &= PLANE_SIZE - 1;
    if (plane[row][column] == tile) return;
    plane[row][column] = tile;
    plane_changed[row] = any_plane_changed = true;
}

uint16_t tile_at(int column, int row)
{
    return plane[row & (PLANE_SIZE - 1)][column];
}

uint16_t *change_row(int row)
{
    row &= PLANE_SIZE - 1;
    plane_changed[row] = any_plane_changed = true;
    return plane[row];
}

void clear_plane(void)
{
    for (int row = 0; row < PLANE_SIZE; row++) {
        for (int column = 0; column < PLANE_SIZE; column++) plane[row][column] = LIT;
        plane_changed[row] = true;
    }
    any_plane_changed = true;
}

void write_text(int column, int row, uint16_t font, const char *text)
{
    for (; *text; text++) put_tile(column++, row, (font | LIT | PALETTE(LETTERS)) + *text - ' ');
}

void put_panel(int column, int row, uint16_t tile)
{
    if (panel[row][column] == tile) return;
    panel[row][column] = tile;
    panel_changed[row] = any_panel_changed = true;
}

void show_window(bool on)
{
    window_shown = on;
}

/* More than this takes longer than the beam needs to go back up. */
#define ROWS_AT_ONCE 32
#define PANEL_ROWS_AT_ONCE 5

static void copy_planes(void)
{
    /* Rows that follow each other go together: starting a copy takes longer than a few more tiles. */
    int left = ROWS_AT_ONCE;
    for (int row = 0; any_plane_changed && row < PLANE_SIZE; row++) {
        if (!plane_changed[row]) continue;
        if (!left) return;
        int first = row;
        while (row < PLANE_SIZE && plane_changed[row] && left) {
            plane_changed[row++] = false;
            left--;
        }
        copy_later(PLANE_A + first * PLANE_SIZE * 2, plane[first], (row - 1 - first) * PLANE_SIZE + SCREEN_COLUMNS);
        row--; /* the one after these may still have to be done */
    }
    any_plane_changed = false;
    /* The panel is in no hurry. What does not fit comes with the next picture. */
    left = PANEL_ROWS_AT_ONCE;
    for (int row = 0; any_panel_changed && row < SCREEN_ROWS; row++) {
        if (!panel_changed[row]) continue;
        if (!left--) return;
        panel_changed[row] = false;
        copy_later(WINDOW + (row * PLANE_SIZE + PANEL_COLUMN) * 2, panel[row], PANEL_COLUMNS);
    }
    any_panel_changed = false;
}

/* --- The world outside, and how it moves --- */

/* At most, for each picture. In the dark, nobody sees the rest of it coming. */
#define NEW_ROWS 6
#define NEW_TILES (dimmed >= 7 ? 110 : 48)
#define NEW_RUNS (dimmed >= 7 ? 30 : 18)
#define AHEAD ((WORLD_REACH - SCREEN_ROWS) / 2) /* rows that are there before they are seen */
static uint8_t world_rows[PLANE_SIZE]; /* which row of the world is where */
static int world_y;
static int complete = -1; /* the first row on the screen, when all of them are there */

bool world_is_here(void)
{
    return world_y >> 3 == complete;
}
static uint32_t line_scroll[8 + LINES + 8]; /* plane A and plane B; the first and last row of tiles may stick out */

void show_world(int y)
{
    world_y = y;
}

static void copy_world(void)
{
    /*
     * The world has more tiles than the video memory can hold. So each row brings its own, and those of the rows that are
     * out of sight make room for them. draw-art.js has found a place for each, so that no two are ever in each other's way.
     */
    static uint16_t holds[WORLD_SLOTS]; /* the tile in each place, plus one */
    int top = world_y >> 3;
    if (top == complete) return;
    int first = top - AHEAD, last = top + SCREEN_ROWS + AHEAD;
    if (last - first > WORLD_REACH) last = first + WORLD_REACH;
    if (first < 0) first = 0;
    if (last >= WORLD_ROWS) last = WORLD_ROWS - 1;
    for (int place = 0; place < PLANE_SIZE; place++) {
        if (world_rows[place] < first || world_rows[place] > last) world_rows[place] = 0xFF;
    }
    int rows = NEW_ROWS, count = NEW_TILES, runs = NEW_RUNS;
    for (int row = first; row <= last; row++) {
        int place = row & (PLANE_SIZE - 1);
        if (world_rows[place] == row) continue;
        if (!rows--) return;
        const uint16_t *end = row_tiles + row_starts[row + 1];
        for (const uint16_t *next = row_tiles + row_starts[row]; next < end;) {
            int tile = *next++, slot = world_slots[tile];
            if (holds[slot] == tile + 1) continue;
            if (!runs-- || count <= 0) return;
            /* those that follow each other go together, but not across a border of 128 KB */
            int length = 1;
            holds[slot] = tile + 1;
            while (next < end && *next == tile + length && world_slots[*next] == slot + length && holds[slot + length] != tile + length + 1 &&
                   length < count && (uint32_t)world_tiles[tile + length] & 0x1FFFF) {
                holds[slot + length] = tile + length + 1;
                length++;
                next++;
            }
            count -= length;
            copy_later((TILE_WORLD + slot) * 32, world_tiles[tile], length * 16);
        }
        world_rows[place] = row;
        copy_later(PLANE_B + place * PLANE_SIZE * 2, world[row], PLANE_SIZE);
    }
    complete = top;
}

/* Every line has its own scroll value, so each layer of clouds drifts at its own speed. */
static void scroll_lines(void)
{
    uint32_t *to = line_scroll + 8 - (world_y & 7);
    const uint8_t *speed = world_speed + (world_y >> 3);
    uint32_t shift = (uint32_t)(uint16_t)scroll_x << 16;
    uint16_t time = frames;
    for (int row = 0; row <= SCREEN_ROWS; row++) {
        uint16_t drift = (uint16_t)(time * *speed++) >> 5;
        uint32_t value = shift | (drift & 511);
        *to++ = value;
        *to++ = value;
        *to++ = value;
        *to++ = value;
        *to++ = value;
        *to++ = value;
        *to++ = value;
        *to++ = value;
    }
}

/* --- Sprites --- */

typedef struct {
    int16_t y;
    uint8_t size, link;
    uint16_t tile;
    int16_t x;
} Sprite;
#define MOST_SPRITES 80
static Sprite sprites[MOST_SPRITES];
static int sprite_count;

void add_sprite(int x, int y, int width, int height, uint16_t tile)
{
    if (sprite_count == MOST_SPRITES || x <= -32 || x >= SCREEN_COLUMNS * 8 || y <= -32 || y >= LINES) return;
    sprites[sprite_count] = (Sprite){y + 128, (width - 1) << 2 | (height - 1), sprite_count + 1, tile, x + 128};
    sprite_count++;
}

static void copy_sprites(void)
{
    if (!sprite_count) sprites[sprite_count++] = (Sprite){0}; /* above the screen */
    sprites[sprite_count - 1].link = 0;
    copy_later(SPRITES, sprites, sprite_count * 4);
}

/* --- Colours: 0000 BBB0 GGG0 RRR0 --- */

static uint16_t wanted[64], current[64], shown[64];
static bool colours_changed;
int dimmed;

const uint16_t *sky;
static const uint16_t *sky_before;
static uint16_t mixed_sky[BANDS], dimmed_sky[2][BANDS];
static const uint16_t *next_sky = world_sky;
static const uint16_t *volatile sky_from = world_sky;
static uint8_t next_sky_offset;
static volatile uint8_t sky_offset; /* how far the first band has moved up, in steps of two lines */
/* For the interrupt between the lines, in boot.s */
const uint16_t *volatile sky_at = world_sky;
volatile uint8_t sky_begun;

void want_colours(int palette, const uint16_t *colours)
{
    for (int i = 1; i < 16; i++) wanted[palette * 16 + i] = colours[i];
}

void take_colours(void)
{
    for (int i = 0; i < 64; i++) current[i] = wanted[i];
    sky_before = sky;
    colours_changed = true;
}

/* One step for each of red, green and blue */
static uint16_t towards(uint16_t from, uint16_t to)
{
    for (int unit = 0x002; unit <= 0x200; unit <<= 4) {
        uint16_t a = from & (unit * 7), b = to & (unit * 7);
        if (a < b) from += unit;
        else if (a > b) from -= unit;
    }
    return from;
}

/*
 * All three at once. Between them there is a bit to spare: it holds whatever is borrowed or carried, and is then spread
 * over the colour that it came from.
 */
static uint16_t dim_colour(uint16_t colour, uint16_t steps)
{
    colour = (colour | 0x1110) - steps;
    uint16_t enough = colour & 0x1110;
    return colour & (enough - (enough >> 4)) & 0x0EEE;
}

static uint16_t brighten_colour(uint16_t colour, uint16_t steps)
{
    colour += steps;
    uint16_t too_much = colour & 0x1110;
    return (colour | (too_much - (too_much >> 4))) & 0x0EEE;
}

static void dim_colours(uint16_t *to, const uint16_t *from, int count)
{
    uint16_t steps = (dimmed < 0 ? -dimmed : dimmed) * 0x0222;
    if (dimmed < 0) {
        while (count--) *to++ = brighten_colour(*from++, steps);
    } else {
        while (count--) *to++ = dim_colour(*from++, steps);
    }
}

static void mix_colours(void)
{
    static int dimmed_before;
    static const uint16_t *dimmed_from;
    static bool buffer;

    if (frames & 1) {
        for (int i = 0; i < 64; i++) {
            if (current[i] == wanted[i]) continue;
            current[i] = towards(current[i], wanted[i]);
            colours_changed = true;
        }
    }
    const uint16_t *wanted_sky = sky ? sky : world_sky + (world_y >> 3);
    next_sky_offset = sky ? 0 : (world_y >> 1) & 3;
    if (sky != sky_before) {
        /* from one sky to another */
        bool same = true;
        for (int i = 0; i < BANDS; i++) {
            if (frames & 1) mixed_sky[i] = towards(mixed_sky[i], wanted_sky[i]);
            same &= mixed_sky[i] == wanted_sky[i];
        }
        if (same) sky_before = sky;
        wanted_sky = mixed_sky;
    } else if (sky) {
        for (int i = 0; i < BANDS; i++) mixed_sky[i] = sky[i];
    }
    if (dimmed && dimmed == dimmed_before && wanted_sky == dimmed_from && wanted_sky != mixed_sky && !colours_changed) return;
    dimmed_from = wanted_sky;
    if (dimmed || dimmed != dimmed_before) {
        dim_colours(shown, current, 64);
        buffer = !buffer;
        dim_colours(dimmed_sky[buffer], wanted_sky, BANDS);
        wanted_sky = dimmed_sky[buffer];
        colours_changed = true;
    } else if (colours_changed) {
        for (int i = 0; i < 64; i++) shown[i] = current[i];
    }
    dimmed_before = dimmed;
    next_sky = wanted_sky;
}

/* --- From one picture to the next --- */

uint32_t pictures;

void next_frame(void)
{
    mix_colours();
    copy_planes();
    copy_world();
    copy_sprites();
    scroll_lines();
    copy_later(SCROLL, line_scroll + 8, LINES * 2);
    pictures++;
    uint32_t before = frames;
    ready = true;
    while (frames == before) {
    }
    sprite_count = 0;
}

/* If the next picture is not ready yet, the old one stays. */
void flush_video(void)
{
    if (ready) {
        set_register(15, 2);
        for (int i = 0; i < copy_count; i++) copy_now(VRAM, copies[i].to, copies[i].from, copies[i].words);
        copy_count = 0;
        if (colours_changed) copy_now(CRAM, 0, shown, 64);
        colours_changed = false;
        set_register(17, window_shown ? WINDOW_ON_THE_RIGHT : NO_WINDOW);
        CONTROL_LONG = VSRAM;
        DATA = scroll_y;
        DATA = world_y;
        sky_from = next_sky;
        sky_offset = next_sky_offset;
        ready = false;
    }
    /*
     * From here on every word goes to the first colour, so the interrupt between the lines only has to write.
     * The distance to the next interrupt is always taken when one happens. So there is an extra one to begin with, that
     * sets the distance to the height of a band. The first band ends after the second one, and can have any height.
     */
    set_register(10, 3 - sky_offset);
    set_register(15, 0);
    CONTROL_LONG = CRAM;
    DATA = *sky_from;
    sky_at = sky_from + 1;
    sky_begun = false;
    /* The rest of what is done for every picture does not have to hold up the sky. */
    __asm__ volatile("move.w #0x2300, %sr");
}

/* --- Start --- */

void start_video(void)
{
    /* A real console wakes up with anything in here, so every register that matters gets a value. */
    static const uint8_t registers[] = {
        0x14,           /* 0: interrupt between lines */
        DISPLAY_OFF,    /* 1: dark for now, interrupt at the end of a picture, 28 rows */
        PLANE_A >> 10,
        WINDOW >> 10,
        PLANE_B >> 13,
        SPRITES >> 9,
        0x00,
        0x00,           /* 7: the first colour is behind everything */
        0x00, 0x00,
        3,              /* 10: how often between lines */
        0x03,           /* 11: scroll every line on its own */
        0x89,           /* 12: 40 columns, with shadow and highlight */
        SCROLL >> 10,
        0x00,
        0x02,           /* 15: from one word to the next */
        0x11,           /* 16: planes of 64 x 64 */
        NO_WINDOW,
        0x00,
    };
    (void)CONTROL;
    for (unsigned i = 0; i < sizeof registers; i++) set_register(i, registers[i]);
    CONTROL_LONG = VRAM;
    for (uint16_t i = 0x8000; i; i--) DATA = 0;
    for (int i = 0; i < TILES; i += 32) copy_now(VRAM, i * 32, tiles[i], (TILES - i < 32 ? TILES - i : 32) * 16);

    clear_plane();
    for (int row = 0; row < PLANE_SIZE; row++) world_rows[row] = 0xFF;
    for (int row = 0; row < SCREEN_ROWS; row++) {
        for (int column = 0; column < PANEL_COLUMNS; column++) put_panel(column, row, LIT);
    }
    want_colours(SNAKE, snake_colours);
    want_colours(LETTERS, letter_colours);
    want_colours(WALLS, wall_colours[0]);
    want_colours(WORLD, world_colours[0]);
    take_colours();
    dimmed = 7;
    set_register(1, DISPLAY_ON);
}
