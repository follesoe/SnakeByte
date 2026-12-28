/* The music. See music.h, and tools/compose.js for the notes. */

#include "music.h"

#include "chip.h"
#include "sound.h"

#define NO_VIBRATO 0

static const Instrument BASS = {
    {{0x01, 0x02, 0x01, 0x01}, {0x1C, 0x26, 0x13, 0x17}, {0x1F, 0x1F, 0x1F, 0x1F}, {0x0D, 0x0F, 0x08, 0x08}, {4, 4, 4, 4}, {0x3C, 0x3C, 0x2C, 0x2C}},
    4, NO_VIBRATO};
static const Instrument ORGAN = { /* it stays as loud as it begins, for as long as somebody holds the key */
    {{0x02, 0x04, 0x01, 0x02}, {0x26, 0x2A, 0x15, 0x1A}, {0x1F, 0x1F, 0x1C, 0x1C}, {0, 0, 0, 0}, {0, 0, 0, 0}, {0x0A, 0x0A, 0x0A, 0x0A}},
    2, 1};
static const Instrument HARPSICHORD = { /* two strings for each key, the second one an octave higher */
    {{0x01, 0x03, 0x01, 0x02}, {0x13, 0x1A, 0x0C, 0x17}, {0x1F, 0x1F, 0x1F, 0x1F}, {0x0B, 0x0D, 0x0A, 0x0C}, {5, 5, 6, 7}, {0x2A, 0x2A, 0x49, 0x49}},
    6, NO_VIBRATO};
static const Instrument CHOIR = { /* takes a breath first */
    {{0x01, 0x32, 0x11, 0x51}, {0x28, 0x30, 0x13, 0x15}, {0x10, 0x10, 0x10, 0x0F}, {0x04, 0x04, 0x04, 0x04}, {0, 0, 0, 0}, {0x17, 0x17, 0x17, 0x17}},
    2, 3};
static const Instrument BELL = {
    {{0x07, 0x01, 0x02, 0x01}, {0x2A, 0x2A, 0x1C, 0x10}, {0x1F, 0x1F, 0x1F, 0x1F}, {0x0F, 0x0B, 0x0B, 0x0A}, {5, 4, 5, 4}, {0x37, 0x37, 0x27, 0x27}},
    1, NO_VIBRATO};
static const Instrument BRASS = {
    {{0x01, 0x31, 0x01, 0x51}, {0x1C, 0x20, 0x11, 0x12}, {0x12, 0x11, 0x18, 0x18}, {0x07, 0x07, 0x05, 0x05}, {1, 1, 1, 1}, {0x2A, 0x2A, 0x1A, 0x1A}},
    5, 2};
static const Instrument REED = { /* twice the pitch bends the plain one: that leaves the odd overtones */
    {{0x02, 0x32, 0x01, 0x51}, {0x1E, 0x22, 0x12, 0x13}, {0x1F, 0x1F, 0x1F, 0x1F}, {0x07, 0x07, 0x06, 0x06}, {2, 2, 2, 2}, {0x2A, 0x2A, 0x1A, 0x1A}},
    3, 3};
static const Instrument BASSOON = { /* three times the pitch bends the plain one, and it lets go early */
    {{0x03, 0x33, 0x01, 0x51}, {0x20, 0x24, 0x10, 0x12}, {0x1F, 0x1F, 0x1C, 0x1C}, {0x0A, 0x0A, 0x0B, 0x0B}, {3, 3, 9, 9}, {0x3A, 0x3A, 0x3B, 0x3B}},
    4, NO_VIBRATO};
static const Instrument STRINGS = { /* plucked */
    {{0x01, 0x32, 0x01, 0x51}, {0x18, 0x22, 0x0E, 0x10}, {0x1F, 0x1F, 0x1F, 0x1F}, {0x10, 0x12, 0x0E, 0x0F}, {8, 8, 10, 10}, {0x4C, 0x4C, 0x4C, 0x4C}},
    5, NO_VIBRATO};
