// The best apple eaters, on the console's hard disk. They are a save like that of any other game, so the dashboard shows
// them and can delete them.

#pragma once

#include <cstdint>

namespace scores {

constexpr int PLACES = 8, NAME = 15;

struct Place {
    char name[NAME + 1];
    int32_t score;  // 0 is an empty place
    int32_t seconds;
};

struct Table {
    Place places[PLACES];
    char last[NAME + 1];  // the name that somebody wrote last
    int32_t music;        // what was chosen while the game was paused
};
extern Table table;

// Without a list on the disk, or with one that is damaged, it is a new one.
void Load();
void Save();

// False when there is no hard disk, or it is full: then the list is only there until the console is turned off.
bool Kept();

// Makes room for this result. Returns its place, or -1 if it is not good enough.
int Enter(int32_t score, int32_t seconds);

}  // namespace scores
