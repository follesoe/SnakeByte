// What the player sees of the game.
//
// The rules think in whole cells, a step at a time. The view turns that into a snake that glides around the corners, in
// mazes that lie on top of each other like the floors of a castle. It never changes how long anything takes: that is up
// to the clock.

#pragma once

#include <cstdint>

namespace view {

bool Start();

// What the player chose the last time.
void TakeSettings();

// The title and the high scores in turn, until somebody presses START.
void Title();

// Before and after a game.
void Open();
void Over(int seconds);

// The snake on the roof, after the last maze.
void Ending();

// 0 shows the whole maze, 1 follows the snake and 2 is behind it.
void UseCamera(int number);

// --- What the rules draw

void Clear();
void Draw(int picture, int x, int y);

// Everything that was drawn since the last time takes from one moment until another.
void Step(uint32_t from, uint32_t until, bool pause);

// How long it took from the keys to a head that turns, since the last time somebody asked. For the tests.
void TellTurns();

// The next picture.
void Frame(uint32_t now, bool paused);

}  // namespace view
