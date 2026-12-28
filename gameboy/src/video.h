/* What the Game Boy can show. The quick parts are in video.s. */

#ifndef VIDEO_H
#define VIDEO_H

#include <stdbool.h>
#include <stdint.h>

/* The same cartridge is for the first Game Boy, the Game Boy Color, and the Super Game Boy, which puts it on a television.
   This says which one it is in. */
enum { GAME_BOY, GAME_BOY_COLOR, SUPER_GAME_BOY, SUPER_GAME_BOY_2 };
__sfr __at(0xFF93) console;
#define in_colour (console == GAME_BOY_COLOR)
#define on_television (console >= SUPER_GAME_BOY)
#define in_the_dark (console != GAME_BOY) /* the look of the mazes */

/* --- Pictures one after the other --- */

typedef struct {
    uint8_t scroll_y, scroll_x;
    uint8_t shades;         /* the background's: 2 bits for each of four, from the darkest down to the lightest */
    uint8_t sprite_shades;
    uint8_t word_shades;    /* of sprites with OTHER_SHADES */
} Screen;
extern Screen screen;       /* for the next picture */

#define NORMAL_SHADES 0xE4
#define WHITE 0x00

/* What has been drawn is complete. Waits until it is on the screen. */
void next_frame(void);
/* So that a new picture can be put together. A Game Boy Color would be white without its screen, so there it is on all the
   time, and all its colours are black. */
void screen_off(void);
/* The first picture after that. control has the bits of LCDC. */
void screen_on(uint8_t control);

#define SCREEN_ON 0x80
#define PANEL_ON 0x60       /* the window, with the second map */
#define FIRST_BLOCKS 0x10   /* tiles 0 to 127 are in the first block of memory, or else in the last */
#define SPRITES_ON 0x02
#define TILES_ON 0x01

#define MAP ((uint8_t *)0x9800)
#define PANEL_MAP ((uint8_t *)0x9C00)
#define TILES ((uint8_t *)0x8000)

/* --- Lines --- */

/* The control register for the next picture, and up to three lines at which it changes: control, line, control, line...
   Each line is the one before the change, and the last is 255. */
extern uint8_t next_splits[8];
void split_lines(void);
/* Every line can be somewhere else: wave[y] is for the line after y. */
extern uint8_t wave[144];
void wave_lines(void);

/* --- Sprites --- */

/* The first Game Boy has two sets of shades for them, and the Game Boy Color eight palettes: OF_HEAD and so on, in art.h.
   Each console takes what it knows from the flags. */

typedef struct {
    uint8_t y, x, tile, flags;
} Sprite;
extern Sprite sprites[40];
#define FLIP_X 0x20
#define FLIP_Y 0x40
#define OTHER_SHADES 0x10
#define OTHER_HALF 0x08     /* only on a Game Boy Color: the tile is in the other half of the video memory */

/* Those of the next picture are added one by one, from the upper left corner of the screen. */
void add_sprite(uint8_t x, uint8_t y, uint8_t tile, uint8_t flags);
/* All of them have been added. */
void end_sprites(void);

/* --- The field: 30 x 24 cells of 4 x 5 dots, drawn in ordinary memory first --- */

__sfr __at(0xFF8E) queued;   /* bytes that wait to be copied */
#define QUEUE_SIZE 252
#define CELL_SIZE 20         /* what a cell takes up there */
#define LINE_SIZE 60

extern uint8_t ring;
extern uint8_t easel_line;
extern const uint8_t *room;  /* what is behind the maze */
void clear_easel(void);
void clear_cell(uint8_t column); /* at easel_line */
void paint(const uint8_t *picture, uint8_t column);
void send_cell(uint8_t column);
void send_line(uint8_t line);

/* Where it is drawn. There is room for 4096 bytes of anything while there is no maze. */
#define EASEL ((uint8_t *)0xD000)

/* --- Memory --- */

/* While a picture is shown */
void poke(uint8_t *to, uint8_t value);
extern uint8_t blit_count;
void blit(uint8_t *to, const uint8_t *from); /* blit_count pairs of bytes */

/* More of it, best while the screen is off, and from a part of the cartridge that is not always there */
#define NOTE_BANK 3     /* the notes, and the ending on the first Game Boy */
#define PICTURE_BANK 4
#define COLOUR_BANK 5
#define SUPER_BANK 6    /* for the Super Game Boy, and the layouts of the pages */
void copy_far(uint8_t bank, uint8_t *to, const void *from, uint16_t size);
#define copy(to, from, size) copy_far(1, to, from, size)
void copy_letters(uint8_t *to, const uint8_t *from, uint16_t size);

uint8_t read_pad(void);
void wake_up(void);

#endif
