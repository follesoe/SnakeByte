// The pictures on the triangles, worked out dot by dot when the game starts. See art.hpp.

#include <GL/gl.h>
#include <GL/glext.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <memory>
#include <numbers>

#include "art.hpp"

namespace art {

namespace {

using xodk::math::Normalize;

constexpr float PI = std::numbers::pi_v<float>;

float Clamp(float x) { return std::clamp(x, 0.0f, 1.0f); }
float Smooth(float a, float b, float x)
{
    x = Clamp((x - a) / (b - a));
    return x * x * (3.0f - 2.0f * x);
}
float Mix(float a, float b, float t) { return a + (b - a) * t; }
Vector3 Mix(Vector3 a, Vector3 b, float t) { return a + (b - a) * t; }

// A number from 0 to 1 for each pair of whole numbers.
float Dice(int x, int y, int which = 0)
{
    auto h = static_cast<uint32_t>(x) * 374761393u + static_cast<uint32_t>(y) * 668265263u + static_cast<uint32_t>(which) * 2246822519u;
    h = (h ^ (h >> 13)) * 1274126177u;
    return static_cast<float>((h ^ (h >> 16)) & 0xFFFFu) / 65535.0f;
}

// Clouds that fit together again after `repeat`.
float Noise(float x, float y, int repeat, int which)
{
    float fx = std::floor(x), fy = std::floor(y);
    int x0 = static_cast<int>(fx), y0 = static_cast<int>(fy);
    float u = x - fx, v = y - fy;
    u = u * u * (3.0f - 2.0f * u);
    v = v * v * (3.0f - 2.0f * v);
    auto at = [&](int i, int j) { return Dice(((x0 + i) % repeat + repeat) % repeat, ((y0 + j) % repeat + repeat) % repeat, which); };
    return Mix(Mix(at(0, 0), at(1, 0), u), Mix(at(0, 1), at(1, 1), u), v);
}

float Clouds(float x, float y, int repeat, int octaves, int which)
{
    float sum = 0, size = 0.5f;
    for (int i = 0; i < octaves; i++, size *= 0.5f, x *= 2.0f, y *= 2.0f, repeat *= 2)
        sum += size * Noise(x, y, repeat, which + i);
    return sum;
}

// --- Making textures. The GPU's own order is blue, green, red

GLuint NewTexture(bool repeats)
{
    GLuint texture = 0;
    glGenTextures(1, &texture);
    glBindTexture(GL_TEXTURE_2D, texture);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, repeats ? GL_REPEAT : GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, repeats ? GL_REPEAT : GL_CLAMP_TO_EDGE);
    return texture;
}

GLuint MakeTexture(int width, int height, const std::vector<uint8_t> &dots, bool repeats)
{
    GLuint texture = NewTexture(repeats);
    glTexParameteri(GL_TEXTURE_2D, GL_GENERATE_MIPMAP, GL_TRUE);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, width, height, 0, GL_BGRA, GL_UNSIGNED_BYTE, dots.data());
    return texture;
}

void Put(uint8_t *dot, float red, float green, float blue, float alpha)
{
    dot[0] = static_cast<uint8_t>(Clamp(blue) * 255.0f);
    dot[1] = static_cast<uint8_t>(Clamp(green) * 255.0f);
    dot[2] = static_cast<uint8_t>(Clamp(red) * 255.0f);
    dot[3] = static_cast<uint8_t>(Clamp(alpha) * 255.0f);
}

struct Dot {
    Vector3 colour;
    float height;  // in dots
    float shine;
};

// A material that is on its way, one step at a time: the colours row by row, then the texture of them size by size, and the
// same again for the relief.
struct Cutting {
    explicit Cutting(int side) : size(side), heights(static_cast<size_t>(side) * static_cast<size_t>(side)), shines(heights.size()), dots(heights.size() * 4)
    {
        // each size goes to the graphics chip in one step, and is made half as large in the next
        for (int left = side; left > 0; left /= 2)
            half += 2;
        half += side;
    }
    bool Done() const { return step == half * 2; }
    int size, half = 0, step = 0;
    std::vector<float> heights, shines;
    std::vector<uint8_t> dots;
    Material material{};
};

