/* Made by tools/compose.js. Do not edit. */

#ifndef TUNE_H
#define TUNE_H

#include <stdint.h>

/* The voices are pairs: a note and how many sixteenths it lasts. A note counts semitones, 0 is a rest. */
typedef struct {
    const uint8_t *melody;
    const uint8_t *second; /* 0: chords instead */
    const uint8_t *bass;   /* 0: one of the basses below */
    const uint8_t *bars;   /* three bytes for each: the chord, the one from its middle on, and 16 times the bass and the drums */
    uint8_t count;
    uint8_t meter; /* sixteenths in a bar: 16 or 12 */
    uint8_t loud;  /* the second voice */
} Section;
#define CHORD_ROOT 15
#define CHORD_MINOR 16
#define CHORD_SILENT 32
#define CHORD_DIMINISHED 64
extern const Section sections[];

/* The notes are in another part of the cartridge. This gets two bytes from there. */
uint16_t notes_at(const uint8_t *at);

enum { BASS_HOLD, BASS_REST, BASS_ROOT, BASS_FIFTH, BASS_CREEP };
extern const uint8_t basses[][16];
enum { DRUM_NONE, DRUM_HAT, DRUM_OPEN_HAT, DRUM_KICK, DRUM_SNARE };
extern const uint8_t drums[][16];

typedef enum { SONG_NONE, SONG_TITLE, SONG_A, SONG_B, SONG_C, SONG_OVER, SONG_BEST, SONGS } Song;
typedef struct {
    uint8_t length, again; /* sections, and where it goes on after the last one */
    uint8_t key;           /* semitones above A minor. The songs for the game take that of the part of the castle instead */
    struct {
        uint8_t section;
        uint16_t sixteenth; /* in rounds of 18.5 microseconds */
    } order[6];
} Tune;
extern const Tune tunes[SONGS];

#define LOWEST_NOTE 24
#define PITCHES 84
extern const uint16_t pitches[PITCHES];

#endif
