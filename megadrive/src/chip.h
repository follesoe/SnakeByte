/*
 * The two sound chips. The YM2612 has six voices of four operators each, the PSG has three plain tones and noise.
 * Only the interrupt at the end of a picture may use them.
 *
 * Notes count semitones: 57 is A4, 440 Hz.
 */

#ifndef CHIP_H
#define CHIP_H

#include <stdint.h>

/* The voices of the YM2612, by the numbers it has for them */
enum { FM1, FM2, FM3, FM4 = 4, FM5, FM6 };

/*
 * All instruments are two pairs: the first operator of each bends the second, which is the one that is heard.
 * For each register the four operators are in the order of the chip: 1, 3, 2, 4.
 */
typedef struct {
    uint8_t registers[6][4]; /* detune and multiple, how quiet, attack, decay, second decay, where it changes and release */
    uint8_t feedback;        /* 0 to 7: how rough */
    uint8_t vibrato;         /* 0 to 7 */
} Instrument;

enum { LEFT_EAR = 0x80, RIGHT_EAR = 0x40, BOTH_EARS = 0xC0 };
void fm_instrument(int voice, const Instrument *instrument, int ears);
void fm_volume(int voice, const Instrument *instrument, int quieter); /* in steps of 0.75 dB */
void fm_pitch(int voice, int note);
void fm_off(int voice);
void fm_note(int voice, int note);

void psg_note(int voice, int note);
void psg_volume(int voice, int quieter); /* 0 to 15, in steps of 2 dB. 15 is silent, and voice 3 is the noise */
void psg_noise(int kind);                /* 4 to 6: from high to low */

void start_chips(void);

#endif
