/* Snake-Byte for the Game Boy. See rules.c for the game itself. */

#include "colour.h"
#include "machine.h"
#include "rules.h"
#include "screens.h"
#include "sound.h"
#include "view.h"

void main(void)
{
    start_sound();
    open_border();
    load_scores();
    for (;;) {
        wait_for_start();
        /* The original's only source of chance is the minute and second of its start. There is no clock here, so the
           moment you press START takes its place. The 3,600 possible games are the same. */
        uint16_t moment = started_at % 3600;
        uint8_t minutes = 0;
        for (; moment >= 60; moment -= 60) minutes++;
        set_clock(minutes, moment);
        start_watch();
        view_open();
        start_clock();
        play(1);
        show_result();
    }
}