// The texture's size number `level`, or the next one from it
void CutSize(Cutting &cutting, GLuint &texture, int level, bool shrink)
{
    const int side = cutting.size >> level;
    auto &dots = cutting.dots;
    if (shrink) {
        const size_t wide = static_cast<size_t>(side) * 4;
        for (size_t y = 0, to = 0; y + 1 < static_cast<size_t>(side); y += 2) {
            for (size_t x = 0; x < wide; x += 8) {
                for (size_t part = x; part < x + 4; part++, to++) {
                    size_t i = y * wide + part;
                    dots[to] = static_cast<uint8_t>((dots[i] + dots[i + 4] + dots[i + wide] + dots[i + wide + 4] + 2) / 4);
                }
            }
        }
        return;
    }
    if (level == 0)
        texture = NewTexture(true);
    glBindTexture(GL_TEXTURE_2D, texture);
    glTexImage2D(GL_TEXTURE_2D, level, GL_RGBA8, side, side, 0, GL_BGRA, GL_UNSIGNED_BYTE, dots.data());
}

// Does so many steps. Asks for every dot, and turns the heights into slopes. True when all of it is done.
template <typename At>
bool Cut(Cutting &cutting, int steps, At at)
{
    const int size = cutting.size;
    auto place = [size](int x, int y) { return static_cast<size_t>(((y + size) % size) * size + (x + size) % size); };
    auto height = [&](int x, int y) { return cutting.heights[place(x, y)]; };
    for (; steps > 0 && !cutting.Done(); steps--, cutting.step++) {
        const bool colours = cutting.step < cutting.half;
        const int y = cutting.step % cutting.half;
        if (y >= size) {
            CutSize(cutting, colours ? cutting.material.colours : cutting.material.relief, (y - size) / 2, (y - size) % 2 != 0);
            continue;
        }
        for (int x = 0; x < size; x++) {
            size_t i = place(x, y);
            if (colours) {
                Dot dot = at(x, y);
                cutting.heights[i] = dot.height;
                cutting.shines[i] = dot.shine;
                Put(&cutting.dots[i * 4], dot.colour.x, dot.colour.y, dot.colour.z, 1.0f);
            } else {
                Vector3 normal = Normalize(Vector3{(height(x - 1, y) - height(x + 1, y)) * 0.5f, (height(x, y - 1) - height(x, y + 1)) * 0.5f, 1.0f});
                Put(&cutting.dots[i * 4], normal.x * 0.5f + 0.502f, normal.y * 0.5f + 0.502f, normal.z * 0.5f + 0.502f, cutting.shines[i]);
            }
        }
    }
    return cutting.Done();
}

template <typename At>
Material MakeMaterial(int size, At at)
{
    Cutting cutting(size);
    Cut(cutting, cutting.half * 2, at);
    return cutting.material;
}

constexpr int SIZE = 256;
constexpr int CELL = SIZE / 4;  // four cells of the maze on a side

// --- Stone. The tower has five parts, and each was built by somebody else. The walls are always pale and the floors dark,
// and there is one block of the wall for each cell, so that a maze is as easy to read at the top as it is at the bottom.

struct Look {
    Vector3 wall[2], floor[2];  // the colours are somewhere between these
    float moss;                 // how much of it there is on the walls
    float polish;               // how smooth the floor is
};
constexpr Look LOOKS[ZONES] = {
    // pale stone and worn flagstones
    {{{0.80f, 0.79f, 0.82f}, {0.92f, 0.86f, 0.74f}}, {{0.20f, 0.23f, 0.31f}, {0.24f, 0.235f, 0.27f}}, 0.0f, 0.0f},
    // sandstone and bricks
    {{{0.95f, 0.79f, 0.58f}, {0.90f, 0.71f, 0.52f}}, {{0.33f, 0.215f, 0.175f}, {0.265f, 0.185f, 0.17f}}, 0.0f, 0.0f},
    // where it is damp: moss and cobbles
    {{{0.72f, 0.79f, 0.80f}, {0.82f, 0.83f, 0.75f}}, {{0.185f, 0.25f, 0.285f}, {0.235f, 0.275f, 0.27f}}, 1.0f, 0.25f},
    // the great halls, with tiles
    {{{0.76f, 0.72f, 0.88f}, {0.86f, 0.77f, 0.84f}}, {{0.255f, 0.235f, 0.33f}, {0.185f, 0.18f, 0.265f}}, 0.0f, 0.55f},
    // marble, near the moon
    {{{0.90f, 0.93f, 1.00f}, {0.97f, 0.96f, 0.95f}}, {{0.175f, 0.20f, 0.305f}, {0.195f, 0.215f, 0.315f}}, 0.0f, 0.75f},
};

