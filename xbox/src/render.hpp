// Draws the castle with what the graphics chip of the Xbox is good at: light worked out for every dot from the relief of
// the stones, shadows from the moon, and a glow around everything that is a light itself.

#pragma once

#include <vector>
#include <xodk.hpp>

#include "art.hpp"

namespace render {

using xodk::math::Matrix4;
using xodk::math::Vector3;

// A slice through the snake.
struct Ring {
    Vector3 at, forward;
    float radius;
    float along;  // cells from the beginning of its way, for the scales
};

struct Apple {
    Vector3 at;
    float size, turn;
};

struct Spark {
    Vector3 at, colour;
    float size;
};

// Shows the way to something that is not in the picture, on the ground around the snake's head.
struct Pointer {
    Vector3 at, forward, colour;
};

struct Scene {
    Vector3 eye, target;
    float view = 0.5f;  // up and down, in radians
    float seconds = 0;
    int maze = 0;       // which of the two there is room for
    float apart = 0;    // 1 when the one before is to be seen as well
    bool snake = false;
    bool headHidden = false;  // in the light on the stairs
    std::vector<Ring> rings;
    Matrix4 head;
    float tongue = 0;
    std::vector<Apple> apples;
    std::vector<Spark> sparks;
    std::vector<Pointer> pointers;
    Vector3 lantern, lanternColour;
    float reach = 6;    // of the lantern
    float shutIn = 0, shutOut = 1;    // how far the bars of the entrance and the exit are up
    float lightIn = 0, lightOut = 0;  // how bright it is behind them
    float sky = 0;      // how much of the title's sky there is
    float above = 0;    // how high the snake is above the castle in that sky
    float moon = 1;
    float dark = 0;     // 1 is black
    Vector3 tint{1, 1, 1};
};

bool Start();
int Width();
int Height();

// Puts a maze where Scene::maze finds it, with the stones of its part of the tower, and those of the maze above it.
void SetMaze(int which, const art::Maze &maze, int zone, int zoneAbove);

// Cuts some of the stones for a part of the tower, so that they are there when the snake is.
void Prepare(int zone);

void Draw(const Scene &scene);
// Where a point of the scene that was drawn last is on the screen, in units of a 720th of its height.
bool Project(Vector3 point, float &x, float &y);

// --- On top of the picture. Everything is in 720ths of the height, from the upper left corner

float Across();  // how wide the screen is in those
enum class Align { LEFT, MIDDLE, RIGHT };
void Text(float x, float y, float size, Vector3 colour, float alpha, const char *text, Align align = Align::LEFT);
float TextWidth(float size, const char *text);

struct Box {
    float x0, y0, x1, y1;
    Vector3 colour;
    float alpha;
};
void Boxes(const Box *boxes, int count);

// A small map, one dot for each cell. The dots are 32 x 32.
void SetMap(const uint8_t *dots);
void Map(float x, float y, float cell, Vector3 colour, float alpha);

void Bar(float x0, float y0, float x1, float y1, Vector3 colour, float alpha);

// Dark glass with a thin line of light around it.
void Glass(float x0, float y0, float x1, float y1, Vector3 colour, float alpha);

// A line with a soft edge and some glow.
void Line(float x0, float y0, float x1, float y1, float wide, Vector3 colour, float alpha);

// Part of a circle, from the top to the right. 1 is all the way around.
void Arc(float x, float y, float radius, float wide, float until, Vector3 colour, float alpha);

// One of the apples from the maze, `size` high.
void Fruit(float x, float y, float size, float turn);

void Show();

}  // namespace render
