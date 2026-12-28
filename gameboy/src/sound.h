/* Music and effects. The Game Boy has four voices: two with square waves, one that plays a drawn wave, and noise. */

#ifndef SOUND_H
#define SOUND_H

#include <stdbool.h>
#include <stdint.h>
#include "tune.h"

/* The music for the game: type A, B or C, or none */
enum { TYPE_A, TYPE_B, TYPE_C, TYPE_OFF, TYPES };
extern uint8_t music_type;
/* Stands for the one that was chosen */
#define SONG_GAME SONGS

void start_sound(void);
void play_song(uint8_t song);
void pause_music(bool pause);
/* Silent until it is called with false. The song goes on where it was. */
void rest_music(bool rest);
/* Every part of the castle has its own key and its own voices. */
void dress_music(uint8_t zone);
/* A little faster with every stage, and a lot faster when the time is nearly up */
void hurry_music(uint8_t stage, bool hurry);

typedef enum {
    SOUND_NONE,
    SOUND_BITE,
    SOUND_OPEN,
    SOUND_LATE,
    SOUND_HURRY,
    SOUND_CRASH,
    SOUND_PERFECT,
    SOUND_CLIMB,
    SOUND_FASTER,
    SOUND_PAUSE,
    SOUND_START,
    SOUND_MOVE,
    SOUNDS
} Sound;
void play_sound(uint8_t sound);

/* Called at the end of every picture */
void sound_tick(void);

#endif