static const Instrument DRUM = {
    {{0x01, 0x01, 0x01, 0x01}, {0x14, 0x7F, 0x02, 0x7F}, {0x1F, 0x1F, 0x1F, 0x1F}, {0x18, 0x1F, 0x11, 0x1F}, {18, 31, 17, 31}, {0xFF, 0xFF, 0x3F, 0xFF}},
    0, NO_VIBRATO};

/* Each part of the castle has its own key and its own players. */
typedef struct {
    int8_t key;
    const Instrument *melody, *second;
    uint8_t drums; /* the ones that are used */
} Dress;
#define ALL_DRUMS (KICK | SNARE | HAT | OPEN_HAT)
static const Dress DRESSES[] = {
    {0, &HARPSICHORD, &CHOIR, KICK | HAT | OPEN_HAT}, /* the gate */
    {2, &ORGAN, &HARPSICHORD, ALL_DRUMS},             /* the hall */
    {3, &BRASS, &ORGAN, ALL_DRUMS},                   /* the chapel */
    {-2, &HARPSICHORD, &BELL, KICK | HAT},            /* the library */
    {0, &BELL, &HARPSICHORD, ALL_DRUMS},              /* the clock */
    {4, &BRASS, &CHOIR, ALL_DRUMS},                   /* the roof */
};
/* Some parts of a song bring their own players. In a fugue it is those of the zone, but nobody is more important. */
static const struct {
    const Instrument *melody, *second;
    uint8_t quieter[2];
    uint8_t chord_quieter;
} GUESTS[] = {
    [CREEPING] = {&BASSOON, &STRINGS, {9, 9}, 12},
    [CLIMBING] = {&STRINGS, &BASSOON, {3, 7}, 9},
    [WILD] = {&BRASS, &REED, {0, 3}, 6},
    [ORGANIST] = {&ORGAN, &ORGAN, {0, 2}, 15},
    [TROUBADOUR] = {&REED, &STRINGS, {2, 2}, 9},
    [PROCESSION] = {&BRASS, &ORGAN, {0, 2}, 8},
    [MOURNERS] = {&BASSOON, &CHOIR, {0, 6}, 15},
};

/* --- What the game asks for. Everything else belongs to the interrupt. --- */

static volatile Song wanted;
static volatile uint8_t wanted_dress;
static volatile bool resting, paused;
static volatile uint8_t speed = 32; /* 32nds of the time that is written */
Song song_of_the_game = SONG_KING;

void play_song(Song song)
{
    wanted = song;
    resting = false;
}

void rest_music(void)
{
    resting = true;
}

void pause_music(bool on)
{
    paused = on;
}

void dress_music(int zone)
{
    wanted_dress = zone;
}

void hurry_music(int stage, bool in_a_hurry)
{
    int slower = 33 - stage;
    speed = in_a_hurry ? slower - 6 : slower;
}

/* --- The band --- */

enum { MELODY, SECOND, THE_BASS, THIRD, PLAYERS }; /* the third one plays on the other chip */
static const uint8_t VOICES[] = {FM4, FM5, FM3};
static struct {
    const uint8_t *at;
    uint8_t left; /* sixteenths until the next note */
} players[PLAYERS];

#define ECHO 3      /* sixteenths behind the melody */
#define ECHO_QUIETER 12
#define SECOND_QUIETER 4

static Song song;
static uint8_t place; /* in the order of the song */
static const Section *section;
static uint8_t bar, sixteenth;
static int32_t until_next;
static const Dress *dress;
static int8_t key;
static const Instrument *playing[2]; /* the melody and the second voice */
static uint8_t quieter[2];
static bool silent;

static void begin_section(void)
{
    section = &sections[tunes[song].order[place].section];
    bar = sixteenth = 0;
    players[MELODY].at = section->melody;
    players[SECOND].at = section->second ? section->second : section->melody;
    players[THE_BASS].at = section->bass;
    players[THIRD].at = section->third;
    for (int i = 0; i < PLAYERS; i++) players[i].left = 0;
    if (!section->second) players[SECOND].left = ECHO + 1;
}

static bool in_a_game(void)
{
    return song == SONG_SLITHER || song == SONG_KING || song == SONG_FUGUE;
}

