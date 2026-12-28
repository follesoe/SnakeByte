/*
 * Runs the rules without a Game Boy: keys come from standard input, one line for every time the game looks for one,
 * and every time the game stops to count it prints everything it knows.
 *
 *   host MINUTES SECONDS < keys
 */

#include <stdio.h>
#include <stdlib.h>
#include "../src/rules.h"

static uint8_t screen[40][26]; /* what is drawn in each cell of the field, and in column 32 the time bar */

uint8_t next_key(void)
{
    int key;
    if (scanf("%d", &key) != 1) exit(0); /* the recording ends here */
    return key;
}

void idle(void) {}
void work(uint16_t rounds) { (void)rounds; }
void show_panel(void) {}
void show_score(void) {}

void clear_screen(void)
{
    for (int x = 0; x < 40; x++) {
        for (int y = 0; y < 26; y++) screen[x][y] = 0;
    }
}

void draw(uint8_t picture, uint8_t x, uint8_t y) { screen[x][y] = picture; }
void draw_bar(uint8_t picture, uint8_t y) { screen[32][y] = picture; }

void count_to(uint16_t rounds)
{
    const Game *g = &game;
    uint32_t field = 0, picture = 0;
    for (int x = 1; x <= WIDTH; x++) {
        for (int y = 1; y <= HEIGHT; y++) {
            field = field * 31 + g->field[x][y];
            picture = picture * 31 + (screen[x][y] == PICTURE_EMPTY ? 0 : screen[x][y]);
        }
    }
    for (int y = 11; y <= 19; y++) picture = picture * 31 + (screen[32][y] == PICTURE_EMPTY ? 0 : screen[32][y]);
    printf("%d head %d,%d,%d tail %d,%d,%d apples %d+%d maze %d stage %d lives %d growing %d timer %d delay %d/%d "
           "score %d flags %d%d%d%d%d seed %u field %08x picture %08x\n",
           rounds, g->head_x, g->head_y, g->direction, g->tail_x, g->tail_y, g->tail_direction, g->apples, g->extra,
           g->maze, g->stage, g->lives, g->growing, g->timer, g->delay, g->first_delay, g->score, g->all_eaten,
           g->maze_over, g->dead, g->game_over, g->flawless, g->seed, field, picture);
}

int main(int count, char **arguments)
{
    if (count != 3) return 2;
    set_clock(atoi(arguments[1]), atoi(arguments[2]));
    for (;;) play(1);
}
