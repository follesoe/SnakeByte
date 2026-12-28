/* The Mega Drive: pad, clock and battery memory. The picture is in video.h. */

#ifndef MACHINE_H
#define MACHINE_H

#include <stdbool.h>
#include <stdint.h>

enum { PAD_UP = 1, PAD_DOWN = 2, PAD_LEFT = 4, PAD_RIGHT = 8, PAD_B = 16, PAD_C = 32, PAD_A = 64, PAD_START = 128 };

#define KEY_BACKSPACE 8 /* button B */

void start_machine(void);

/* Pictures since the console was turned on, and the same in microseconds, which start over every 71 minutes. */
extern volatile uint32_t frames;
extern volatile uint32_t now;
extern uint32_t frame_time; /* how long one takes */
uint32_t now_in_milliseconds(void);
/* From here on the rules set the pace. */
void start_clock(void);
/* Buttons that are held down right now. */
extern volatile uint8_t pad;
/* From here on a recording steers the snake, until it ends or a button is pressed: pairs of the steps to wait and the key,
   and 0 for the key at the end. */
extern bool demo;
void start_demo(const uint8_t *keys);
/* The picture in which START went down for the last time */
extern volatile uint32_t started_at;

/* The first `size` bytes of the battery memory. */
void battery_read(void *data, int size);
void battery_write(const void *data, int size);

#endif