float Of(int x, int size) { return static_cast<float>(x) / static_cast<float>(size); }

// Pale, smooth blocks, one to a cell
Dot WallDot(int zone, int x, int y)
{
    const Look &look = LOOKS[zone];
    int column = x / CELL, row = y / CELL;
    float u = static_cast<float>(x % CELL) + 0.5f, v = static_cast<float>(y % CELL) + 0.5f;
    float edge = std::min({u, v, CELL - u, CELL - v});
    float grain = Clouds(Of(x, 16), Of(y, 16), 16, 4, 11);
    float stain = Clouds(Of(x, 64), Of(y, 64), 4, 3, 31);
    float joint = Smooth(0.6f, 3.4f, edge + (grain - 0.5f) * 3.0f);
    float tone = 0.78f + 0.13f * Dice(column, row, 3) + (grain - 0.5f) * 0.28f - Smooth(0.45f, 0.75f, stain) * 0.14f;
    float pit = Smooth(0.68f, 0.78f, Clouds(Of(x, 8), Of(y, 8), 32, 2, 51));
    float height = joint * 2.6f + grain * 3.2f - pit * 1.4f, shine = 0.6f + grain * 0.6f;
    Vector3 colour = Mix(look.wall[0], look.wall[1], Dice(column, row, 4));
    if (zone == 1) {
        // the sand still lies in the layers that the sea left
        float layer = Clouds(Of(x, 64), Of(y, 6) + stain * 1.6f, 128, 2, 201);
        tone += (layer - 0.4f) * 0.22f;
        height += layer * 1.6f;
    }
    if (zone == 3) {
        // a frame around each block, cut with a chisel
        float groove = Smooth(2.4f, 0.8f, std::fabs(edge - 9.0f));
        tone *= 1.0f - 0.24f * groove;
        height -= groove * 1.8f;
    }
    if (zone == 4) {
        // smooth, with dark veins
        float vein = std::fabs(Clouds(Of(x, 64) + grain * 0.35f, Of(y, 64), 4, 4, 211) - 0.47f);
        float dark = Smooth(0.050f, 0.0f, vein);
        colour = Mix(colour, Vector3{0.52f, 0.58f, 0.74f}, dark * 0.65f);
        tone = Mix(tone, 0.90f, 0.45f);
        height = joint * 2.6f + grain * 0.9f - dark * 0.5f;
        shine = 1.5f;
        pit = 0;
    }
    tone = tone * Mix(0.38f, 1.0f, joint) - pit * 0.12f;
    colour = colour * tone;
    if (look.moss > 0) {
        float moss = Smooth(0.44f, 0.60f, Clouds(Of(x, 32), Of(y, 32), 8, 4, 221) + (1.0f - Smooth(0.0f, 12.0f, edge)) * 0.16f) * look.moss;
        colour = Mix(colour, Vector3{0.36f, 0.43f, 0.33f} * (0.55f + 0.8f * grain), moss * 0.42f);
        height += moss * grain * 2.0f;
        shine *= 1.0f - 0.7f * moss;
    }
    return Dot{colour, height, 0.32f * joint * shine};
}

// How far it is from the edge of the stone that this dot is on, in dots, which stone it is, and where on it.
struct Stone {
    float edge;
    int number;
    float u, v;
    bool other;  // a stone of the second colour
};

// Flagstones. Some of them are two or four smaller ones
Stone Flagstone(int column, int row, float u, float v)
{
    float edge = std::min({u, v, CELL - u, CELL - v});
    int part = 0;
    float cut = Dice(column, row, 21);
    constexpr float MIDDLE = CELL * 0.5f;
    if (cut < 0.24f) {
        edge = std::min(edge, std::fabs(u - MIDDLE));
        part = u > MIDDLE ? 1 : 0;
    }
    if (cut > 0.12f && cut < 0.42f) {
        edge = std::min(edge, std::fabs(v - MIDDLE));
        part += v > MIDDLE ? 2 : 0;
    }
    return {edge, column * 4 + part + row * 64, u, v, false};
}

