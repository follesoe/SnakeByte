/* Music and effects. See sound.h. The effects take the first square voice and the noise away from the music. */

#include "sound.h"
#include "machine.h"

__sfr __at(0xFF10) SWEEP;
__sfr __at(0xFF11) DUTY_1;
__sfr __at(0xFF12) VOLUME_1;
__sfr __at(0xFF13) LOW_1;
__sfr __at(0xFF14) HIGH_1;
__sfr __at(0xFF16) DUTY_2;
__sfr __at(0xFF17) VOLUME_2;
__sfr __at(0xFF18) LOW_2;
__sfr __at(0xFF19) HIGH_2;
__sfr __at(0xFF1A) WAVE_ON;
__sfr __at(0xFF1C) WAVE_VOLUME;
__sfr __at(0xFF1D) LOW_3;
__sfr __at(0xFF1E) HIGH_3;
__sfr __at(0xFF20) LENGTH_4;
__sfr __at(0xFF21) VOLUME_4;
__sfr __at(0xFF22) NOISE;
__sfr __at(0xFF23) GO_4;
__sfr __at(0xFF24) MASTER_VOLUME;
__sfr __at(0xFF25) EARS;
__sfr __at(0xFF26) SOUND_ON;
#define WAVE ((volatile uint8_t *)0xFF30)

#define GO 0x80

/* A volume, and how fast it fades: 0 not at all, 1 quickly, 7 slowly */
#define FADE(volume, speed) ((volume) << 4 | (speed))
enum { THIN = 0x00, QUARTER = 0x40, HALF = 0x80 };

/* Silent, but still switched on, because switching a voice off can be heard. */
#define QUIET 0x08

static uint8_t key; /* semitones that everything is moved by */

static uint16_t pitch_of(uint8_t note)
{
    note += key - LOWEST_NOTE;
    while (note >= PITCHES) note -= 12;
    return pitches[note];
}

static void quiet_1(void)
{
    VOLUME_1 = QUIET;
    HIGH_1 = GO;
}

static void quiet_2(void)
{
    VOLUME_2 = QUIET;
    HIGH_2 = GO;
}

static void quiet_4(void)
{
    VOLUME_4 = QUIET;
    GO_4 = GO;
}

/* --- Effects --- */

/* Notes and how many pictures they last. In the key of the music, so that they always fit. */
#define N(octave, semitone) ((octave) * 12 + (semitone))
enum { C, CS, D, DS, E, F, FS, G, GS, A, AS, B };
#define REST 1
#define END 0

static const uint8_t bite[] = {N(5, E), 2, N(5, A), 2, N(6, E), 5, END};
static const uint8_t open[] = {N(5, C), 4, N(5, E), 4, N(5, G), 4, N(6, C), 4, N(5, G), 4, N(6, C), 14, END};
static const uint8_t late[] = {N(4, FS), 6, N(4, F), 6, N(4, E), 6, N(4, DS), 16, END};
static const uint8_t hurry[] = {N(6, C), 2, END};
static const uint8_t crash[] = {N(4, C), 4, N(3, GS), 4, N(3, E), 5, N(3, C), 6, N(2, GS), 14, END};
static const uint8_t perfect[] = {N(5, G), 5, REST, 1, N(5, G), 4, REST, 1, N(5, G), 4, N(6, C), 10, N(5, B), 5, N(6, C), 5, N(6, E), 20, END};
static const uint8_t climb[] = {N(4, C), 3, N(4, E), 3, N(4, G), 3, N(4, B), 3, N(5, D), 3, N(5, G), 3, N(5, B), 3, N(6, D), 10, END};
static const uint8_t faster[] = {N(5, C), 3, N(5, D), 3, N(5, E), 3, N(5, FS), 3, N(5, GS), 3, N(5, AS), 10, END};
static const uint8_t pause[] = {N(5, E), 5, N(5, C), 5, N(5, E), 5, N(5, C), 10, END};
static const uint8_t start[] = {N(5, C), 5, N(5, G), 5, N(5, E), 5, N(6, C), 20, END};
static const uint8_t move_[] = {N(5, G), 3, END};