/* The key and the instruments for the next bar */
static void put_on(void)
{
    dress = &DRESSES[wanted_dress];
    key = in_a_game() ? dress->key : tunes[song].key;
    int guests = section->players > EQUALS ? section->players : 0;
    const Instrument *melody = guests ? GUESTS[guests].melody : dress->melody;
    const Instrument *second = guests ? GUESTS[guests].second : dress->second;
    int first = guests ? GUESTS[guests].quieter[0] : 0;
    int other = section->second ? SECOND_QUIETER : ECHO_QUIETER;
    if (section->players == EQUALS) other = 0;
    if (guests) other = GUESTS[guests].quieter[1];
    if (playing[0] != melody || quieter[0] != first) {
        fm_instrument(FM4, playing[0] = melody, BOTH_EARS);
        fm_volume(FM4, melody, quieter[0] = first);
    }
    if (playing[1] != second || quieter[1] != other) {
        fm_instrument(FM5, playing[1] = second, RIGHT_EAR);
        fm_volume(FM5, second, quieter[1] = other);
    }
}

int key_of_music(void)
{
    return song ? key : 0;
}

/* --- Drums --- */

/* The drum falls: a few semitones with every picture */
static const uint8_t KICK_FALLS[] = {48, 40, 34, 30, 27, 25, 24, 0};
static const uint8_t SNARE_FALLS[] = {58, 54, 51, 49, 48, 0};
static const uint8_t *falling;

/* How the noise fades: its kind, and then how quiet it is in each picture */
static const uint8_t SNARE_NOISE[] = {5, 3, 4, 5, 7, 8, 9, 11, 12, 13, 14, 15, 0};
static const uint8_t HAT_NOISE[] = {4, 9, 11, 14, 15, 0};
static const uint8_t OPEN_NOISE[] = {4, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 14, 15, 0};
static const uint8_t *hiss;

static void hit(uint8_t drums)
{
    if (drums & (KICK | SNARE)) {
        falling = drums & SNARE ? SNARE_FALLS : KICK_FALLS;
        fm_note(FM6, *falling++);
    }
    const uint8_t *noise = drums & SNARE ? SNARE_NOISE : drums & OPEN_HAT ? OPEN_NOISE : drums & HAT ? HAT_NOISE : 0;
    if (noise && !noise_is_taken()) {
        hiss = noise + 1;
        psg_noise(*noise);
    }
}

static void fade_drums(void)
{
    if (falling && *falling) fm_pitch(FM6, *falling++);
    if (!hiss) return;
    if (noise_is_taken()) hiss = 0; /* an effect needs it more */
    else {
        psg_volume(3, *hiss++);
        if (!*hiss) hiss = 0;
    }
}

/* --- Two plain tones: broken chords and their echo, strokes between the beats, or a third voice --- */

#define CHORD_OCTAVE 48
#define CHORD_QUIET 8
#define CHORD_ECHO 2
#define THIRD_QUIET 4
#define NOT_HEARD 30
static const uint8_t STEPS[16] = {0, 1, 2, 3, 2, 1, 2, 3, 0, 1, 2, 3, 2, 3, 2, 1};
static const uint8_t STEPS_OF_SIX[12] = {0, 1, 2, 3, 2, 1, 0, 1, 2, 3, 2, 1};
static uint8_t recent[CHORD_ECHO + 1]; /* the last notes */
static uint8_t loudness[2];            /* of both tones, the wrong way around as for the chip */

static uint8_t chord_now(void)
{
    return section->chords[bar * 2 + (sixteenth * 2 >= section->meter)];
}

