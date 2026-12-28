/* What the Game Boy can show. See video.h, and video.s for the quick parts. */

#include "video.h"
#include "colour.h"

__sfr __at(0xFF07) TIMER;
__sfr __at(0xFF40) CONTROL;
__sfr __at(0xFF42) SCROLL_Y;
__sfr __at(0xFF43) SCROLL_X;
__sfr __at(0xFF45) LINE_TO_WAIT_FOR;
__sfr __at(0xFF47) SHADES;
__sfr __at(0xFF48) SPRITE_SHADES;
__sfr __at(0xFF49) WORD_SHADES;

static uint8_t sprite_count;

void add_sprite(uint8_t x, uint8_t y, uint8_t tile, uint8_t flags)
{
    if (sprite_count == 40) return;
    Sprite *sprite = &sprites[sprite_count++];
    sprite->y = y + 16;
    sprite->x = x + 8;
    sprite->tile = tile;
    sprite->flags = flags;
}

void end_sprites(void)
{
    static uint8_t last;
    uint8_t count = sprite_count;
    for (; count < last; count++) sprites[count].y = 0;
    last = sprite_count;
    sprite_count = 0;
}

void lcd_off(void);

void screen_off(void)
{
    if (!in_colour) lcd_off();
    shine(DARK, DARK);
    next_frame();
}

void screen_on(uint8_t control)
{
    next_splits[0] = control;
    if (CONTROL & SCREEN_ON) {
        next_frame();
        return;
    }
    LINE_TO_WAIT_FOR = 255;
    SCROLL_Y = screen.scroll_y;
    SCROLL_X = screen.scroll_x;
    SHADES = screen.shades;
    SPRITE_SHADES = screen.sprite_shades;
    WORD_SHADES = screen.word_shades;
    TIMER = 0;
    CONTROL = control;
}