typedef struct {
    const uint8_t *notes;
    uint8_t duty, volume;
    uint8_t noise_volume, noise, noise_time; /* no noise if the volume is 0 */
} Effect;
static const Effect effects[SOUNDS] = {
    {0, 0, 0, 0, 0, 0},
    {bite, QUARTER, FADE(12, 2), FADE(9, 1), 0x33, 6},
    {open, HALF, FADE(12, 3), 0, 0, 0},
    {late, HALF, FADE(13, 4), 0, 0, 0},
    {hurry, HALF, FADE(8, 1), 0, 0, 0},
    {crash, QUARTER, FADE(14, 4), FADE(15, 4), 0x55, 36},
    {perfect, QUARTER, FADE(12, 5), 0, 0, 0},
    {climb, QUARTER, FADE(11, 2), 0, 0, 0},
    {faster, HALF, FADE(12, 2), 0, 0, 0},
    {pause, HALF, FADE(12, 2), 0, 0, 0},
    {start, HALF, FADE(12, 4), 0, 0, 0},
    {move_, HALF, FADE(10, 1), 0, 0, 0},
};

static volatile uint8_t wanted;
static uint8_t playing;
static const uint8_t *effect_at;
static uint8_t effect_left, noise_left;

void play_sound(uint8_t sound)
{
    /* the clock only ticks when nothing else is to be heard */
    if (sound == SOUND_HURRY && (wanted || effect_at)) return;
    if (demo) return;
    wanted = sound;
}

static void square_1(uint8_t duty, uint8_t volume, uint16_t pitch)
{
    DUTY_1 = duty;
    VOLUME_1 = volume;
    LOW_1 = (uint8_t)pitch;
    HIGH_1 = GO | (uint8_t)(pitch >> 8);
}

static void effect_tick(void)
{
    if (wanted) {
        playing = wanted;
        wanted = SOUND_NONE;
        effect_at = effects[playing].notes;
        effect_left = 0;
        if (effects[playing].noise_volume) {
            noise_left = effects[playing].noise_time;
            VOLUME_4 = effects[playing].noise_volume;
            NOISE = effects[playing].noise;
            GO_4 = GO;
        }
    }
    if (noise_left && --noise_left == 0) quiet_4();
    if (!effect_at) return;
    if (effect_left) {
        effect_left--;
        return;
    }
    uint8_t note = *effect_at++;
    if (note == END) {
        effect_at = 0;
        quiet_1();
        return;
    }
    effect_left = *effect_at++ - 1;
    if (note == REST) quiet_1();
    else square_1(effects[playing].duty, effects[playing].volume, pitch_of(note));
}

/* --- Music --- */

uint8_t music_type;
#define IS_FOR_THE_GAME(song) ((song) == SONG_A || (song) == SONG_B || (song) == SONG_C)

typedef struct {
    const uint8_t *at;
    uint8_t left; /* sixteenths */
} Voice;

static uint8_t song;
static volatile uint8_t next_song;
static volatile bool change_song;
static volatile bool paused, resting;
static uint8_t place;         /* in the order of its sections */
static const Section *section;
static uint8_t bar, sixteenth;
static const uint8_t *bars;
static uint8_t chord, late_chord, patterns, next_root; /* of this bar */
static Voice melody, second, bass;
static uint16_t time_left;
static volatile uint16_t length; /* of a sixteenth */
static uint8_t held;          /* pictures that the melody's note has lasted */
static uint8_t melody_note;
static uint8_t stab;          /* pictures left of a chord */
static uint8_t chord_note;
static uint8_t bass_root;
static uint8_t bass_note;     /* of the score */
static uint8_t bass_again;    /* pictures until it is heard */
static uint8_t stage_now = 1;
static bool in_a_hurry_now;
static uint8_t drum_left;

/* The voices for each part of the castle, and the key. The last ones are for the other songs, which know their own key. */
enum { ZONES = 6, FOR_THE_TITLE = ZONES, FOR_THE_BEST, FOR_THE_END };
static const struct {
    uint8_t key, melody_duty, melody_volume, second_duty;
} DRESSES[] = {
    {0, HALF, FADE(10, 7), THIN},
    {2, QUARTER, FADE(10, 5), THIN},
    {3, HALF, FADE(10, 0), QUARTER},
    {(uint8_t)-2, THIN, FADE(12, 5), HALF},
    {0, QUARTER, FADE(10, 0), HALF},
    {4, QUARTER, FADE(11, 6), QUARTER},
    [FOR_THE_TITLE] = {0, QUARTER, FADE(10, 0), HALF},
    [FOR_THE_BEST] = {0, QUARTER, FADE(11, 0), QUARTER},
    [FOR_THE_END] = {0, HALF, FADE(11, 7), HALF},
};
static uint8_t dress;

