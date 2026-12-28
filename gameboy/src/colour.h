/* The colours. A Game Boy Color has palettes for its tiles and sprites. A Super Game Boy has four for the places on the
   screen, and gets its orders in packets. The first Game Boy has none, and there all of this does nothing. */

#ifndef COLOUR_H
#define COLOUR_H

#include <stdbool.h>
#include <stdint.h>

/* The picture around the screen of a Super Game Boy, and everything else that it has to know. Once, at the start. */
void open_border(void);

/* Which palettes come next: those of a room, or SCENE_PAGE, SCENE_TITLE or SCENE_ENDING from art.h. A Game Boy Color shows
   them from the next shine() on, and a Super Game Boy at once, with one of its layouts. */
void load_colours(uint8_t scene, uint8_t layout);

/* How bright the background and the sprites of a Game Boy Color are with the next picture. The first four are what a fade
   consists of. The other consoles have their shades for that. */
enum { FULL, LESS, LITTLE, DARK, LIGHTNING };
void shine(uint8_t background, uint8_t sprites);

/* On the way up, from the colours of one room to those of the next: step 1 to BLENDS + 1 */
void blend_rooms(uint8_t next_room, uint8_t step);

/* For a Game Boy Color: which palette each of these tiles on a map has. palettes is in the part of the cartridge with the
   colours. With tint it is the same one for all of them. */
void colour_tiles(uint8_t *place, const uint8_t *palettes, uint8_t count);
void tint(uint8_t *place, uint8_t palette, uint8_t count);
/* The same for all of a map, from one of the layouts */
void colour_page(uint8_t layout);

/* While this is on, everything goes to the other half of the video memory: the palettes of the maps, and more tiles. */
void other_half(bool on);

#endif
