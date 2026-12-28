/*
 * The rules of Snake-Byte 2.41.
 *
 * A translation of Roland Jakobs' program, procedure by procedure. It knows nothing about the Mega Drive: the machine
 * it runs on provides the functions at the end of this file. That is how the tests can run it next to the original.
 */

#ifndef RULES_H
#define RULES_H

#include <stdbool.h>
#include <stdint.h>

#define WIDTH 30
#define HEIGHT 24
#define DOOR 16 /* the column of the way in and the way out */

/* Clockwork, in units of the original's counting loop */
#define PAUSE 30000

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
    int32_t head_x, head_y, tail_x, tail_y;
    int32_t apples;      /* of the ten */
    int32_t extra;       /* apples that came because time ran out */
    int32_t maze, stage, lives;
    int32_t growing;     /* steps for which the tail stays where it is */
    int32_t timer;       /* steps until more apples come */
    int32_t delay;       /* rounds of the counting loop after each step */
    int32_t first_delay; /* the same, at the start of a maze */
    int32_t score;
    uint32_t seed;
    uint8_t direction, tail_direction; /* 0 up, 1 left, 2 down, 3 right */
    bool all_eaten, maze_over, dead, game_over, flawless;
    uint8_t field[WIDTH + 2][HEIGHT + 2];
    uint8_t way[WIDTH + 2][HEIGHT + 2]; /* the direction in which the snake left a cell */
} Game;

extern Game game;

/* Sets the chance for all games that follow. The original takes the minute and second when it is started. */
void set_clock(int minutes, int seconds);

/* Plays from this maze until the last life is lost. A game begins with the first one, and a demo with any. */
void play(int first_maze);

/* --- Provided by the machine --- */

/* The next key that was typed, or 0. */
int next_key(void);
/* Nothing to do until a key arrives. */
void idle(void);
/* The original's counting loop, which sets the pace of the game. */
void count_to(int rounds);
/* Work that took the original a noticeable time, in microseconds. */
void work(uint32_t microseconds);

void clear_screen(void);
void draw(int picture, int x, int y);
/* The time bar beside the field: y counts from the top, as in the field. */
void draw_bar(int picture, int y);
void show_panel(void);
void show_score(void);

#endif
