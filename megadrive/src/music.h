/*
 * The band: a bass, a melody, a second voice and drums on the FM chip, and a hi-hat on the PSG. That one also breaks the
 * chords, or plays the third voice of a fugue.
 */

#ifndef MUSIC_H
#define MUSIC_H

#include "tune.h"

#include <stdbool.h>
#include <stdint.h>

extern Song song_of_the_game;    /* SONG_KING, SONG_FUGUE, SONG_SLITHER or SONG_NONE */
void play_song(Song song);       /* from its beginning, or if it is resting, from the beginning of the same part */
void rest_music(void);           /* until the next play_song */
void pause_music(bool on);       /* and then on from the same place */
void dress_music(int zone);      /* the key and the instruments for a part of the castle */
void hurry_music(int stage, bool in_a_hurry);

int key_of_music(void);          /* how many semitones higher than written, for the effects to be in tune with it */
void music_tick(uint32_t microseconds); /* called by the interrupt, once for every picture */

#endif
