/*
 * The video chip: two planes that scroll on their own, a window in front that stands still, sprites, and a sky.
 *
 * Everything is put together in memory first. next_frame() shows it all at once, while the beam goes back up.
 */

#ifndef VIDEO_H
#define VIDEO_H

#include <stdbool.h>
#include <stdint.h>

#define SCREEN_COLUMNS 40
#define SCREEN_ROWS 28
#define PLANE_SIZE 64 /* tiles, in both directions */
#define PANEL_COLUMNS 10
#define PANEL_COLUMN (SCREEN_COLUMNS - PANEL_COLUMNS)

/* A tile on a plane, or in a sprite: its number and these */
#define FLIP_H 0x0800
#define FLIP_V 0x1000
#define PALETTE(n) ((n) << 13)
#define LIT 0x8000 /* in front, and not in the shade. Where nothing is lit, the chip halves the light */

enum { WALLS, WORLD, SNAKE, LETTERS }; /* the palettes */

void start_video(void);

/* Plane A, for what is played. Rows and columns go around. */
void put_tile(int column, int row, uint16_t tile);
uint16_t tile_at(int column, int row);
uint16_t *change_row(int row); /* to write a row of tiles directly */
void clear_plane(void);
void write_text(int column, int row, uint16_t font, const char *text);
extern int scroll_x, scroll_y;

/* Tiles that change all the time. They are copied while the beam goes back up. */
void change_tiles(int first, const void *from, int count);

/* Plane B, for the world outside. `y` is the pixel of the world at the top of the screen. */
void show_world(int y);
bool world_is_here(void); /* all of it that is on the screen */
#define WORLD_BOTTOM ((232 - SCREEN_ROWS) * 8)

/* The window, for the panel on the right */
void show_window(bool on);
void put_panel(int column, int row, uint16_t tile);

/* Sprites, from the front to the back. Sizes are in tiles. */
void add_sprite(int x, int y, int width, int height, uint16_t tile);

/* Colours change step by step into the ones that are wanted */
void want_colours(int palette, const uint16_t *colours);
void take_colours(void); /* at once */
extern int dimmed;       /* 0 to 7: black. Below 0: brighter */
extern const uint16_t *sky; /* a colour for every row, or 0 for the one that belongs to the world */

void next_frame(void);
extern uint32_t pictures; /* how many times that was. With `frames` it tells whether the console keeps up */
void flush_video(void); /* called by the interrupt */

#endif