static void set_speed(void)
{
    uint16_t time = tunes[song].order[place].sixteenth;
    if (IS_FOR_THE_GAME(song)) {
        time -= (time >> 4) * (stage_now - 1);
        if (in_a_hurry_now) time -= time >> 2;
    }
    length = time;
}

static void begin_section(void)
{
    section = &sections[tunes[song].order[place].section];
    set_speed();
    melody.at = section->melody;
    second.at = section->second;
    bass.at = section->bass;
    bars = section->bars;
    melody.left = second.left = bass.left = 0;
    bass_note = 0;
    bar = sixteenth = 0;
}

static void silence(void)
{
    if (!effect_at) quiet_1();
    quiet_2();
    WAVE_VOLUME = 0;
    if (!noise_left) quiet_4();
    stab = 0;
    bass_again = 0;
    melody_note = 0;
}

static void play_bass(uint8_t code)
{
    if (code == BASS_HOLD) return;
    if (code == BASS_REST) {
        WAVE_VOLUME = 0;
        return;
    }
    uint8_t note = bass_root;
    if (code == BASS_FIFTH) note += 7;
    if (code == BASS_CREEP) {
        /* to the next bar, or up to the fifth if that has the same chord */
        uint8_t here = bass_root % 12;
        if (next_root == here) note += 7;
        else note = bass_root - here + next_root + (next_root > here ? -1 : 1);
    }
    /* this voice is an octave lower than the others */
    uint16_t pitch = pitch_of(note + 12);
    WAVE_VOLUME = 0x20;
    LOW_3 = (uint8_t)pitch;
    HIGH_3 = (uint8_t)(pitch >> 8);
}

/* The notes of the score. This voice cannot begin again, so there is a gap of one picture between two that are the same. */
static void play_low(uint8_t note)
{
    if (note) {
        uint16_t pitch = pitch_of(note + 12);
        bass_again = note == bass_note ? 2 : 1;
        LOW_3 = (uint8_t)pitch;
        HIGH_3 = (uint8_t)(pitch >> 8);
    } else bass_again = 0;
    WAVE_VOLUME = bass_again == 1 ? 0x20 : 0;
    bass_note = note;
}

static void play_drum(uint8_t code)
{
    static const struct {
        uint8_t volume, noise, time;
    } KIT[] = {{0, 0, 0}, {FADE(4, 1), 0x11, 3}, {FADE(5, 2), 0x11, 8}, {FADE(11, 1), 0x72, 5}, {FADE(9, 1), 0x42, 7}};
    if (!code || noise_left) return;
    VOLUME_4 = KIT[code].volume;
    NOISE = KIT[code].noise;
    GO_4 = GO;
    drum_left = KIT[code].time;
}

/* The next note of a voice */
static uint8_t next_note(Voice *voice)
{
    uint16_t both = notes_at(voice->at);
    voice->at += 2;
    voice->left = both >> 8;
    return (uint8_t)both;
}

/* The bass goes from E up to D sharp. */
static void take_root(void)
{
    uint8_t root = chord & CHORD_ROOT;
    bass_root = root < 4 ? root + 36 : root + 24;
}

static void open_bar(void)
{
    uint16_t both = notes_at(bars);
    chord = (uint8_t)both;
    late_chord = both >> 8;
    both = notes_at(bars + 2);
    patterns = (uint8_t)both;
    next_root = bar + 1 < section->count ? (both >> 8) & CHORD_ROOT : chord & CHORD_ROOT;
    take_root();
}

static void play_sixteenth(void)
{
    if (sixteenth == 0) open_bar();
    if (sixteenth == section->meter >> 1) {
        chord = late_chord;
        take_root();
    }
    if (melody.left == 0) {
        uint8_t note = next_note(&melody);
        held = 0;
        melody_note = note;
        if (note) {
            uint16_t pitch = pitch_of(note);
            DUTY_2 = DRESSES[dress].melody_duty;
            VOLUME_2 = DRESSES[dress].melody_volume;
            LOW_2 = (uint8_t)pitch;
            HIGH_2 = GO | (uint8_t)(pitch >> 8);
        } else quiet_2();
    }
    melody.left--;
    if (second.at) {
        if (second.left == 0) {
            uint8_t note = next_note(&second);
            if (!effect_at) {
                if (note) square_1(DRESSES[dress].second_duty, section->loud << 4 | 6, pitch_of(note));
                else quiet_1();
            }
        }
        second.left--;
    } else if ((sixteenth & 3) == 2 && !(chord & CHORD_SILENT)) {
        /* chords between the beats: three notes after each other, so quickly that they sound like one */
        stab = 7;
        chord_note = 0;
    }
    if (bass.at) {
        if (bass.left == 0) play_low(next_note(&bass));
        bass.left--;
    } else play_bass(basses[patterns >> 4][sixteenth]);
    play_drum(drums[patterns & 15][sixteenth]);

    if (++sixteenth < section->meter) return;
    sixteenth = 0;
    bars += 3;
    if (++bar < section->count) return;
    /* in two steps, because SDCC 4 gets it wrong in one: it takes the byte after `place` for `again` */
    uint8_t next = place + 1, again = tunes[song].again;
    place = next < tunes[song].length ? next : again;
    begin_section();
}