// Bricks that lie across each other like the bones of a herring: four of them for each two by two cells of 16 dots
Stone Brick(int x, int y)
{
    constexpr int WIDE = CELL / 4;
    int column = x / WIDE, row = y / WIDE;
    // along the row, or down the column, and which half of the brick
    int turn = ((column - row) % 4 + 4) % 4;
    bool lying = turn < 2;
    float u = static_cast<float>(x % WIDE) + 0.5f, v = static_cast<float>(y % WIDE) + 0.5f;
    int first = lying ? column - turn : row - (3 - turn);
    float along = lying ? u + static_cast<float>(turn * WIDE) : v + static_cast<float>((3 - turn) * WIDE), across = lying ? v : u;
    float edge = std::min({along, across, 2.0f * WIDE - along, WIDE - across});
    constexpr int ROUND = SIZE / WIDE;
    int number = (lying ? 0 : 1000) + ((first % ROUND + ROUND) % ROUND) * 20 + (lying ? row : column);
    return {edge, number, along, across, false};
}

// Round stones from a river, each somewhere in its own square
Stone Cobble(int x, int y)
{
    constexpr int ROUND = 10;
    constexpr float WIDE = static_cast<float>(SIZE) / ROUND;
    float px = (static_cast<float>(x) + 0.5f) / WIDE, py = (static_cast<float>(y) + 0.5f) / WIDE;
    int column = static_cast<int>(px), row = static_cast<int>(py);
    float nearest = 100, second = 100;
    Stone stone{};
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            int a = (column + i + ROUND) % ROUND, b = (row + j + ROUND) % ROUND;
            float dx = static_cast<float>(column + i) + 0.22f + 0.56f * Dice(a, b, 231) - px;
            float dy = static_cast<float>(row + j) + 0.22f + 0.56f * Dice(a, b, 232) - py;
            float far = std::sqrt(dx * dx + dy * dy);
            if (far < nearest) {
                second = nearest;
                nearest = far;
                stone = {0, a * ROUND + b, -dx * WIDE, -dy * WIDE, false};
            } else {
                second = std::min(second, far);
            }
        }
    }
    stone.edge = (second - nearest) * 0.5f * WIDE;
    return stone;
}

// Dark stones, worn and cracked
Dot FloorDot(int zone, int x, int y)
{
    const Look &look = LOOKS[zone];
    int column = x / CELL, row = y / CELL;
    float u = static_cast<float>(x % CELL) + 0.5f, v = static_cast<float>(y % CELL) + 0.5f;
    Stone stone{};
    float gap = 3.6f, round = 0.0f, inlay = 0.0f;
    if (zone == 1) {
        stone = Brick(x, y);
        gap = 2.6f;
    } else if (zone == 2) {
        stone = Cobble(x, y);
        round = 3.4f * Smooth(0.0f, 8.0f, stone.edge);
    } else if (zone == 3) {
        // two by two tiles for each cell, in two colours
        constexpr int TILE = CELL / 2;
        float s = static_cast<float>(x % TILE) + 0.5f, t = static_cast<float>(y % TILE) + 0.5f;
        stone = {std::min({s, t, TILE - s, TILE - t}), x / TILE * 8 + y / TILE, s, t, ((x / TILE + y / TILE) & 1) != 0};
        gap = 2.2f;
    } else if (zone == 4) {
        // a slab for each cell, with a square in it that stands on its corner, and brass around that
        float diamond = CELL * 0.34f - (std::fabs(u - CELL * 0.5f) + std::fabs(v - CELL * 0.5f));
        inlay = Smooth(1.9f, 0.9f, std::fabs(diamond));
        stone = {std::min({u, v, CELL - u, CELL - v}), column * 4 + row * 64, u, v, diamond > 0};
        gap = 2.4f;
    } else {
        stone = Flagstone(column, row, u, v);
    }
    float grain = Clouds(Of(x, 16), Of(y, 16), 16, 4, 61);
    float wide = Clouds(Of(x, 64), Of(y, 64), 4, 3, 71);
    float rough = 1.0f - look.polish;
    float joint = Smooth(0.2f + 0.6f * rough, gap, stone.edge + (grain - 0.5f) * 4.0f * rough);
    float crack = zone != 2 && Dice(column, row, 22) > 0.82f ? Smooth(0.9f, 0.0f, std::fabs(Clouds(Of(x, 32), Of(y, 32), 8, 3, 81) - 0.45f) * 40.0f) : 0.0f;
    crack *= rough;
    const int a = stone.number % 64, b = stone.number / 64;
    float tone = 0.62f + 0.16f * Dice(a, b, 23) + (grain - 0.5f) * 0.34f * (0.4f + 0.6f * rough);
    tone *= Mix(0.42f, 1.0f, joint) * (1.0f - 0.35f * crack);
    float between = zone >= 3 ? (stone.other ? 1.0f : 0.0f) : zone == 0 ? Dice(column, row, 24) : Dice(a, b, 24);
    Vector3 colour = Mix(look.floor[0], look.floor[1], between) * tone;
    if (zone == 4) {
        if (stone.other)
            colour = colour * 1.24f;
        colour = Mix(colour, Vector3{0.42f, 0.34f, 0.17f} * (0.7f + 0.4f * grain), inlay * 0.8f);
    }
    // moss where the damp stays
    float moss = Smooth(0.52f, 0.68f, wide) * (1.0f - 0.6f * joint) * (zone >= 3 ? 0.25f : 1.0f);
    colour = Mix(colour, Vector3{0.08f, 0.15f, 0.08f}, moss * 0.7f);
    float tilt = ((Dice(a, b, 25) - 0.5f) * stone.u + (Dice(a, b, 26) - 0.5f) * stone.v) * 0.05f * (0.25f + 0.75f * rough);
    float shine = joint * Mix(0.25f + 0.75f * grain, 0.8f, look.polish) * (1.0f - moss);
    return Dot{colour, joint * 1.7f + round + grain * 2.4f * (0.25f + 0.75f * rough) + tilt - crack * 0.9f, shine};
}

}  // namespace

