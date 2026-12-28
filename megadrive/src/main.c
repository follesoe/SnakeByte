/* Snake-Byte for the Mega Drive. See rules.c for the game itself. */

#include "machine.h"
#include "rules.h"
#include "screens.h"
#include "view.h"

int main(void)
{
    start_machine();
    load_scores();
    for (;;) {
        wait_for_start();
        /* The original's only source of chance is the minute and second of its start. There is no clock here, so the
           moment you press START takes its place. The 3,600 possible games are the same. */
        uint16_t moment = started_at % 3600;
        set_clock(moment / 60, moment % 60);
        start_watch();
        view_open();
        start_clock();
        play(1);
        show_result();
        show_best();
    }
}
