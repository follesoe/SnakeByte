// The mazes and the things in them as triangles. See art.hpp.

#include <algorithm>
#include <cmath>
#include <numbers>

#include "art.hpp"

namespace art {

namespace {

using xodk::math::Cross;
using xodk::math::Dot;
using xodk::math::Length;
using xodk::math::Normalize;

constexpr float TURN = 2.0f * std::numbers::pi_v<float>;
constexpr float DEEP = -16.0f;  // where the walls of the tower disappear in the mist
constexpr float BEVEL = 0.09f;
constexpr float TEXTURE_CELLS = 4.0f;

constexpr Vector3 UP{0, 1, 0}, NORTH{0, 0, -1}, SOUTH{0, 0, 1}, WEST{-1, 0, 0}, EAST{1, 0, 0};

class Mason {
public:
    explicit Mason(const std::vector<Torch> &torches) : torches(torches) {}

    // Where the stones are laid from. A part of the next floor has to look the same as when that one is there.
    Vector3 origin{0, 0, 0};

    // A face with its corners anticlockwise. The stones lie still in the world, so that faces fit together.
    void Face(Shape &shape, Vector3 a, Vector3 b, Vector3 c, Vector3 d, Vector3 normal, Vector3 tangent) const
    {
        Vector3 up = Cross(normal, tangent);
        for (Vector3 at : {a, b, c, d}) {
            Vector3 there = at - origin;
            Vertex vertex{at, normal, tangent, Dot(there, tangent) / TEXTURE_CELLS, Dot(there, up) / TEXTURE_CELLS, {}};
            Warm(vertex);
            shape.vertices.push_back(vertex);
        }
    }

    // A face that stands: from the left to the right as seen from outside.
    void Side(Shape &shape, Vector3 left, Vector3 right, float bottom, float top, Vector3 normal) const
    {
        if (top <= bottom)
            return;
        Vector3 tangent = Normalize(right - left);
        Face(shape, {left.x, bottom, left.z}, {right.x, bottom, right.z}, {right.x, top, right.z}, {left.x, top, left.z}, normal, tangent);
    }

    // A block with a bevel around its top. Each side begins at the height of what is next to it: north, west, south, east.
    void Block(Shape &shape, float x0, float z0, float x1, float z1, float top, const float beside[4]) const
    {
        bool open[4];
        for (int i = 0; i < 4; i++)
            open[i] = beside[i] < top - 0.01f;
        float in[4];
        for (int i = 0; i < 4; i++)
            in[i] = open[i] ? BEVEL : 0.0f;
        float edge = top - BEVEL;
        Vector3 nw{x0 + in[1], top, z0 + in[0]}, ne{x1 - in[3], top, z0 + in[0]};
        Vector3 sw{x0 + in[1], top, z1 - in[2]}, se{x1 - in[3], top, z1 - in[2]};
        Face(shape, sw, se, ne, nw, UP, EAST);
        const Vector3 normals[4] = {NORTH, WEST, SOUTH, EAST};
        const Vector3 lefts[4] = {{x1, 0, z0}, {x0, 0, z0}, {x0, 0, z1}, {x1, 0, z1}};
        const Vector3 rights[4] = {{x0, 0, z0}, {x0, 0, z1}, {x1, 0, z1}, {x1, 0, z0}};
        const Vector3 innerLefts[4] = {ne, nw, sw, se};
        const Vector3 innerRights[4] = {nw, sw, se, ne};
        for (int i = 0; i < 4; i++) {
            if (!open[i])
                continue;
            Vector3 left = lefts[i], right = rights[i];
            Side(shape, left, right, beside[i], edge, normals[i]);
            Face(shape, {left.x, edge, left.z}, {right.x, edge, right.z}, innerRights[i], innerLefts[i], Normalize(normals[i] + UP), Normalize(right - left));
        }
    }

private:
    const std::vector<Torch> &torches;

