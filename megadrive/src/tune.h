/* Made by tools/compose.js. Do not edit. */

#ifndef TUNE_H
#define TUNE_H

#include <stdint.h>

/* The voices are pairs: a note and how many sixteenths it lasts. A note counts semitones, 0 is a rest. */
typedef struct {
    const uint8_t *melody;
    const uint8_t *second; /* 0: the melody again, as an echo */
    const uint8_t *third;  /* 0: the chords, broken */
    const uint8_t *bass;
    const uint8_t *chords; /* one for each half of a bar: its root, and these */
    const uint8_t *drums;  /* for each sixteenth */
    uint8_t bars;
    uint8_t meter;   /* sixteenths in a bar: 16 or 12 */
    uint8_t players; /* who plays it */
} Section;
#define CHORD_ROOT 15
#define CHORD_MINOR 16
#define CHORD_STRUCK 32
#define CHORD_DIMINISHED 64
#define CHORD_NONE 128
enum { OF_THE_ZONE, EQUALS, CREEPING, CLIMBING, WILD, ORGANIST, TROUBADOUR, PROCESSION, MOURNERS };
enum { KICK = 1, SNARE = 2, HAT = 4, OPEN_HAT = 8 };
extern const Section sections[];

typedef enum { SONG_NONE, SONG_TITLE, SONG_SLITHER, SONG_KING, SONG_FUGUE, SONG_OVER, SONG_BEST, SONGS } Song;
typedef struct {
    uint8_t length, again; /* sections, and where it goes on after the last one */
    uint8_t key;           /* semitones above A minor. The songs for the game take that of the zone instead */
    struct {
        uint8_t section;
        uint32_t sixteenth; /* in microseconds */
    } order[6];
} Tune;
extern const Tune tunes[SONGS];

#endif
