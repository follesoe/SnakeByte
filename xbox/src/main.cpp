// Snake-Byte for the Xbox

#include <cstdio>
#include <ctime>

#include "game.hpp"
#include "machine.hpp"
#include "scores.hpp"
#include "sound.hpp"
#include "view.hpp"

#ifndef FIRST_MAZE
#define FIRST_MAZE 1  // to see what it looks like further up
#endif

int main(int, char **)
{
    if (!machine::Start() || !view::Start())
        return 1;
    if (!sound::Start())
        std::printf("snake-byte: no sound\n");
    machine::PlayRecordings();
    scores::Load();
    view::TakeSettings();
    std::printf("snake-byte: ready after %.1f s\n", static_cast<double>(machine::Now()) / 1e6);
    for (;;) {
        sound::Music(sound::MOONLIGHT);
        view::Title();
#ifdef SHOW_ENDING  // to see it without 30 mazes before it
        view::Ending();
#endif
#ifdef SHOW_RESULT  // the same for a game with so many points
        view::Open();
        game.score = SHOW_RESULT;
        view::Over(185);
        continue;
#endif
        // the original takes the minute and the second when it is started
        std::time_t now = std::time(nullptr);
        set_clock(static_cast<int>(now / 60 % 60), static_cast<int>(now % 60));
        view::Open();
        machine::StartClock();
        machine::StartWatch();
        play(FIRST_MAZE);
        std::printf("snake-byte: game over, score %ld in maze %ld\n", static_cast<long>(game.score), static_cast<long>(game.maze));
        view::Over(machine::WatchSeconds());
    }
}
