/* The Game Boy: buttons, clock and battery memory. See machine.h. */

#include "machine.h"
#include "rules.h"
#include "sound.h"
#include "video.h"
#include "view.h"

/* A game that falls further behind than this does not try to catch up */
#define LATE (3 * FRAME)

volatile uint16_t frames;
volatile uint8_t pad;
volatile uint16_t started_at;
uint32_t began, due;
volatile uint32_t now;

/* For test/play_in_console.py: counts the beginning and the end of every pause, so it is odd during one. */
volatile uint16_t pauses;

/* --- Buttons: every press is typed as a key, just as on a keyboard --- */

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

static void type_pad(uint8_t held, uint8_t pressed)
{
    if (!pressed) return;
    if (held & PAD_SELECT) {
        /* the keys that needed Ctrl */
        if (pressed & PAD_UP) type(KEY_NEXT_STAGE);
        if (pressed & PAD_RIGHT) type(KEY_NEXT_MAZE);
        if (pressed & PAD_START) type(KEY_END_GAME);
        if (pressed & PAD_B) type(KEY_ERASE);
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
    if (pressed & PAD_B) type(KEY_TURN_LEFT);
    if (pressed & PAD_A) type(KEY_TURN_RIGHT);
    if (pressed & PAD_START) type(KEY_PAUSE);
}

bool demo;
static const uint8_t *demo_key;
static uint8_t demo_wait;
static uint16_t demo_step;

void start_demo(const uint8_t *keys)
{
    demo = true;
    demo_key = keys;
    demo_wait = 0;
    demo_step = 0;
    pauses = 0;
}

static uint8_t next_demo_key(void)
{
    uint16_t step = pauses >> 1;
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

uint8_t next_key(void)
{
    if (demo) return next_demo_key();
    if (typed_first == typed_last) return 0;
    uint8_t key = typed[typed_first];
    typed_first = (typed_first + 1) % TYPED_AHEAD;
    return key;
}

/* --- Clock --- */

/* Called by the interrupt at the end of every picture. */
void on_frame(void)
{
    static uint8_t before;
    uint8_t held = read_pad();
    if (held == (PAD_A | PAD_B | PAD_SELECT | PAD_START)) wake_up();
    frames++;
    now += console == SUPER_GAME_BOY ? FAST_FRAME : FRAME;
    uint8_t pressed = held & ~before;
    type_pad(held, pressed);
    if (pressed & PAD_START) started_at = frames;
    before = held;
    pad = held;
    sound_tick();
}

uint32_t clock(void)
{
    uint32_t time;
    __critical {
        time = now;
    }
    return time;
}

void start_clock(void)
{
    due = began = clock();
}

void work(uint16_t rounds)
{
    due += rounds;
}

/*
 * What is left over when a picture begins counts towards the next step, so the pace is right on average. The call itself
 * took the original as long as three rounds.
 */
void count_to(uint16_t rounds)
{
    due += rounds + 3;
    uint32_t time = clock();
    if ((int32_t)(time - due) > LATE) {
        began += time - due;
        due = time;
    }
    view_step();
    pauses++;
    while ((int32_t)(due - clock()) > 0) view_frame();
    pauses++;
    began = due;
}

void idle(void)
{
    view_pause();
    start_clock();
}

/* --- Battery memory --- */

#define BATTERY ((volatile uint8_t *)0xA000)
#define BATTERY_ON (*(volatile uint8_t *)0x1000)

void battery_read(void *data, uint8_t size)
{
    uint8_t *to = data;
    BATTERY_ON = 0x0A;
    for (uint8_t i = 0; i < size; i++) to[i] = BATTERY[i];
    BATTERY_ON = 0;
}

void battery_write(const void *data, uint8_t size)
{
    const uint8_t *from = data;
    BATTERY_ON = 0x0A;
    for (uint8_t i = 0; i < size; i++) BATTERY[i] = from[i];
    BATTERY_ON = 0;
}
