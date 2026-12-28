/*
 * What the player sees of the game.
 *
 * The rules draw in whole cells, a step at a time. The view turns that into a snake that glides from one cell to the
 * next, mazes that lie on top of each other like the floors of a tower, and a panel beside them. It never changes how
 * long anything takes: that is up to the clock.
 */

#ifndef VIEW_H
#define VIEW_H

#include <stdbool.h>
#include <stdint.h>

/* The field is 30 x 24 cells of one tile. Above and below are two rows of the shaft between the mazes. */
#define FIELD_X(x) (((x) - 1) * 8)
#define FIELD_Y(y) (((y) + 1) * 8)

void view_open(void); /* before a new game */

/* Everything that was drawn since the last time takes from one moment until another. */
void view_step(uint32_t from, uint32_t until);
void view_frame(void); /* the next picture */
void view_pause(void); /* the next picture, while the game stands still */
void view_over(void);  /* after the game, for a moment or until a button is pressed */
/* Large letters around a middle, for one picture */
void add_big_text(const char *text, int middle, int y, bool waves);

/* --- The panel --- */

void open_panel(void);
void update_panel(void); /* over the next few pictures */
bool in_a_hurry(void); /* there will be more apples soon */
void animate_panel(void);

#endif