struct Quarry::Work {
    int zone;
    Cutting wall{SIZE}, floor{SIZE};
};

Quarry::Quarry() = default;
Quarry::~Quarry() = default;

void Quarry::Begin(int zone)
{
    if (work != nullptr) {
        // nobody wants the other ones any more
        for (const Material &material : {work->wall.material, work->floor.material}) {
            glDeleteTextures(1, &material.colours);
            glDeleteTextures(1, &material.relief);
        }
    }
    work = std::make_unique<Work>(Work{.zone = zone});
}

int Quarry::Zone() const
{
    return work != nullptr ? work->zone : -1;
}

bool Quarry::Cut(int steps)
{
    if (work == nullptr)
        return false;
    const int zone = work->zone;
    if (!work->wall.Done()) {
        art::Cut(work->wall, steps, [zone](int x, int y) { return WallDot(zone, x, y); });
        return false;
    }
    return art::Cut(work->floor, steps, [zone](int x, int y) { return FloorDot(zone, x, y); });
}

Stones Quarry::Take()
{
    Stones stones{work->wall.material, work->floor.material};
    work.reset();
    return stones;
}

// Two cells of the snake from the left to the right, and all the way around it from the bottom to the top: the back is
// at both edges, and the belly in the middle
Material MakeScales()
{
    constexpr float ALONG = 16.0f, AROUND = 14.0f;  // so many scales
    return MakeMaterial(SIZE, [](int x, int y) {
        float s = (static_cast<float>(x) + 0.5f) / SIZE, t = (static_cast<float>(y) + 0.5f) / SIZE;
        // the scale in front lies on top of the one behind, and every other row is moved by half of one
        float best = -1, u = 0, v = 0;
        int which = 0;
        for (int row = -1; row <= 2; row++) {
            float place = s * ALONG;
            float line = std::floor(place) + static_cast<float>(row);
            float shift = (static_cast<int>(line) & 1) != 0 ? 0.5f : 0.0f;
            float across = t * AROUND + shift;
            float du = (place - line) / 1.55f, dv = (across - std::floor(across) - 0.5f) * 1.9f;
            float inside = 1.0f - du * du - dv * dv;
            if (inside > 0 && du > -0.72f && (best < 0 || row > which)) {
                best = inside;
                u = du;
                v = dv;
                which = row;
            }
        }
        float raised = best > 0 ? std::sqrt(best) : 0.0f;
        float back = std::fabs(t - 0.5f) * 2.0f;  // 1 on the back, 0 on the belly
        // diamonds along the back, as on an adder
        float wave = std::fabs(std::fmod(s * 2.0f, 1.0f) - 0.5f) * 2.0f;
        float diamond = Smooth(0.06f, -0.06f, (1.0f - back) - 0.10f - 0.20f * wave);
        float rim = Smooth(0.13f, 0.20f, std::fabs((1.0f - back) - 0.14f - 0.20f * wave));
        Vector3 colour = Mix(Vector3{0.30f, 0.86f, 0.16f}, Vector3{0.05f, 0.40f, 0.10f}, diamond);
        colour = Mix(Vector3{0.80f, 0.95f, 0.30f}, colour, rim);
        colour = Mix(Vector3{0.86f, 0.88f, 0.52f}, colour, Smooth(0.22f, 0.45f, back));
        colour = colour * (0.42f + 0.62f * raised) * (0.94f + 0.12f * Dice(static_cast<int>(s * ALONG), static_cast<int>(t * AROUND), 91));
        return Dot{colour, raised * 7.0f + u * 1.2f - std::fabs(v) * 0.2f, 0.35f + 0.65f * raised};
    });
}

