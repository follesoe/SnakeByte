/* Short sounds. They have two voices and the noise for themselves, and the music has the rest. See music.h. */

#ifndef SOUND_H
#define SOUND_H

#include <stdbool.h>

typedef enum {
    SOUND_NONE,
    SOUND_BITE,
    SOUND_OPEN,    /* the exit */
    SOUND_LATE,    /* three more apples */
    SOUND_HURRY,   /* the time is nearly up */
    SOUND_CRASH,
    SOUND_PERFECT, /* a maze without losing a life */
    SOUND_CLIMB,   /* to the next maze */
    SOUND_FASTER,  /* the next stage */
    SOUND_PAUSE,
    SOUND_START,
    SOUND_MOVE,    /* the cursor */
    SOUNDS
} Sound;

void start_sound(void);
void play_sound(Sound sound);
void sound_tick(void); /* called by the interrupt, once for every picture */
bool noise_is_taken(void);

#endif