static void break_chord(void)
{
    static const uint8_t TONES[3][4] = {{0, 4, 7, 12}, {0, 3, 7, 12}, {0, 3, 6, 12}};
    uint8_t chord = chord_now();
    int root = CHORD_OCTAVE + (chord & CHORD_ROOT) + key;
    int quiet = section->players > EQUALS ? GUESTS[section->players].chord_quieter : CHORD_QUIET;
    if (chord & CHORD_NONE) return;
    if (chord & CHORD_STRUCK) {
        if ((sixteenth & 3) != 2) return;
        for (int i = 0; i < 2; i++) {
            psg_note(i, root + 7 * i);
            loudness[i] = quiet * 2;
        }
        return;
    }
    if (section->players == OF_THE_ZONE && sixteenth & 1) return;
    for (int i = CHORD_ECHO; i; i--) recent[i] = recent[i - 1];
    /* The band of the zone takes its time: one note for two sixteenths */
    int step = section->meter == 12 ? STEPS_OF_SIX[sixteenth] : STEPS[section->players ? sixteenth : sixteenth >> 1];
    recent[0] = root + TONES[chord & CHORD_DIMINISHED ? 2 : chord & CHORD_MINOR ? 1 : 0][step];
    psg_note(0, recent[0]);
    loudness[0] = quiet * 2;
    if (recent[CHORD_ECHO]) {
        psg_note(1, recent[CHORD_ECHO]);
        loudness[1] = quiet * 2 + 6;
    }
}

/* With a soft octave above it, like two pipes of an organ */
static void play_third(int note)
{
    if (!note) {
        loudness[0] = loudness[1] = NOT_HEARD;
        return;
    }
    psg_note(0, note + key);
    psg_note(1, note + key + 12);
    loudness[0] = THIRD_QUIET * 2;
    loudness[1] = THIRD_QUIET * 2 + 8;
}

static void fade_tones(void)
{
    static uint8_t slowly;
    bool struck = chord_now() & CHORD_STRUCK;
    slowly++;
    for (int i = 0; i < 2; i++) {
        if (loudness[i] < NOT_HEARD && (!section->third || !(slowly & 7))) loudness[i] += struck && !(loudness[i] & 1) ? 2 : 1;
        psg_volume(i, loudness[i] >> 1);
    }
}

/* --- One sixteenth after the other --- */

static void next_sixteenth(void)
{
    if (sixteenth == section->meter) {
        sixteenth = 0;
        if (++bar == section->bars) {
            if (++place == tunes[song].length) place = tunes[song].again;
            begin_section();
        }
        put_on();
    }
    for (int i = 0; i < PLAYERS; i++) {
        if (players[i].left) {
            players[i].left--;
            if (players[i].left) continue;
        }
        const uint8_t *at = players[i].at;
        if (!at) continue;
        if (i == THIRD) play_third(at[0]);
        else if (at[0]) fm_note(VOICES[i], at[0] + key);
        else fm_off(VOICES[i]);
        players[i].left = at[1];
        players[i].at += 2;
    }
    hit(section->drums[bar * section->meter + sixteenth] & (section->players > EQUALS ? ALL_DRUMS : dress->drums));
    if (!section->third) break_chord();
    sixteenth++;
}

static void be_silent(void)
{
    for (int i = 0; i < THIRD; i++) fm_off(VOICES[i]);
    fm_off(FM6);
    for (int i = 0; i < 2; i++) {
        psg_volume(i, 15);
        loudness[i] = NOT_HEARD;
    }
    if (hiss && !noise_is_taken()) psg_volume(3, 15);
    hiss = falling = 0;
    for (int i = 0; i <= CHORD_ECHO; i++) recent[i] = 0;
}

void music_tick(uint32_t microseconds)
{
    static bool rested;
    if (wanted != song) {
        be_silent();
        song = wanted;
        place = 0;
        section = 0;
        until_next = 0;
        rested = false;
        if (song) {
            if (!dress) {
                fm_instrument(FM3, &BASS, BOTH_EARS);
                fm_instrument(FM6, &DRUM, BOTH_EARS);
            }
            begin_section();
            put_on();
        }
    }
    if (!song) return;
    if (resting || paused) {
        if (!silent) be_silent();
        silent = true;
        rested |= resting;
        return;
    }
    silent = false;
    if (rested) {
        rested = false;
        until_next = 0;
        begin_section();
        put_on();
    }
    fade_drums();
    fade_tones();
    until_next -= microseconds;
    if (until_next <= 0) {
        uint32_t length = tunes[song].order[place].sixteenth;
        until_next += in_a_game() ? (length >> 5) * speed : length;
        next_sixteenth();
    }
}