Material MakeAppleSkin()
{
    return MakeMaterial(128, [](int x, int y) {
        float s = static_cast<float>(x) / 128.0f, t = static_cast<float>(y) / 128.0f;
        float streaks = Clouds(s * 32.0f, t * 4.0f, 32, 3, 101);
        float dots = Smooth(0.80f, 0.90f, Noise(s * 48.0f, t * 32.0f, 48, 111));
        Vector3 colour = Mix(Vector3{0.72f, 0.03f, 0.05f}, Vector3{1.0f, 0.18f, 0.08f}, Smooth(0.3f, 0.6f, streaks));
        colour = Mix(colour, Vector3{0.85f, 0.75f, 0.20f}, Smooth(0.84f, 1.0f, t) * 0.7f + dots * 0.12f);
        return Dot{colour, 0.0f, 1.0f};
    });
}

Material MakePlain(float red, float green, float blue, float shine)
{
    return MakeMaterial(8, [=](int, int) { return Dot{{red, green, blue}, 0.0f, shine}; });
}

namespace {

template <typename At>
GLuint MakePicture(int width, int height, bool repeats, At at)
{
    std::vector<uint8_t> dots(static_cast<size_t>(width) * static_cast<size_t>(height) * 4);
    for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
            xodk::math::Vector4 colour = at((static_cast<float>(x) + 0.5f) / static_cast<float>(width), (static_cast<float>(y) + 0.5f) / static_cast<float>(height));
            Put(&dots[(static_cast<size_t>(y) * static_cast<size_t>(width) + static_cast<size_t>(x)) * 4], colour.x, colour.y, colour.z, colour.w);
        }
    }
    return MakeTexture(width, height, dots, repeats);
}

}  // namespace

GLuint MakeGlow()
{
    return MakePicture(64, 64, false, [](float s, float t) {
        float far = std::hypot(s - 0.5f, t - 0.5f) * 2.0f;
        float light = std::pow(Clamp(1.0f - far), 2.2f);
        return xodk::math::Vector4{light, light, light, light};
    });
}

GLuint MakeFlame()
{
    return MakePicture(64, 128, false, [](float s, float t) {
        // a drop, wide below and pointed above, with a hot heart
        float wide = 0.40f * std::pow(std::sin(PI * std::pow(Clamp(t * 0.97f + 0.02f), 0.55f)), 0.8f);
        float bend = (Clouds(t * 3.0f, 0.5f, 64, 3, 121) - 0.45f) * 0.35f * t;
        float across = std::fabs(s - 0.5f - bend) / (wide + 0.001f);
        float body = Clamp(1.0f - across * across) * Smooth(0.0f, 0.10f, t) * Smooth(1.0f, 0.75f, t);
        float heart = Clamp(1.0f - across * 1.7f) * Smooth(0.75f, 0.1f, t);
        return xodk::math::Vector4{body, body * (0.36f + 0.5f * heart), body * (0.05f + 0.55f * heart * heart), body};
    });
}

GLuint MakeMist()
{
    return MakePicture(128, 128, true, [](float s, float t) {
        float cloud = Smooth(0.25f, 0.75f, Clouds(s * 4.0f, t * 4.0f, 4, 4, 131));
        return xodk::math::Vector4{cloud, cloud, cloud, cloud};
    });
}