static void play_chord(void)
{
    stab--;
    if (effect_at) return;
    if (!stab) {
        quiet_1();
        return;
    }
    uint8_t note = (chord & CHORD_ROOT) + 48;
    if (chord_note == 1) note += chord & (CHORD_MINOR | CHORD_DIMINISHED) ? 3 : 4;
    if (chord_note == 2) note += chord & CHORD_DIMINISHED ? 6 : 7;
    if (++chord_note == 3) chord_note = 0;
    uint16_t pitch = pitch_of(note);
    if (stab == 6) square_1(DRESSES[dress].second_duty, FADE(6, 2), pitch);
    else {
        LOW_1 = (uint8_t)pitch;
        HIGH_1 = (uint8_t)(pitch >> 8);
    }
}

static void music_tick(void)
{
    if (change_song) {
        change_song = false;
        song = next_song;
        silence();
        if (!song) return;
        place = 0;
        time_left = 0;
        begin_section();
    }
    if (!song || paused || resting) return;
    if (drum_left && --drum_left == 0 && !noise_left) quiet_4();
    if (time_left < FRAME) {
        time_left += length;
        play_sixteenth();
    }
    time_left -= FRAME;
    if (stab) play_chord();
    if (bass_again > 1 && --bass_again == 1) WAVE_VOLUME = 0x20;
    /* a long note begins to tremble */
    if (melody_note && ++held > 14 && !(held & 1)) {
        static const int8_t VIBRATO[4] = {0, 2, 0, -2};
        uint16_t pitch = pitch_of(melody_note) + VIBRATO[held >> 1 & 3];
        LOW_2 = (uint8_t)pitch;
        HIGH_2 = (uint8_t)(pitch >> 8);
    }
}

void play_song(uint8_t wanted_song)
{
    static const uint8_t SONGS_OF_THE_GAME[TYPES] = {SONG_A, SONG_B, SONG_C, SONG_NONE};
    if (wanted_song == SONG_GAME) wanted_song = SONGS_OF_THE_GAME[music_type];
    paused = resting = false;
    next_song = wanted_song;
    change_song = true;
    uint8_t clothes = 0;
    if (wanted_song == SONG_TITLE) clothes = FOR_THE_TITLE;
    if (wanted_song == SONG_BEST) clothes = FOR_THE_BEST;
    if (wanted_song == SONG_OVER) clothes = FOR_THE_END;
    dress_music(clothes);
    if (clothes) key = tunes[wanted_song].key;
}

void pause_music(bool pause)
{
    __critical {
        paused = pause;
        if (pause) silence();
    }
}

void rest_music(bool rest)
{
    __critical {
        resting = rest;
        if (rest) silence();
    }
}

void dress_music(uint8_t zone)
{
    dress = zone;
    key = DRESSES[zone].key;
}

void hurry_music(uint8_t stage, bool hurry)
{
    if (stage == stage_now && hurry == in_a_hurry_now) return;
    __critical {
        stage_now = stage;
        in_a_hurry_now = hurry;
        set_speed();
    }
}

/* --- Together --- */

void sound_tick(void)
{
    music_tick();
    effect_tick();
}

void start_sound(void)
{
    /* a wave with a round belly, as in the bass of many games */
    static const uint8_t BELLY[16] = {0x02, 0x46, 0x8A, 0xCE, 0xFF, 0xFF, 0xED, 0xCB, 0xA9, 0x87, 0x65, 0x43, 0x21, 0x00, 0x00, 0x00};
    SOUND_ON = 0x80;
    EARS = 0xFF;
    MASTER_VOLUME = 0x77;
    SWEEP = 0;
    WAVE_ON = 0;
    for (uint8_t i = 0; i < 16; i++) WAVE[i] = BELLY[i];
    WAVE_ON = 0x80;
    WAVE_VOLUME = 0;
    HIGH_3 = GO;
    quiet_1();
    quiet_2();
    quiet_4();
}
