/* Everything around the mazes: the title, the instructions, the result and the high scores. */

#ifndef SCREENS_H
#define SCREENS_H

#include <stdint.h>

void load_scores(void);
int32_t best_score(void);

/* The title, the instructions and the high scores in turn, until somebody presses START. */
void wait_for_start(void);

/* After the last maze, before the first one comes again. Until somebody presses START. */
void show_ending(void);

void start_watch(void); /* measures how long a game lasts */
void show_result(void);
void show_best(void);

#endif