GLuint MakeMoon()
{
    return MakePicture(256, 256, false, [](float s, float t) {
        float x = (s - 0.5f) * 2.0f, y = (t - 0.5f) * 2.0f;
        float far = std::hypot(x, y);
        constexpr float EDGE = 0.55f;
        float disc = Smooth(EDGE + 0.008f, EDGE - 0.008f, far);
        float seas = Smooth(0.42f, 0.62f, Clouds(s * 7.0f + 3.0f, t * 7.0f, 64, 4, 141));
        float tone = 1.0f - 0.26f * seas - 0.18f * Smooth(0.3f, EDGE, far);
        float halo = std::pow(Clamp(1.0f - (far - EDGE) / (1.0f - EDGE)), 3.0f) * 0.42f * (1.0f - disc);
        return xodk::math::Vector4{disc * tone * 0.98f + halo * 0.45f, disc * tone * 0.97f + halo * 0.60f, disc * tone * 0.86f + halo * 0.95f, disc + halo};
    });
}

GLuint MakeSkyline()
{
    struct Tower {
        float x, wide, top, roof;
    };
    static const Tower TOWERS[] = {{0.50f, 0.050f, 0.70f, 0.26f}, {0.41f, 0.034f, 0.56f, 0.18f}, {0.59f, 0.036f, 0.60f, 0.20f},
                                   {0.33f, 0.030f, 0.42f, 0.15f}, {0.67f, 0.028f, 0.44f, 0.16f}, {0.25f, 0.034f, 0.34f, 0.0f},
                                   {0.75f, 0.036f, 0.33f, 0.0f},  {0.17f, 0.024f, 0.24f, 0.11f}, {0.84f, 0.024f, 0.23f, 0.12f}};
    return MakePicture(512, 256, false, [](float s, float t) {
        float inside = 0.0f, light = 0.0f;
        auto teeth = [s](float every) { return std::fmod(s * every, 1.0f) < 0.55f ? 0.022f : 0.0f; };
        // hills, and the walls between the towers
        float hill = 0.10f + 0.12f * std::exp(-(s - 0.5f) * (s - 0.5f) * 14.0f) + 0.05f * Clouds(s * 8.0f, 0.3f, 64, 4, 151);
        if (t < hill)
            inside = 1.0f;
        if (std::fabs(s - 0.5f) < 0.17f && t < 0.36f + teeth(90.0f))
            inside = 1.0f;
        if (std::fabs(s - 0.5f) < 0.33f && t < 0.22f + teeth(90.0f))
            inside = 1.0f;
        for (const Tower &tower : TOWERS) {
            float across = std::fabs(s - tower.x);
            float crown = tower.top - 0.045f;
            if (across < tower.wide * 0.5f && t < tower.top)
                inside = 1.0f;
            if (across < tower.wide * 0.66f && t > crown && t < tower.top + (tower.roof == 0.0f ? teeth(120.0f) : 0.0f))
                inside = 1.0f;
            if (tower.roof > 0.0f && t >= tower.top && across < tower.wide * 0.72f * (1.0f - (t - tower.top) / tower.roof))
                inside = 1.0f;
            // a window or two are lit
            for (int floor = 0; floor < 5; floor++) {
                float high = tower.top - 0.10f - 0.075f * static_cast<float>(floor);
                if (Dice(static_cast<int>(tower.x * 100.0f), floor, 161) > 0.45f && across < 0.0045f && std::fabs(t - high) < 0.014f && high > 0.2f)
                    light = 1.0f;
            }
        }
        return xodk::math::Vector4{light * 1.0f, light * 0.72f, light * 0.25f, inside};
    });
}

// --- Letters, drawn as lines on a grid of 4 x 6. Two digits are a point, and a comma lifts the pen

