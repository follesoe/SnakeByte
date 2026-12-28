/* The Mega Drive: pad, clock and battery memory. See machine.h. */

#include "machine.h"
#include "music.h"
#include "rules.h"
#include "sound.h"
#include "video.h"
#include "view.h"

#define VERSION (*(volatile uint8_t *)0xA10001)
#define PAD_DATA (*(volatile uint8_t *)0xA10003)
#define PAD_CONTROL (*(volatile uint8_t *)0xA10009)
#define BATTERY ((volatile uint8_t *)0x200001)
#define BATTERY_ON (*(volatile uint8_t *)0xA130F1)

#define PAL 0x40

/* One picture in microseconds: 313 or 262 lines of 3420 clocks */
#define FRAME_PAL 20120
#define FRAME_NTSC 16688

/* A game that falls further behind than this, in microseconds, does not try to catch up */
#define LATE 50000

volatile uint32_t frames;
volatile uint32_t now;
volatile uint8_t pad;
volatile uint32_t started_at;
uint32_t frame_time;

/* --- Pad: every press is typed as a key, just as on a keyboard --- */

#define TYPED_AHEAD 16
static volatile uint8_t typed[TYPED_AHEAD];
static volatile uint8_t typed_first, typed_last;
static uint8_t heading; /* the way the snake goes once all the typed keys have been read */

static void type(uint8_t key)
{
    uint8_t next = (typed_last + 1) % TYPED_AHEAD;
    if (next == typed_first) return;
    typed[typed_last] = key;
    typed_last = next;
}

static uint8_t read_pad(void)
{
    PAD_DATA = 0x40;
    __asm__ volatile("nop\n\tnop\n\tnop\n\tnop");
    uint8_t high = PAD_DATA; /* - - C B right left down up */
    PAD_DATA = 0x00;
    __asm__ volatile("nop\n\tnop\n\tnop\n\tnop");
    uint8_t low = PAD_DATA; /* - - start A 0 0 down up */
    PAD_DATA = 0x40;
    return ~((high & 0x3F) | ((low & 0x30) << 2));
}

static void type_pad(uint8_t held, uint8_t pressed)
{
    if (held & PAD_B) {
        /* the keys that needed Ctrl */
        if (pressed & PAD_UP) type(KEY_NEXT_STAGE);
        if (pressed & PAD_RIGHT) type(KEY_NEXT_MAZE);
        if (pressed & PAD_START) type(KEY_END_GAME);
        if (pressed & PAD_B) type(KEY_BACKSPACE);
        return;
    }
    if (typed_first == typed_last) heading = game.direction;
    uint8_t vertical = pressed & (PAD_UP | PAD_DOWN);
    uint8_t horizontal = pressed & (PAD_LEFT | PAD_RIGHT);
    if (vertical && horizontal) {
        /* the thumb landed on a corner: the way that is a turn is the one that was meant */
        if (heading & 1) horizontal = 0;
        else vertical = 0;
    }
    if (vertical) {
        type(vertical & PAD_UP ? KEY_UP : KEY_DOWN);
        heading = vertical & PAD_UP ? 0 : 2;
    }
    if (horizontal) {
        type(horizontal & PAD_LEFT ? KEY_LEFT : KEY_RIGHT);
        heading = horizontal & PAD_LEFT ? 1 : 3;
    }
    if (pressed & PAD_A) type(KEY_TURN_LEFT);
    if (pressed & PAD_C) type(KEY_TURN_RIGHT);
    if (pressed & PAD_START) type(KEY_PAUSE);
}

/* --- The demo --- */

bool demo;
static const uint8_t *demo_key;
static uint32_t demo_wait, demo_step; /* steps since the last key, and since the beginning */

/* For the demo, and for test/play_in_console.py: counts the beginning and the end of every pause, so it is odd during one. */
volatile uint32_t pauses;

void start_demo(const uint8_t *keys)
{
    demo = true;
    demo_key = keys;
    demo_wait = demo_step = pauses = 0;
}

static int next_demo_key(void)
{
    uint32_t step = pauses >> 1;
    demo_wait += step - demo_step;
    demo_step = step;
    if (typed_first != typed_last) game.game_over = true;
    if (demo_wait < demo_key[0]) return 0;
    if (!demo_key[1]) {
        game.game_over = true;
        return 0;
    }
    demo_wait = 0;
    demo_key += 2;
    return demo_key[-1];
}

int next_key(void)
{
    if (demo) return next_demo_key();
    if (typed_first == typed_last) return 0;
    uint8_t key = typed[typed_first];
    typed_first = (typed_first + 1) % TYPED_AHEAD;
    return key;
}

/* --- Clock --- */

static uint32_t due;   /* when the original would have been done with everything so far */
static uint32_t began; /* the same, when it began with the latest */

/* Called by the interrupt at the end of every picture. */
void on_frame(void)
{
    static uint8_t before;
    flush_video();
    uint8_t held = read_pad();
    frames++;
    now += frame_time;
    type_pad(held, held & ~before);
    if (held & ~before & PAD_START) started_at = frames;
    before = held;
    pad = held;
    sound_tick();
    music_tick(frame_time);
}

uint32_t now_in_milliseconds(void)
{
    /* 20.120 or 16.688 for each picture */
    uint32_t count = frames;
    return count * (frame_time / 1000) + (count >> 3) * (frame_time % 1000) / 125;
}

void start_clock(void)
{
    due = began = now;
}

void work(uint32_t microseconds)
{
    due += microseconds;
}

/*
 * The counting loop took the 8086 91 clocks a round, and a little more when the screen was using the memory: 18.5
 * microseconds. What is left over when a picture begins counts towards the next step, so the pace is right on average.
 */
void count_to(int rounds)
{
    due += 62 + rounds * 18 + (rounds >> 1);
    if ((int32_t)(now - due) > LATE) {
        began += now - due;
        due = now;
    }
    view_step(began, due);
    began = due;
    pauses++;
    while ((int32_t)(due - now) > 0) view_frame();
    pauses++;
}

void idle(void)
{
    view_pause();
    start_clock();
}

/* --- Battery memory: every other byte --- */

void battery_read(void *data, int size)
{
    uint8_t *to = data;
    BATTERY_ON = 1;
    for (int i = 0; i < size; i++) to[i] = BATTERY[i * 2];
    BATTERY_ON = 0;
}

void battery_write(const void *data, int size)
{
    const uint8_t *from = data;
    BATTERY_ON = 1;
    for (int i = 0; i < size; i++) BATTERY[i * 2] = from[i];
    BATTERY_ON = 0;
}

/* --- Start --- */

void start_machine(void)
{
    PAD_CONTROL = 0x40;
    PAD_DATA = 0x40;
    frame_time = VERSION & PAL ? FRAME_PAL : FRAME_NTSC;
    start_video();
    start_sound();
    __asm__ volatile("move.w #0x2300, %sr"); /* let the end of each picture interrupt, and the lines in between */
}
