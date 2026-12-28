/* Made by tools/draw-art.js. Do not edit. */

#ifndef ART_H
#define ART_H

#include <stdint.h>

typedef uint32_t Tile[8];

/* Where each group of tiles is in the video memory */
enum {
    TILE_BLANK = 0,
    TILE_WALL = 1,
    TILE_SHADOW = 129,
    TILE_POST = 137,
    TILE_SHAFT = 138,
    TILE_BODY = 140,
    TILE_TAIL_LIVE = 156,
    TILE_TAIL = 159,
    TILE_HEAD = 163,
    TILE_TONGUE = 195,
    TILE_APPLE = 197,
    TILE_SMALL_APPLE = 201,
    TILE_HEAD_SHADE = 202,
    TILE_APPLE_SHADE = 210,
    TILE_BEAM = 214,
    TILE_CRUMB = 230,
    TILE_ARROW = 234,
    TILE_WHITE = 238,
    TILE_GOLD = 302,
    TILE_FREE = 366,
    TILE_BIG = 430,
    TILE_TALL = 534,
    TILE_PANEL = 554,
    TILE_TUBE = 566,
    TILE_TOWER = 593,
    TILE_ICON_APPLE = 642,
    TILE_ICON_EATEN = 643,
    TILE_ICON_BIG_APPLE = 644,
    TILE_ICON_SNAKE = 648,
    TILE_LAMP = 652,
    TILE_WORLD = 662,
    WORLD_SLOTS = 673,
    TILES = 662
};
extern const Tile tiles[TILES];

/* The snake: by the side it comes in, the side it leaves, and how far the pattern has moved */
extern const Tile body_frames[8][16];
/* Its end: by the sides, and by where the tip is, from -7 pixels before the cell */
#define FIRST_TIP (-7)
#define TIPS 16
extern const Tile tail_frames[16][TIPS];

/* The world outside: tiles, how fast each row drifts, and the colour of the sky behind it */
#define WORLD_ROWS 232
#define WORLD_COLUMNS 64
extern const uint16_t world[WORLD_ROWS][WORLD_COLUMNS];
/* Its tiles, which come and go: which ones a row needs, and where each of them goes, counted from TILE_WORLD */
#define WORLD_REACH 32
extern const Tile world_tiles[2412];
extern const uint16_t world_slots[2412];
extern const uint16_t row_tiles[3962];
extern const uint16_t row_starts[WORLD_ROWS + 1];
extern const uint8_t world_speed[WORLD_ROWS + 1];
extern const uint16_t world_sky[WORLD_ROWS + 1];
extern const uint16_t title_sky[29];

/* The castle in the panel: with none, one or both of the floors of a tile lit */
extern const uint16_t tower_map[3][15][4];

/* The ending: the highest tower, whose tiles take the place of the walls, bats with two pictures each, and the way of the
   snake: cells of the plane, how it goes through each, and whether that is behind the tower */
#define ENDING_TILES 88
extern const Tile ending_tiles[ENDING_TILES];
#define TILE_ENDING 1
#define TILE_BAT 85
#define ENDING_ROWS 52
#define ENDING_LEFT 14
#define ENDING_COLUMNS 10
extern const uint16_t ending_map[ENDING_ROWS][ENDING_COLUMNS];
enum { IN_FRONT, HALF_BEHIND, BEHIND };
typedef struct {
    uint8_t x, y, way, place;
} Step;
#define CLIMB_STEPS 191
extern const Step climb_steps[CLIMB_STEPS];

/* Colours */
#define ZONES 6
extern const uint16_t wall_colours[ZONES][16];
extern const uint16_t world_colours[ZONES][16];
extern const uint16_t daylight_colours[16];
extern const uint16_t snake_colours[16];
extern const uint16_t letter_colours[16];
extern const uint16_t ending_colours[16];

#endif
