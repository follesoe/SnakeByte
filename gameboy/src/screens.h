/* Everything around the mazes: the title, the choice of music, the instructions, the result and the high scores. */

#ifndef SCREENS_H
#define SCREENS_H

#include <stdint.h>

/* The high scores and the choice of music, from the battery memory */
void load_scores(void);
int32_t best_score(void);

/* Shows everything there is, over and over, until somebody wants to play. */
void wait_for_start(void);
/* After the last maze, before the first one comes again. Until somebody presses START. It is not a part of the game's time. */
void show_ending(void);
/* The game begins now. */
void start_watch(void);
/* After it: the result, and then the list if there is a name to write in it */
void show_result(void);

#endif
