/* Short sounds. See sound.h. The melody is on the FM chip, with an echo on a second voice. Noise is on the PSG. */

#include "sound.h"

#include "chip.h"
#include "machine.h"
#include "music.h"

/* Notes: octave and semitone, and how many pictures they last. A rest is 0. */
#define N(octave, semitone) ((octave) * 12 + (semitone))
enum { C, CS, D, DS, E, F, FS, G, GS, A, AS, B };
#define END 0xFF

static const uint8_t bite[] = {N(5, E), 2, N(5, A), 5, END};
static const uint8_t open[] = {N(5, C), 4, N(5, E), 4, N(5, G), 4, N(6, C), 4, N(5, G), 4, N(6, C), 14, END};
static const uint8_t late[] = {N(4, FS), 6, N(4, F), 6, N(4, E), 6, N(4, DS), 16, END};
static const uint8_t hurry[] = {N(6, C), 2, END};
static const uint8_t crash[] = {N(4, C), 4, N(3, GS), 4, N(3, E), 5, N(3, C), 6, N(2, GS), 14, END};
static const uint8_t perfect[] = {N(5, G), 5, N(5, G), 5, N(5, G), 5, N(6, C), 10, N(5, B), 5, N(6, C), 5, N(6, E), 20, END};
static const uint8_t climb[] = {N(4, C), 3, N(4, E), 3, N(4, G), 3, N(4, B), 3, N(5, D), 3, N(5, G), 3, N(5, B), 3, N(6, D), 10, END};
static const uint8_t faster[] = {N(5, C), 3, N(5, D), 3, N(5, E), 3, N(5, FS), 3, N(5, GS), 3, N(5, AS), 10, END};
static const uint8_t pause[] = {N(5, E), 5, N(5, C), 5, N(5, E), 5, N(5, C), 10, END};
static const uint8_t start[] = {N(5, C), 5, N(5, G), 5, N(5, E), 5, N(6, C), 20, END};
static const uint8_t move[] = {N(5, G), 3, END};

/* How the noise fades: its kind, and then how quiet it is in each picture */
static const uint8_t crunch[] = {4, 3, 6, 10, 15, 4, 8, 12, END};
static const uint8_t bang[] = {6, 0, 0, 1, 1, 2, 3, 3, 4, 5, 5, 6, 7, 8, 8, 9, 10, 11, 12, 13, 14, END};
static const uint8_t rush[] = {5, 13, 12, 11, 10, 9, 9, 8, 8, 8, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13, 14, 14, END};

static const struct {
    const uint8_t *notes, *noise;
} sounds[SOUNDS] = {
    [SOUND_BITE] = {bite, crunch}, [SOUND_OPEN] = {open, 0},       [SOUND_LATE] = {late, 0},
    [SOUND_HURRY] = {hurry, 0},    [SOUND_CRASH] = {crash, bang},  [SOUND_PERFECT] = {perfect, 0},
    [SOUND_CLIMB] = {climb, rush}, [SOUND_FASTER] = {faster, 0},   [SOUND_PAUSE] = {pause, 0},
    [SOUND_START] = {start, 0},    [SOUND_MOVE] = {move, 0},
};

#define VOICES 2
#define ECHO 7 /* pictures behind */
static struct {
    const uint8_t *at;
    uint8_t left;
} voices[VOICES];
static const uint8_t *noise;
static volatile uint8_t wanted;

/* In the key of the music */
static void note(int voice, uint8_t value)
{
    if (value) fm_note(voice, value + key_of_music());
    else fm_off(voice);
}

bool noise_is_taken(void)
{
    return noise;
}

void play_sound(Sound sound)
{
    /* the clock only ticks when nothing else is to be heard */
    if (sound == SOUND_HURRY && (wanted || voices[0].at)) return;
    if (demo) return;
    wanted = sound;
}

void sound_tick(void)
{
    if (wanted) {
        for (int i = 0; i < VOICES; i++) {
            voices[i].at = sounds[wanted].notes;
            voices[i].left = i ? ECHO : 0;
        }
        noise = sounds[wanted].noise;
        psg_volume(3, 15);
        if (noise) psg_noise(*noise++);
        wanted = SOUND_NONE;
    }
    for (int i = 0; i < VOICES; i++) {
        if (voices[i].left) voices[i].left--;
        if (voices[i].left || !voices[i].at) continue;
        if (*voices[i].at == END) {
            note(i, 0);
            voices[i].at = 0;
            continue;
        }
        note(i, voices[i].at[0]);
        voices[i].left = voices[i].at[1];
        voices[i].at += 2;
    }
    if (noise) {
        psg_volume(3, *noise == END ? 15 : *noise);
        if (*noise++ == END) noise = 0;
    }
}

void start_sound(void)
{
    static const Instrument PLUCK = {
        {{0x02, 0x04, 0x01, 0x01}, {0x22, 0x28, 0x0C, 0x0C}, {0x1F, 0x1F, 0x1F, 0x1F}, {0x0E, 0x10, 0x0C, 0x0C}, {6, 6, 7, 7}, {0x3A, 0x3A, 0x2A, 0x2A}},
        4, 0};
    start_chips();
    for (int voice = 0; voice < VOICES; voice++) {
        fm_instrument(voice, &PLUCK, BOTH_EARS);
        if (voice) fm_volume(voice, &PLUCK, 18); /* the echo */
    }
}