    void Warm(Vertex &vertex) const
    {
        constexpr float REACH = 7.5f;
        float light = 0;
        for (const Torch &torch : torches) {
            Vector3 to = torch.at - vertex.position;
            float far = Length(to);
            float near = std::max(0.0f, 1.0f - far / REACH);
            light += near * near * std::max(0.0f, 0.25f + 0.75f * Dot(vertex.normal, to) / (far + 0.01f)) * 1.5f;
        }
        light = std::min(light, 0.6f);
        vertex.warm[0] = static_cast<uint8_t>(255.0f * light);
        vertex.warm[1] = static_cast<uint8_t>(255.0f * light * 0.52f);
        vertex.warm[2] = static_cast<uint8_t>(255.0f * light * 0.16f);
        vertex.warm[3] = 255;
    }
};

float HeightOf(const Kind kinds[WIDTH + 2][HEIGHT + 2], int x, int y)
{
    if (x < 1 || x > WIDTH || y < 1 || y > HEIGHT) {
        // the stairs up from the exit
        return x == DOOR && y < 1 ? GroundAt(0.0f) - 0.5f : DEEP;
    }
    switch (kinds[x][y]) {
    case FLOOR: return 0.0f;
    case DOORWAY: return 0.0f;
    case POST: return y == 1 ? 1.9f : 1.0f;
    case WALL: break;
    }
    bool tooth = ((x + y) & 1) != 0;
    if (y == HEIGHT)
        return tooth ? 0.5f : 0.34f;  // low, so that it does not hide what is behind it
    if (x == 1 || x == WIDTH || y == 1)
        return tooth ? 1.0f : 0.72f;
    return 0.62f;
}

}  // namespace

float GroundAt(float row)
{
    // row is where in the maze, and 0.5 is the edge of the first one
    if (row < 0.5f)
        return std::min(RISE, (0.5f - row) * RISE / STAIRS);
    if (row > HEIGHT + 0.5f)
        return std::max(-RISE, (HEIGHT + 0.5f - row) * RISE / STAIRS);
    return 0.0f;
}

Maze BuildMaze(const Kind kinds[WIDTH + 2][HEIGHT + 2], bool roof)
{
    Maze maze;
    const float west = CELL_X(1), east = CELL_X(WIDTH), north = CELL_Z(1), south = CELL_Z(HEIGHT);
    maze.torches = {{{west, 1.5f, north}}, {{east, 1.5f, north}}, {{west, 1.5f, CELL_Z(12)}}, {{east, 1.5f, CELL_Z(12)}},
                    {{west, 1.0f, south}}, {{east, 1.0f, south}}};
    Mason mason(maze.torches);
    for (int y = 1; y <= HEIGHT; y++) {
        for (int x = 1; x <= WIDTH; x++) {
            float x0 = CELL_X(static_cast<float>(x)) - 0.5f, z0 = CELL_Z(static_cast<float>(y)) - 0.5f;
            float x1 = x0 + 1.0f, z1 = z0 + 1.0f;
            Kind kind = kinds[x][y];
            if (kind == FLOOR || kind == DOORWAY) {
                mason.Face(maze.floor, {x0, 0, z1}, {x1, 0, z1}, {x1, 0, z0}, {x0, 0, z0}, UP, EAST);
                continue;
            }
            const float beside[4] = {HeightOf(kinds, x, y - 1), HeightOf(kinds, x - 1, y), HeightOf(kinds, x, y + 1), HeightOf(kinds, x + 1, y)};
            mason.Block(maze.walls, x0, z0, x1, z1, HeightOf(kinds, x, y), beside);
        }
    }

    // The stairs up to the next maze, and the same ones down from the entrance.
    const float door = CELL_X(DOOR), top = CELL_Z(1) - 0.5f;
    auto stairs = [&](Shape &shape, float from, float ground) {
        constexpr int STEPS = 9;
        for (int step = 0; step < STEPS; step++) {
            float z1 = from - static_cast<float>(step) * STAIRS / STEPS, z0 = z1 - static_cast<float>(STAIRS) / STEPS;
            float height = ground + RISE * static_cast<float>(step + 1) / STEPS;
            const float beside[4] = {height, DEEP, height - RISE / STEPS, DEEP};
            mason.Block(shape, door - 0.8f, z0, door + 0.8f, z1, height, beside);
        }
    };
    if (!roof)
        stairs(maze.walls, top, 0);
    mason.origin = {0, -RISE, NEXT_Z};
    stairs(maze.landing, top + NEXT_Z, -RISE);
    if (roof)
        return maze;
    mason.origin = {0, RISE, -NEXT_Z};
    const float wall = top - STAIRS;
    for (int x = 1; x <= WIDTH; x++) {
        if (x == DOOR)
            continue;
        bool post = x == DOOR - 1 || x == DOOR + 1;
        bool tooth = ((x + HEIGHT) & 1) != 0;
        float x0 = CELL_X(static_cast<float>(x)) - 0.5f;
        float height = RISE + (post ? 1.0f : tooth ? 0.5f : 0.34f);
        auto beside_of = [&](int other) {
            if (other < 1 || other > WIDTH)
                return DEEP;
            if (other == DOOR)
                return RISE;
            if (other == DOOR - 1 || other == DOOR + 1)
                return RISE + 1.0f;
            return RISE + (((other + HEIGHT) & 1) != 0 ? 0.5f : 0.34f);
        };
        const float beside[4] = {RISE - 0.3f, beside_of(x - 1), DEEP, beside_of(x + 1)};
        mason.Block(maze.above, x0, wall - 1.0f, x0 + 1.0f, wall, height, beside);
    }
    return maze;
}

// --- The head: rings from the neck to the nose

namespace {

template <typename At>
Shape Grid(int around, int along, At at)
{
    Shape shape;
    for (int j = 0; j < along; j++) {
        for (int i = 0; i < around; i++) {
            const int corners[4][2] = {{0, 0}, {1, 0}, {1, 1}, {0, 1}};
            for (const auto &corner : corners)
                shape.vertices.push_back(at(static_cast<float>(i + corner[0]) / static_cast<float>(around), static_cast<float>(j + corner[1]) / static_cast<float>(along)));
        }
    }
    return shape;
}

float Between(const float (*curve)[2], int points, float x)
{
    for (int i = 1; i < points; i++) {
        if (x <= curve[i][0]) {
            float t = (x - curve[i - 1][0]) / (curve[i][0] - curve[i - 1][0]);
            t = t * t * (3.0f - 2.0f * t);
            return curve[i - 1][1] + (curve[i][1] - curve[i - 1][1]) * t;
        }
    }
    return curve[points - 1][1];
}

Vector3 HeadAt(float around, float along)
{
    // how wide and how high it is on the way from the neck to the nose
    static const float WIDE[6][2] = {{0, 0.30f}, {0.30f, 0.47f}, {0.55f, 0.43f}, {0.80f, 0.27f}, {0.94f, 0.19f}, {1, 0.02f}};
    static const float HIGH[6][2] = {{0, 0.29f}, {0.30f, 0.33f}, {0.55f, 0.30f}, {0.80f, 0.19f}, {0.94f, 0.13f}, {1, 0.02f}};
    float angle = around * TURN;
    float wide = Between(WIDE, 6, along), high = Between(HIGH, 6, along);
    float side = std::sin(angle), up = std::cos(angle);
    // flat below, and a ridge over each eye
    float ridge = 0.05f * std::exp(-40.0f * (along - 0.55f) * (along - 0.55f)) * std::max(0.0f, up) * std::fabs(side) * 2.0f;
    return {side * wide, (up > 0 ? up * high : up * high * 0.6f) + 0.30f + ridge, 0.42f - along * 1.0f};
}

}  // namespace

Shape BuildHead()
{
    return Grid(18, 14, [](float around, float along) {
        constexpr float STEP = 0.004f;
        Vector3 at = HeadAt(around, along);
        Vector3 forward = HeadAt(around, std::min(1.0f, along + STEP)) - HeadAt(around, std::max(0.0f, along - STEP));
        Vector3 right = HeadAt(around + STEP, along) - HeadAt(around - STEP, along);
        Vector3 normal = Normalize(Cross(right, forward));
        Vector3 tangent = Normalize(forward - normal * Dot(forward, normal));
        return Vertex{at, normal, tangent, along * 0.6f, 1.0f - around, {}};
    });
}

Shape BuildApple()
{
    auto at = [](float around, float along) {
        // along goes from the bottom to the top
        float angle = along * TURN * 0.5f, turn = around * TURN;
        float radius = 0.37f * (1.0f + 0.07f * std::cos(turn * 5.0f) * (1.0f - along) * std::sin(angle));
        float out = std::sin(angle) * radius * (1.04f + 0.08f * along);
        float up = -std::cos(angle) * radius * 0.94f;
        float dent = std::exp(-out * out * 60.0f);
        up -= (along > 0.5f ? 0.13f : -0.07f) * dent;
        return Vector3{std::sin(turn) * out, up, std::cos(turn) * out};
    };
    return Grid(14, 12, [at](float around, float along) {
        constexpr float STEP = 0.004f;
        float inside = std::clamp(along, 0.02f, 0.98f);
        Vector3 up = at(around, inside + STEP) - at(around, inside - STEP);
        Vector3 right = at(around + STEP, inside) - at(around - STEP, inside);
        Vector3 normal = Normalize(Cross(right, up));
        Vector3 tangent = Normalize(right - normal * Dot(right, normal));
        return Vertex{at(around, along), normal, tangent, around, along, {}};
    });
}

Shape BuildGate()
{
    Shape shape;
    auto box = [&shape](Vector3 from, Vector3 to) {
        auto face = [&shape](Vector3 a, Vector3 b, Vector3 c, Vector3 d, Vector3 normal, Vector3 tangent) {
            for (Vector3 at : {a, b, c, d})
                shape.vertices.push_back(Vertex{at, normal, tangent, 0, 0, {}});
        };
        float x0 = from.x, y0 = from.y, z0 = from.z, x1 = to.x, y1 = to.y, z1 = to.z;
        face({x0, y0, z1}, {x1, y0, z1}, {x1, y1, z1}, {x0, y1, z1}, SOUTH, EAST);
        face({x1, y0, z0}, {x0, y0, z0}, {x0, y1, z0}, {x1, y1, z0}, NORTH, WEST);
        face({x1, y0, z1}, {x1, y0, z0}, {x1, y1, z0}, {x1, y1, z1}, EAST, NORTH);
        face({x0, y0, z0}, {x0, y0, z1}, {x0, y1, z1}, {x0, y1, z0}, WEST, SOUTH);
        face({x0, y1, z1}, {x1, y1, z1}, {x1, y1, z0}, {x0, y1, z0}, UP, EAST);
    };
    constexpr float THICK = 0.055f;
    for (int bar = 0; bar < 4; bar++) {
        float x = -0.375f + 0.25f * static_cast<float>(bar);
        box({x - THICK, 0, -THICK}, {x + THICK, 1.02f, THICK});
    }
    for (float y : {0.22f, 0.72f})
        box({-0.5f, y, -THICK * 0.6f}, {0.5f, y + 0.09f, THICK * 0.6f});
    return shape;
}

Shape BuildLeaf()
{
    Shape shape;
    auto face = [&shape](Vector3 a, Vector3 b, Vector3 c, Vector3 d) {
        Vector3 normal = Normalize(Cross(b - a, d - a));
        Vector3 tangent = Normalize(b - a);
        const Vector3 corners[4] = {a, b, c, d};
        for (int i = 0; i < 4; i++)
            shape.vertices.push_back(Vertex{corners[i], normal, tangent, i == 1 || i == 2 ? 1.0f : 0.0f, i >= 2 ? 1.0f : 0.0f, {}});
    };
    // the stalk, from three sides, and a leaf that is bent in the middle
    constexpr float W = 0.028f, B = 0.2f, T = 0.47f;
    face({-W, B, W}, {W, B, W}, {W + 0.05f, T, W}, {-W + 0.05f, T, W});
    face({W, B, W}, {W, B, -W}, {W + 0.05f, T, -W}, {W + 0.05f, T, W});
    face({-W, B, -W}, {-W, B, W}, {-W + 0.05f, T, W}, {-W + 0.05f, T, -W});
    face({0.04f, 0.34f, 0.0f}, {0.17f, 0.40f, 0.09f}, {0.33f, 0.43f, 0.0f}, {0.17f, 0.46f, -0.02f});
    face({0.04f, 0.34f, 0.0f}, {0.17f, 0.46f, -0.02f}, {0.33f, 0.43f, 0.0f}, {0.17f, 0.40f, -0.11f});
    return shape;
}

}  // namespace art
