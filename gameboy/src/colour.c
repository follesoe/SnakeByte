/* The colours of a Game Boy Color and of a Super Game Boy. See colour.h. */

#include "colour.h"
#include "art.h"
#include "machine.h"
#include "video.h"

__sfr __at(0xFF4F) HALF;
__sfr __at(0xFF94) new_colours; /* a bit for each half of the palettes, which the end of the next picture takes from here */
#define OF_BACKGROUND 3
#define OF_SPRITES 12

#define HALF_OF_THEM (PALETTES * 4)
static uint16_t __at(0xDF00) colours[2 * HALF_OF_THEM];
static uint8_t scene;

/* --- Orders for a Super Game Boy --- */

void send_packet(const uint8_t *packet); /* see video.s */
static uint8_t packet[16];

static void send(uint8_t command)
{
    static uint16_t sent_at;
    /* it needs four pictures for each of them */
    while ((uint16_t)(frames - sent_at) < 4) {
    }
    packet[0] = command << 3 | 1;
    send_packet(packet);
    sent_at = frames;
}

enum { SET_PALETTES = 0x0A, TAKE_PALETTES = 0x0B, TAKE_TILES = 0x13, TAKE_BORDER = 0x14, TAKE_LAYOUTS = 0x15, HOLD_PICTURE = 0x17 };

/* What does not fit into a packet it reads from the screen: the first 4096 bytes of the tiles. */
static void show_data(uint8_t command, const void *from, uint16_t size, const void *more, uint16_t more_size)
{
    screen_off();
    copy_far(SUPER_BANK, TILES, from, size);
    if (more_size) copy_far(SUPER_BANK, TILES + 0x800, more, more_size);
    screen_on(SCREEN_ON | FIRST_BLOCKS | TILES_ON);
    for (uint8_t i = 0; i < 2; i++) next_frame();
    packet[1] = 0;
    send(command);
    for (uint8_t i = 0; i < 6; i++) next_frame();
}

void open_border(void)
{
    if (!on_television) return;
    /* It is not listening yet when the game begins. Without a screen no time would pass. */
    next_splits[1] = 255;
    screen_on(SCREEN_ON);
    for (uint8_t i = 0; i < 12; i++) next_frame();
    packet[1] = 1;
    send(HOLD_PICTURE);
    screen_off();
    uint8_t tile = 0, *to = MAP;
    for (uint8_t row = 0; row < 13; row++, to += 32) {
        for (uint8_t column = 0; column < 20; column++) to[column] = tile++;
    }
    screen.shades = NORMAL_SHADES;
    show_data(TAKE_PALETTES, super_colours, sizeof super_colours, 0, 0);
    show_data(TAKE_LAYOUTS, layouts, sizeof layouts, 0, 0);
    show_data(TAKE_TILES, border_tiles, sizeof border_tiles, 0, 0);
    show_data(TAKE_BORDER, border_map, sizeof border_map, border_colours, sizeof border_colours);
    screen_off();
}

/* --- Both of them --- */

void load_colours(uint8_t next, uint8_t layout)
{
    scene = next;
    if (!on_television) return;
    uint8_t palette = next << 2;
    for (uint8_t i = 1; i < 9; i += 2) packet[i] = palette++;
    packet[9] = 0xC0 | layout; /* and the picture is not held any longer */
    send(SET_PALETTES);
    for (uint8_t i = 1; i < 10; i++) packet[i] = 0;
}

/* --- A Game Boy Color --- */

/* Red, green and blue have 5 bits each. */
static void change_light(uint16_t *colour, uint8_t light)
{
    for (uint8_t i = HALF_OF_THEM; i; i--, colour++) {
        uint16_t half = *colour >> 1 & 0x3DEF;
        if (light == DARK) half = 0;
        else if (light == LIGHTNING) half += 0x3DEF;
        else if (light == LESS) half += half >> 1 & 0x3DEF;
        else half = (half >> 1 & 0x3DEF) + (half >> 2 & 0x1CE7);
        *colour = half;
    }
}

void shine(uint8_t background, uint8_t sprites)
{
    if (!in_colour) return;
    copy_far(COLOUR_BANK, (uint8_t *)colours, scene_colours[scene], sizeof scene_colours[0]);
    copy_far(COLOUR_BANK, (uint8_t *)(colours + HALF_OF_THEM), sprite_colours, sizeof sprite_colours);
    if (background) change_light(colours, background);
    if (sprites) change_light(colours + HALF_OF_THEM, sprites);
    new_colours = OF_BACKGROUND | OF_SPRITES;
}

void pour_colours(void); /* those of the background, see video.s */

void blend_rooms(uint8_t next_room, uint8_t step)
{
    /* the other one has to change them all at once */
    if (step == BLENDS / 2) load_colours(next_room, LAYOUT_CLIMB);
    if (!in_colour) return;
    const uint16_t *from = step > BLENDS ? scene_colours[next_room] : room_blends[(uint8_t)(next_room - 1)][(uint8_t)(step - 1)];
    copy_far(COLOUR_BANK, (uint8_t *)colours, from, sizeof scene_colours[0]);
    /* on the way up there is no time for it at the end of a picture, and nobody can see such a small change */
    pour_colours();
}

void other_half(bool on)
{
    HALF = on;
}

void colour_tiles(uint8_t *place, const uint8_t *palettes, uint8_t count)
{
    if (!in_colour) return;
    other_half(true);
    copy_far(COLOUR_BANK, place, palettes, count);
    other_half(false);
}

void tint(uint8_t *place, uint8_t palette, uint8_t count)
{
    if (!in_colour) return;
    other_half(true);
    for (; count; count--) poke(place++, palette);
    other_half(false);
}

void colour_page(uint8_t layout)
{
    if (!in_colour) return;
    const uint8_t *from = layouts[layout];
    uint8_t *to = MAP;
    for (uint8_t row = 0; row < 18; row++, from += 5, to += 12) {
        uint8_t four[6];
        copy_far(SUPER_BANK, four, from, 5);
        other_half(true);
        for (uint8_t i = 0; i < 5; i++) {
            uint8_t next = four[i];
            for (uint8_t count = 4; count; count--) {
                next = next << 2 | next >> 6;
                poke(to++, next & 3);
            }
        }
        other_half(false);
    }
}
