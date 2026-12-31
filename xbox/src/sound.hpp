// What there is to hear. ../tools/sounds.js puts the effects and the music on the disc. The hall that the effects are heard
// in is the reverb of the console's own sound chip.

#pragma once

namespace sound {

enum Effect { BITE, GATE, LATE, CRASH, CLIMB, PERFECT, OVER, TICK, START, EFFECTS };
enum Tune { SILENCE, MOONLIGHT, KING, SLITHER, FUGUE, STORM, NEW_WORLD, TUNES };

bool Start();
void Play(Effect effect, float pitch = 1.0f);
void Music(Tune tune);

// How loud the music is, 0 to 1.
void SetLoudness(float loudness);

}  // namespace sound