namespace {

const char *const LINES[] = {
    "060110304146,0343", "00063645443303,3342413000", "4130100105163645", "00063645413000", "40000646,0333", "400006,0333",
    "4130100105163645434323", "0006,4046,0343", "0006", "4045361605", "0006,400346", "000646", "0600234046", "06004640",
    "100105163645413010", "06003041423303", "100105163645413010,2446", "06003041423303,2346", "4130100102133344453616 05", "0040,2026",
    "000516364540", "002640", "0006234640", "0046,4006", "002340,2326", "00400646",
    "100105163645413010", "112026", "01103041420646", "01103041423313,334445361605", "36300444", "400003334445361605",
    "41301001051636454433 03", "00402326", "103041423313020110,1304051636454433", "0516364541301001021343",
    "0333", "2526", "2122,2526", "2125,0343", "2024,2626", "4612112031320405162644", "2021", "4006",
    "100105163645413010,3222132434", "311335", "113315",
};
const char SIGNS[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-.:+!&'/@<>";  // @ is the c in a circle

float ToLine(float x, float y, float x0, float y0, float x1, float y1)
{
    float dx = x1 - x0, dy = y1 - y0;
    float length = dx * dx + dy * dy;
    float t = length > 0 ? std::clamp(((x - x0) * dx + (y - y0) * dy) / length, 0.0f, 1.0f) : 0.0f;
    return std::hypot(x - x0 - dx * t, y - y0 - dy * t);
}

}  // namespace

int LetterNumber(char letter)
{
    const char *at = letter == ' ' ? nullptr : std::strchr(SIGNS, letter);
    return at == nullptr || *at == 0 ? -1 : static_cast<int>(at - SIGNS);
}

float LetterWidth(char letter)
{
    int number = LetterNumber(letter);
    if (number < 0)
        return 2.6f;
    // digits are all as wide as each other, so that a score does not shake
    if (letter >= '0' && letter <= '9')
        return 4.0f;
    float width = 0;
    int digit = 0;
    for (const char *c = LINES[number]; *c != 0; c++) {
        if (*c < '0' || *c > '9')
            continue;
        if (digit++ % 2 == 0)
            width = std::max(width, static_cast<float>(*c - '0'));
    }
    return width;
}

Letters MakeLetters()
{
    constexpr int WIDE = LETTER * LETTERS_ACROSS, HIGH = 512;
    std::vector<uint8_t> lines(static_cast<size_t>(WIDE) * HIGH), glow(lines.size());
    for (int number = 0; SIGNS[number] != 0; number++) {
        // the pen's way as pairs of points
        std::vector<std::array<float, 4>> strokes;
        float px = 0, py = 0;
        bool down = false;
        int first = -1;
        for (const char *c = LINES[number]; *c != 0; c++) {
            if (*c == ',')
                down = false;
            if (*c < '0' || *c > '9')
                continue;
            if (first < 0) {
                first = *c - '0';
                continue;
            }
            float x = LETTER_LEFT + static_cast<float>(first) * LETTER_UNIT, y = LETTER_TOP + static_cast<float>(*c - '0') * LETTER_UNIT;
            if (down)
                strokes.push_back({px, py, x, y});
            px = x;
            py = y;
            down = true;
            first = -1;
        }
        int left = number % LETTERS_ACROSS * LETTER, top = number / LETTERS_ACROSS * LETTER;
        for (int y = 0; y < LETTER; y++) {
            for (int x = 0; x < LETTER; x++) {
                float far = 1000;
                for (const auto &stroke : strokes)
                    far = std::min(far, ToLine(static_cast<float>(x) + 0.5f, static_cast<float>(y) + 0.5f, stroke[0], stroke[1], stroke[2], stroke[3]));
                size_t i = static_cast<size_t>(top + y) * WIDE + static_cast<size_t>(left + x);
                lines[i] = static_cast<uint8_t>(255.0f * Clamp(3.6f - far));
                // it has to be dark before the next letter begins
                float room = Smooth(0.0f, 7.0f, static_cast<float>(std::min({x, y, LETTER - 1 - x, LETTER - 1 - y})));
                glow[i] = static_cast<uint8_t>(255.0f * Clamp(std::exp(-std::max(0.0f, far - 2.0f) * 0.20f) * room));
            }
        }
    }
    Letters letters{};
    GLuint *const textures[2] = {&letters.lines, &letters.glow};
    const std::vector<uint8_t> *const dots[2] = {&lines, &glow};
    for (int i = 0; i < 2; i++) {
        glGenTextures(1, textures[i]);
        glBindTexture(GL_TEXTURE_2D, *textures[i]);
        glTexParameteri(GL_TEXTURE_2D, GL_GENERATE_MIPMAP, GL_TRUE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_ALPHA, WIDE, HIGH, 0, GL_ALPHA, GL_UNSIGNED_BYTE, dots[i]->data());
        glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
    }
    return letters;
}

}  // namespace art
