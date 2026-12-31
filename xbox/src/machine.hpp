// The Xbox: the clock, the controller, and what the rules ask a machine for.

#pragma once

#include <SDL3/SDL.h>
#include <cstdint>

namespace machine {

// How the snake is steered: towards a side of the screen, or left and right as seen from its head.
enum class Steering { SCREEN, HEAD };

bool Start();

// Microseconds since the start, which go over after 71 minutes.
uint32_t Now();

// From here on the rules set the pace.
void StartClock();

void SetSteering(Steering steering);

// The key that the rules get at the next step, as far as anybody knows by now, and when it was pressed. 0 is none.
int NextKey();
uint32_t PressedAt();

// Something was pressed that is not for the rules. Each asks once.
bool TookStart();
bool TookCamera();
// -1 to the left and 1 to the right, while the game is paused.
int TookSide();

// While there is something to fill in, the controller is for that alone. UP and DOWN repeat when they are held.
enum class Press { NOTHING, UP, LEFT, DOWN, RIGHT, NEXT, BACK, DONE };
void OpenForm(bool open);
Press TookPress();

// True while a recording is played instead of a game.
bool Recorded();

// Seconds since StartWatch(), without those when the game was paused, or that somebody took off again.
void StartWatch();
int WatchSeconds();
void TakeOffWatch(uint32_t microseconds);

// Where the right stick is, -1 to 1, to look around with.
float LookX();
float LookY();

// Both motors, 0 to 1.
void Rumble(float heavy, float light, int milliseconds);

// Reads the controller, moves the world on and draws one picture.
void Frame();

// Plays the recordings on the disc instead of a game, and says how it went. False if there are none.
bool PlayRecordings();

}  // namespace machine
