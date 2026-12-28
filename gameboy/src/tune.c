/* Made by tools/compose.js. Do not edit. */

#include "tune.h"

extern const uint8_t slither_melody[];
extern const uint8_t slither_bars[];
extern const uint8_t wheel_melody[];
extern const uint8_t wheel_second[];
extern const uint8_t wheel_bars[];
extern const uint8_t stairs_melody[];
extern const uint8_t stairs_bass[];
extern const uint8_t stairs_bars[];
extern const uint8_t coil_melody[];
extern const uint8_t coil_second[];
extern const uint8_t coil_bars[];
extern const uint8_t creep_melody[];
extern const uint8_t creep_bars[];
extern const uint8_t higher_melody[];
extern const uint8_t higher_bars[];
extern const uint8_t wild_melody[];
extern const uint8_t wild_second[];
extern const uint8_t wild_bars[];
extern const uint8_t subject_melody[];
extern const uint8_t subject_second[];
extern const uint8_t subject_bass[];
extern const uint8_t subject_bars[];
extern const uint8_t pursuit_melody[];
extern const uint8_t pursuit_second[];
extern const uint8_t pursuit_bass[];
extern const uint8_t pursuit_bars[];
extern const uint8_t descent_melody[];
extern const uint8_t descent_second[];
extern const uint8_t descent_bass[];
extern const uint8_t descent_bars[];
extern const uint8_t daylight_melody[];
extern const uint8_t daylight_second[];
extern const uint8_t daylight_bass[];
extern const uint8_t daylight_bars[];
extern const uint8_t shadows_melody[];
extern const uint8_t shadows_second[];
extern const uint8_t shadows_bass[];
extern const uint8_t shadows_bars[];
extern const uint8_t return_melody[];
extern const uint8_t return_second[];
extern const uint8_t return_bass[];
extern const uint8_t return_bars[];
extern const uint8_t toccata_melody[];
extern const uint8_t toccata_second[];
extern const uint8_t toccata_bass[];
extern const uint8_t toccata_bars[];
extern const uint8_t troubadour_melody[];
extern const uint8_t troubadour_second[];
extern const uint8_t troubadour_bass[];
extern const uint8_t troubadour_bars[];
extern const uint8_t farther_melody[];
extern const uint8_t farther_second[];
extern const uint8_t farther_bass[];
extern const uint8_t farther_bars[];
extern const uint8_t memory_melody[];
extern const uint8_t memory_second[];
extern const uint8_t memory_bass[];
extern const uint8_t memory_bars[];
extern const uint8_t gate_melody[];
extern const uint8_t gate_second[];
extern const uint8_t gate_bars[];
extern const uint8_t funeral_melody[];
extern const uint8_t funeral_second[];
extern const uint8_t funeral_bars[];

const uint8_t basses[][16] = {
    {2, 0, 0, 1, 2, 0, 2, 0, 2, 0, 0, 1, 3, 0, 4, 0},
    {2, 0, 1, 0, 3, 0, 1, 0, 2, 0, 1, 0, 3, 0, 1, 0},
    {2, 0, 0, 0, 0, 0, 0, 1, 2, 0, 0, 0, 0, 0, 0, 1},
};

const uint8_t drums[][16] = {
    {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0},
    {1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1, 0},
    {3, 0, 1, 0, 4, 0, 1, 0, 1, 0, 3, 0, 4, 0, 1, 0},
    {3, 0, 1, 0, 4, 0, 1, 1, 1, 0, 3, 0, 4, 0, 1, 2},
    {3, 0, 0, 0, 1, 0, 0, 0, 4, 0, 0, 0, 1, 0, 0, 0},
    {3, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0},
    {3, 0, 1, 0, 4, 0, 1, 0, 3, 0, 4, 4, 4, 4, 4, 4},
    {3, 0, 0, 0, 0, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0},
    {3, 0, 1, 0, 1, 0, 3, 0, 4, 0, 1, 0, 1, 0, 3, 0},
    {4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4},
    {3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0},
};

const Section sections[] = {
    {slither_melody, 0, 0, slither_bars, 8, 16, 0},
    {wheel_melody, wheel_second, 0, wheel_bars, 8, 16, 6},
    {stairs_melody, 0, stairs_bass, stairs_bars, 8, 16, 0},
    {coil_melody, coil_second, 0, coil_bars, 8, 16, 6},
    {creep_melody, 0, 0, creep_bars, 8, 16, 0},
    {higher_melody, 0, 0, higher_bars, 8, 16, 0},
    {wild_melody, wild_second, 0, wild_bars, 8, 16, 6},
    {subject_melody, subject_second, subject_bass, subject_bars, 11, 16, 8},
    {pursuit_melody, pursuit_second, pursuit_bass, pursuit_bars, 10, 16, 8},
    {descent_melody, descent_second, descent_bass, descent_bars, 11, 16, 8},
    {daylight_melody, daylight_second, daylight_bass, daylight_bars, 13, 16, 8},
    {shadows_melody, shadows_second, shadows_bass, shadows_bars, 9, 16, 8},
    {return_melody, return_second, return_bass, return_bars, 14, 16, 8},
    {toccata_melody, toccata_second, toccata_bass, toccata_bars, 8, 16, 8},
    {troubadour_melody, troubadour_second, troubadour_bass, troubadour_bars, 11, 12, 5},
    {farther_melody, farther_second, farther_bass, farther_bars, 11, 12, 5},
    {memory_melody, memory_second, memory_bass, memory_bars, 9, 12, 5},
    {gate_melody, gate_second, 0, gate_bars, 21, 16, 7},
    {funeral_melody, funeral_second, 0, funeral_bars, 4, 16, 5},
};

const Tune tunes[SONGS] = {
    [SONG_TITLE] = {4, 1, 5, {{13, 4769}, {14, 8190}, {15, 8190}, {16, 8190}}},
    [SONG_A] = {6, 0, 0, {{0, 6757}, {1, 6757}, {0, 6757}, {2, 6757}, {1, 6757}, {3, 6757}}},
    [SONG_B] = {5, 0, 0, {{4, 7239}, {5, 7239}, {6, 7239}, {5, 7239}, {6, 7239}}},
    [SONG_C] = {6, 0, 0, {{7, 7796}, {8, 7796}, {9, 7796}, {10, 7796}, {11, 7796}, {12, 7796}}},
    [SONG_OVER] = {4, 1, 0, {{18, 11261}, {14, 8190}, {15, 8190}, {16, 8190}}},
    [SONG_BEST] = {1, 0, 3, {{17, 6143}}},
};

/* What the voices need for each note from C2. The voice for the bass sounds an octave lower. */
const uint16_t pitches[84] = {
    44, 157, 263, 363, 457, 547, 631, 711, 786, 856, 923, 986, 1046, 1102, 1155, 1205, 1253, 1297, 1339, 1379, 1417, 1452, 1486, 1517,
    1547, 1575, 1602, 1627, 1650, 1673, 1694, 1714, 1732, 1750, 1767, 1783, 1798, 1812, 1825, 1837, 1849, 1860, 1871, 1881, 1890, 1899, 1907, 1915,
    1923, 1930, 1936, 1943, 1949, 1954, 1959, 1964, 1969, 1974, 1978, 1982, 1985, 1989, 1992, 1995, 1998, 2001, 2004, 2006, 2009, 2011, 2013, 2015,
    2017, 2018, 2020, 2022, 2023, 2025, 2026, 2027, 2028, 2029, 2030, 2031,
};
