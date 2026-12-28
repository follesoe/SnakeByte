/* Made by tools/draw-art.js. Do not edit. */

#ifndef ART_H
#define ART_H

#include <stdint.h>

#define PICTURES 38
/* There are two looks: the light one of the first Game Boy, and a dark one for consoles with colours. SIMPLE_LOOK is the
   dark one with fewer colours, for the Super Game Boy. */
enum { LIGHT_LOOK, DARK_LOOK, SIMPLE_LOOK, LOOKS };
/* The cells of the field, by the original character for them: (character - 160) / 2. Each row of 4 dots is a byte: the low bits, then the high bits */
extern const uint8_t cell_pictures[2][PICTURES][5];

#define FIRST_SHARED 128
#define SHARED_TILES 103
/* In the part of the cartridge with the pictures */
extern const uint8_t shared_tiles[LOOKS][SHARED_TILES][16];
#define TILE_HEAD 128
#define TILE_DAZED 130
#define TILE_TONGUE 132
#define TILE_SPARK 134
#define TILE_BODY 137
#define TILE_ARROW 138
#define TILE_DIGIT 139
#define TILE_WORD 150
#define TILE_GLASS 165
#define TILE_FLOORS 174
#define TILE_COUNTER 190
/* Five tiles for each row of the panel in which the game writes itself */
#define LIVE_SCORE 231
#define LIVE_BEST 236
#define LIVE_MAZE 241
#define LIVE_LIVES 246
#define LIVE_STAGE 251
/* The letters of TILE_WORD */
#define WORD_LETTERS "PAUSEGMOVRFTCD!"
/* The panel */
extern const uint8_t panel_map[18][5];
/* The castle in the panel, dark and lit */
extern const uint8_t castle_tiles[2][2][8 * 32];
/* The floor between two mazes */
extern const uint8_t slab_map[3][15];
/* Numbers for the panel, and an x */
extern const uint8_t number_dots[11][7];
/* Smaller ones, and H and I */
extern const uint8_t small_dots[12][5];
extern const uint8_t chevron_dots[7];

#define LETTERS 64
/* The letters from the space on, one bit for each dot */
extern const uint8_t letter_dots[LETTERS][8];
#define PAGE_TILES 13
#define PAGE_WALL_LEFT 0
#define PAGE_WALL_RIGHT 1
#define PAGE_TOP 2
#define PAGE_BOTTOM 3
#define PAGE_LEFT 4
#define PAGE_RIGHT 5
#define PAGE_TOP_LEFT 6
#define PAGE_TOP_RIGHT 7
#define PAGE_BOTTOM_LEFT 8
#define PAGE_BOTTOM_RIGHT 9
#define PAGE_LINE 10
#define PAGE_APPLE 11
#define PAGE_SNAKE 12
extern const uint8_t page_tiles[PAGE_TILES][16];

#define TITLE_TILES 256
#define TITLE_DARK 11
/* Also there */
extern const uint8_t title_tiles[TITLE_TILES][16];
extern const uint8_t title_map[18][20];

#define ROOMS 6
/* 8 bytes are left over in each column, so that none of them crosses a page */
extern const uint8_t rooms[ROOMS][15 * 128];

/* All of these are in the part of the cartridge with the colours. */
#define PALETTES 8
/* Eight palettes for each room, and then for the other pictures */
enum { SCENE_PAGE = ROOMS, SCENE_TITLE, SCENE_ENDING, SCENES };
extern const uint16_t scene_colours[SCENES][PALETTES * 4];
#define BLENDS 8
/* And what is between a room and the next one, on the way up */
extern const uint16_t room_blends[ROOMS - 1][BLENDS][PALETTES * 4];
/* And eight for the sprites, which are the same everywhere */
extern const uint16_t sprite_colours[PALETTES * 4];
#define OF_HEAD 0
#define OF_APPLE (1 | 0x10)
#define OF_WORDS (2 | 0x10)
#define OF_BODY (3 | 0x10)
#define OF_CLIMBER 4
#define OF_BATS (5 | 0x10)
#define OF_CRUMBS (6 | 0x10)
extern const uint8_t apple_tile[16];
/* Which of its first three palettes a room has at each tile of the field */
extern const uint8_t zone_maps[ROOMS][15][16];
extern const uint8_t panel_palettes[18][5];
/* Which tile, and which palette */
extern const uint8_t colour_title_map[18][20];
extern const uint8_t colour_title_palettes[18][20];
extern const uint8_t colour_title_tiles[256][16];
/* Which tile, and which palette */
extern const uint8_t colour_ending_map[32][20];
extern const uint8_t colour_ending_palettes[32][20];
#define CLIMB_STEPS 108
/* For each step of the snake, instead of its tile: the tile and its palette */
extern const uint8_t colour_steps[CLIMB_STEPS][2];
extern const uint8_t colour_ending_tiles[256][16];
#define ENDING_GOLD 7

/* In the part of the cartridge with the notes: the highest tower, a whole map high. Letters have the numbers of their
   characters. The other sprites are 2 x 2 tiles for the head on its way up, to the left, and with its eyes closed, a tongue
   for each way, and two pictures of a bat. */
#define TILE_CLIMBER 0
#define TILE_LICK 12
#define TILE_BAT 14
extern const uint8_t ending_tiles[256][16];
extern const uint8_t ending_map[32][20];
/* The way of the snake: a cell, which way it leaves that, with BEHIND if that is behind the tower, and the tile for it */
#define BEHIND 0x80
typedef struct {
    uint8_t x, y, way, tile;
} Step;
extern const Step climb_steps[CLIMB_STEPS];
#define ENDING_TITLE "CONGRATULATIONS"
#define ENDING_DONE_1 "YOU HAVE CLIMBED"
#define ENDING_DONE_2 "THE CASTLE"
#define ENDING_NEXT_1 "NEW APPLES HAVE"
#define ENDING_NEXT_2 "FALLEN AT THE GATE"
#define ENDING_PUSH "PUSH "
#define ENDING_START "START"
#define ENDING_STAGE "STAGE"

/* For the Super Game Boy: four palettes for each scene, and layouts with one of them for each tile of the screen. Four tiles
   are a byte. Those of the pages are for the Game Boy Color as well. */
enum { LAYOUT_PAGES = ROOMS, PAGE_STORY = ROOMS, PAGE_BUTTONS, PAGE_LIST, PAGE_RESULT, PAGE_RECORD, PAGE_MUSIC, LAYOUT_TITLE, LAYOUT_ENDING, LAYOUT_CLIMB = LAYOUT_ENDING + 15, LAYOUTS };
extern const uint16_t super_colours[SCENES][4 * 4];
extern const uint8_t layouts[LAYOUTS][90];
#define BORDER_TILES 64
/* The picture around the screen */
extern const uint8_t border_tiles[BORDER_TILES][32];
extern const uint16_t border_map[28 * 32];
extern const uint16_t border_colours[16];

#endif
