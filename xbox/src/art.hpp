// Everything there is to see, made when the game starts: stone, scales, apples, a castle by moonlight. Nothing is loaded.

#pragma once

#include <GL/gl.h>
#include <cstdint>
#include <memory>
#include <vector>
#include <xodk.hpp>

#include "game.hpp"

namespace art {

using xodk::math::Vector3;

// A corner of a triangle. The texture's s goes along the tangent, and t along normal x tangent.
struct Vertex {
    Vector3 position;
    Vector3 normal;
    Vector3 tangent;
    float s, t;
    uint8_t warm[4];  // the light of the torches
};

struct Shape {
    std::vector<Vertex> vertices;  // four to a face
};

// --- The mazes. A cell is one unit wide, x goes to the right, y up and z towards the player

constexpr float CELL_X(float x) { return x - 15.5f; }
constexpr float CELL_Z(float y) { return y - 12.5f; }
constexpr float RISE = 3.0f;           // from one maze to the next
constexpr int STAIRS = 3;              // cells from the exit of one to the entrance of the next
constexpr float NEXT_Z = HEIGHT + STAIRS;  // how far away the next one is

enum Kind : uint8_t { FLOOR, WALL, POST, DOORWAY };

struct Torch {
    Vector3 at;
};

// The light that the snake goes into on the stairs, and comes out of again a floor higher: the rows of the same place.
constexpr float LIGHT_OUT = -1.5f, LIGHT_IN = LIGHT_OUT + NEXT_Z;

struct Maze {
    Shape floor, walls;
    Shape above;    // the wall of the next floor, until that one is there itself
    Shape landing;  // the stairs before the entrance, where there is no floor below
    std::vector<Torch> torches;
};

// On the roof there is no way out, and nothing above it.
Maze BuildMaze(const Kind kinds[WIDTH + 2][HEIGHT + 2], bool roof = false);

// How high the ground is in this row, also on the stairs before the first and after the last.
float GroundAt(float row);

// --- The snake's head and an apple, each around its own middle, looking towards -z

Shape BuildHead();
Shape BuildApple();
Shape BuildLeaf();
Shape BuildGate();  // iron bars that fill a doorway, standing on the ground

// --- Pictures

struct Material {
    GLuint colours;
    GLuint relief;  // the normals, and how much it shines in alpha
};

// The stones of a part of the tower. Cutting them takes a second, so it can be done a few rows at a time, while somebody
// plays further down.
constexpr int ZONES = 5;
constexpr int ZoneOf(int maze) { return (maze - 1) * ZONES / MAZES; }

struct Stones {
    Material wall, floor;
};

class Quarry {
public:
    Quarry();
    ~Quarry();
    void Begin(int zone);
    int Zone() const;     // -1 if there is nothing to do
    bool Cut(int steps);  // one step is a row of dots. True when all of it is done
    Stones Take();

private:
    struct Work;
    std::unique_ptr<Work> work;
};

Material MakeScales();
Material MakeAppleSkin();
Material MakePlain(float red, float green, float blue, float shine);

GLuint MakeGlow();     // a soft light, brightest in the middle
GLuint MakeFlame();
GLuint MakeMist();     // clouds that repeat
GLuint MakeMoon();
GLuint MakeSkyline();  // a castle far away, with alpha

// --- Letters: capitals, digits and a few signs, 64 x 64 pixels each and 8 in a row

constexpr int LETTER = 64, LETTERS_ACROSS = 8;
constexpr float LETTER_TOP = 12.0f, LETTER_UNIT = 40.0f / 6.0f, LETTER_LEFT = 18.0f;  // pixels
struct Letters {
    GLuint lines;
    GLuint glow;
};
Letters MakeLetters();
int LetterNumber(char letter);   // -1 for a space
float LetterWidth(char letter);  // in units of a sixth of the height

}  // namespace art
