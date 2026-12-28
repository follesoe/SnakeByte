/*
 * The rules of Snake-Byte 2.41.
 *
 * A translation of Roland Jakobs' program, procedure by procedure. The same as in the Mega Drive version, but with numbers
 * of 8 and 16 bits wherever they fit. It knows nothing about the Game Boy: the machine it runs on provides the functions at
 * the end of this file. That is how the tests can run it next to the original.
 */

#ifndef RULES_H
#define RULES_H

#include <stdbool.h>
#include <stdint.h>

#define WIDTH 30
#define HEIGHT 24
#define DOOR 16 /* the column of the way in and the way out */

/*
 * Clockwork, in rounds of the original's counting loop. One took the 8086 18.5 microseconds, so a picture of the Game Boy
 * lasts 905 rounds, to within 0.002 %.
 */
#define PAUSE 30000
#define ROUNDS(microseconds) ((uint16_t)((microseconds) * 2UL / 37))

/* The characters the game listens to */
enum {
    KEY_UP = 'i',
    KEY_LEFT = 'j',
    KEY_DOWN = 'm',
    KEY_RIGHT = 'k',
    KEY_TURN_LEFT = '1',
    KEY_TURN_RIGHT = '3',
    KEY_PAUSE = 13,
    KEY_END_GAME = 5,    /* Ctrl+E */
    KEY_NEXT_STAGE = 9,  /* Ctrl+I */
    KEY_NEXT_MAZE = 17,  /* Ctrl+Q */
};

/* What is in a cell */
enum { DEADLY, APPLE, EMPTY, EXIT };

/* The drawings, by their character in SNAKE.CHR */
enum {
    PICTURE_EMPTY = 160,
    PICTURE_APPLE = 162,
    PICTURE_BRICK = 166,
    PICTURE_HEAD = 188,
    PICTURE_TAIL = 196,
    PICTURE_BODY = 204,
    PICTURE_BAR_FULL = 238,
    PICTURE_BAR_EMPTY = 254,
};

typedef struct {
    uint8_t head_x, head_y, tail_x, tail_y;
    uint8_t apples;      /* of the ten */
    int16_t extra;       /* apples that came because time ran out */
    uint8_t maze, stage;
    int16_t lives;
    int16_t growing;     /* steps for which the tail stays where it is */
    int16_t timer;       /* steps until more apples come */
    int16_t delay;       /* rounds of the counting loop after each step */
    int16_t first_delay; /* the same, at the start of a maze */
    int32_t score;
    uint32_t seed;       /* 17 bits */
    uint8_t direction, tail_direction; /* 0 up, 1 left, 2 down, 3 right */
    bool all_eaten, maze_over, dead, game_over, flawless;
    uint8_t field[WIDTH + 2][HEIGHT + 2];
    uint8_t way[WIDTH + 2][HEIGHT + 2]; /* the direction in which the snake left a cell */
} Game;

extern Game game;

/* Sets the chance for all games that follow. The original takes the minute and second when it is started. */
void set_clock(uint8_t minutes, uint8_t seconds);

/* Plays from the first maze until the last life is lost. */
void play(uint8_t first_maze);

/* --- Provided by the machine --- */

/* The next key that was typed, or 0. */
uint8_t next_key(void);
/* Nothing to do until a key arrives. */
void idle(void);
/* The original's counting loop, which sets the pace of the game. */
void count_to(uint16_t rounds);
/* Other work that took the original a noticeable time, in the same rounds. */
void work(uint16_t rounds);

void clear_screen(void);
void draw(uint8_t picture, uint8_t x, uint8_t y);
/* The time bar beside the field: y counts from the top, as in the field. */
void draw_bar(uint8_t picture, uint8_t y);
void show_panel(void);
void show_score(void);

#endif
