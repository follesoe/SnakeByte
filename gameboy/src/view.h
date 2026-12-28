/* What the player sees of the game: the field, the tower around it, and what goes on in there. */

#ifndef VIEW_H
#define VIEW_H

#include <stdbool.h>
#include <stdint.h>

/* Gets the screen ready for a game. */
void view_open(void);
/* The rules have finished a step, which lasts from began to due. */
void view_step(void);
/* The next picture. */
void view_frame(void);
/* The same, while the game is stopped. */
void view_pause(void);
/* The last life is lost. */
void view_over(void);

/* --- The panel on the right --- */

void open_panel(void);
/* Something has changed. It is shown bit by bit in the following pictures. */
void update_panel(void);
void animate_panel(void);
bool in_a_hurry(void); /* the time is nearly up */

/* The six digits of a number, the first of them first. Returns how many of them are zeros in front. */
extern uint8_t digits[6];
uint8_t find_digits(uint32_t value);

#endif
