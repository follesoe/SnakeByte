/* The Game Boy: buttons, clock and battery memory. */

#ifndef MACHINE_H
#define MACHINE_H

#include <stdbool.h>
#include <stdint.h>

/* One picture, 154 lines of 456 clocks at 4.194304 MHz, in rounds of the original's counting loop: 905.01 */
#define FRAME 905
/* The first Super Game Boy has the clock of its host, 4.295454 MHz. */
#define FAST_FRAME 884
/* The same clock for texts and pauses that have nothing to do with the original */
#define SECOND 54054UL
#define PICTURES_A_SECOND 60

enum {
    PAD_RIGHT = 1,
    PAD_LEFT = 2,
    PAD_UP = 4,
    PAD_DOWN = 8,
    PAD_A = 16,
    PAD_B = 32,
    PAD_SELECT = 64,
    PAD_START = 128,
};

#define KEY_ERASE 8 /* SELECT + B, for writing a name */

extern volatile uint16_t frames;   /* pictures since the Game Boy was turned on */
extern volatile uint8_t pad;       /* the buttons that are held down */
extern volatile uint16_t started_at; /* the picture in which START was pressed last */
extern uint32_t began, due;        /* of the step that is going on */

uint32_t clock(void); /* in rounds */
void start_clock(void);

/* Plays by itself: keys are pairs, of the steps since the last key and the key. After a 0 for the key it is game over.
   So it is when somebody presses a button. That can be read as usual afterwards. */
extern bool demo;
void start_demo(const uint8_t *keys);

void battery_read(void *data, uint8_t size);
void battery_write(const void *data, uint8_t size);

#endif
