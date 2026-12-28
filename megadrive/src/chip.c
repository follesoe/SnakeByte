/* The sound chips. See chip.h. */

#include "chip.h"

#define FM ((volatile uint8_t *)0xA04000)
#define PSG (*(volatile uint8_t *)0xC00011)

/* The first three voices and the last three are behind different doors. */
static void fm(int voice, uint8_t number, uint8_t value)
{
    volatile uint8_t *door = FM + (voice & 4 ? 2 : 0);
    while (FM[0] & 0x80) {
    }
    door[0] = number;
    __asm__ volatile("nop\n\tnop\n\tnop\n\tnop");
    door[1] = value;
}

void fm_volume(int voice, const Instrument *instrument, int quieter)
{
    for (int operator = 2; operator < 4; operator++) {
        int value = instrument->registers[1][operator] + quieter;
        fm(voice, 0x40 + operator * 4 + (voice & 3), value > 127 ? 127 : value);
    }
}

void fm_instrument(int voice, const Instrument *instrument, int ears)
{
    fm_off(voice);
    for (int i = 0; i < 6; i++) {
        for (int operator = 0; operator < 4; operator++) {
            fm(voice, 0x30 + i * 16 + operator * 4 + (voice & 3), instrument->registers[i][operator]);
        }
    }
    fm(voice, 0xB0 + (voice & 3), instrument->feedback << 3 | 4);
    fm(voice, 0xB4 + (voice & 3), ears | instrument->vibrato);
}

void fm_pitch(int voice, int note)
{
    static const uint16_t PITCH[12] = {644, 682, 723, 766, 811, 859, 910, 965, 1022, 1083, 1147, 1215};
    uint16_t octave = (uint16_t)note / 12;
    uint16_t pitch = PITCH[note - octave * 12] | octave << 11;
    fm(voice, 0xA4 + (voice & 3), pitch >> 8);
    fm(voice, 0xA0 + (voice & 3), pitch);
}

void fm_off(int voice)
{
    fm(0, 0x28, voice);
}

void fm_note(int voice, int note)
{
    fm_off(voice);
    fm_pitch(voice, note);
    fm(0, 0x28, 0xF0 | voice);
}

void psg_note(int voice, int note)
{
    /* octave 3 */
    static const uint16_t PERIOD[12] = {855, 807, 762, 719, 679, 641, 605, 571, 539, 508, 480, 453};
    uint16_t octave = (uint16_t)note / 12;
    uint16_t period = (PERIOD[note - octave * 12] * 2 >> (octave - 3)) + 1;
    period >>= 1;
    PSG = 0x80 | voice << 5 | (period & 15);
    PSG = period >> 4;
}

void psg_volume(int voice, int quieter)
{
    PSG = 0x90 | voice << 5 | (quieter > 15 ? 15 : quieter);
}

void psg_noise(int kind)
{
    PSG = 0xE0 | kind;
}

void start_chips(void)
{
    static const Instrument SILENCE = {.registers = {{0}, {127, 127, 127, 127}}};
    fm(0, 0x22, 0x09); /* the speed of the vibrato: 5.6 times a second */
    fm(0, 0x27, 0);
    fm(0, 0x2B, 0);
    for (int voice = FM1; voice <= FM6; voice++) {
        if (voice != 3) fm_instrument(voice, &SILENCE, BOTH_EARS);
    }
    for (int voice = 0; voice < 4; voice++) psg_volume(voice, 15);
}
