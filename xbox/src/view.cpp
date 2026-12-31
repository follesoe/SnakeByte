// What the player sees of the game. See view.hpp.
//
// The rules put the head into a cell all at once, and it is there until the next step. A key in that time turns it in
// this cell. So during that time the snake's nose goes through this very cell, from the edge where it came in to the edge
// where it goes out: what one sees is where a key works. When it runs into a wall, it touches the wall.
//
// The rules take the key at the end of the step, but the view knows it as soon as it is pressed, and the nose turns at
// once. If it was past the middle of the cell by then, it swings over to where it would be, in a few hundredths of a
// second.

#include "view.hpp"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iterator>
#include <numbers>
#include <utility>
#include <vector>

#include "game.hpp"
#include "machine.hpp"
#include "render.hpp"
#include "scores.hpp"
#include "sound.hpp"

namespace view {

namespace {

using art::Kind;
using xodk::math::Cross;
using xodk::math::Normalize;
using xodk::math::Vector3;

constexpr float PI = std::numbers::pi_v<float>;
constexpr int FIRST_LENGTH = 6;  // the snake comes in with six cells and grows from there

enum { UP, LEFT, DOWN_, RIGHT };
constexpr int STEP_X[4] = {0, -1, 0, 1}, STEP_Y[4] = {-1, 0, 1, 0};

constexpr Vector3 GREEN{0.35f, 1.0f, 0.12f}, RED{1.0f, 0.20f, 0.08f}, AMBER{1.0f, 0.62f, 0.10f}, PALE{0.75f, 0.95f, 0.65f};

float Clamp(float x) { return std::clamp(x, 0.0f, 1.0f); }
float Smooth(float x)
{
    x = Clamp(x);
    return x * x * (3.0f - 2.0f * x);
}
float Mix(float a, float b, float t) { return a + (b - a) * t; }
Vector3 Mix(Vector3 a, Vector3 b, float t) { return a + (b - a) * t; }
float Dice() { return static_cast<float>(std::rand()) / static_cast<float>(RAND_MAX); }

// Follows something without a jump in its speed.
template <typename T>
void Follow(T &value, T &speed, T target, float time, float seconds)
{
    float omega = 2.0f / time, x = omega * seconds;
    float fall = 1.0f / (1.0f + x + 0.48f * x * x + 0.235f * x * x * x);
    T away = value - target;
    T push = (speed + away * omega) * seconds;
    speed = (speed - push * omega) * fall;
    value = target + (away + push) * fall;
}

// --- The maze

Kind kinds[WIDTH + 2][HEIGHT + 2];
int maze = 0;  // which of the two places in the memory of the graphics chip it is in
bool building = false, twoMazes = false;
bool atTheTop = false;  // the last maze is done
int lastMaze = 0;

struct Bait {
    int x, y;
    float born;   // seconds
    bool eaten;
    float place;  // where on the snake's way it is, once it is eaten
};
std::vector<Bait> baits;

// --- The snake: the cells it went through, each with the side it came from and the side it went to

struct Cell {
    int x, y;
    uint8_t in, out;
};
constexpr int CELLS = 1024;  // more than there are in a maze
Cell way[CELLS];
int headAt, tailAt;          // the numbers of the cells that the rules have it in
int exitAt;                  // the same for the cell of the exit, once the snake leaves
float noseFrom, noseTo, tailFrom, tailTo;
uint32_t stepFrom, stepUntil;
std::vector<float> meals;    // where swallowed apples are, in cells behind the nose

enum class Phase { TITLE, WAITING, PLAYING, LEAVING, CRASHED, OVER, ENDING };
Phase phase = Phase::TITLE;

float seconds = 0;         // since the start
float phaseAt = 0;         // when this phase began
float crash = 0;           // 1 at a crash, and then less
float flash = 0;           // of the lantern
bool exitOpen = false, entranceShut = false;
float shutIn = 0, shutOut = 1, lightIn = 0, lightOut = 0;
float dark = 1;
bool goingDark = false;

Cell &CellAt(int number)
{
    return way[(number % CELLS + CELLS) % CELLS];
}

struct Place {
    Vector3 at, forward;
};

// How far the snake still is from its way, after a key that came late, at points along the way.
constexpr float SHIFT_SPACING = 0.25f;
constexpr int SHIFTS = 64;
constexpr float SHIFTED = 8;  // so many cells behind the head they are long gone, and the places are used again
Vector3 shifts[SHIFTS];

Vector3 &ShiftAt(int number)
{
    return shifts[(number % SHIFTS + SHIFTS) % SHIFTS];
}

// --- The roof, at the end of the tower: the snake goes around in smaller and smaller circles, and then its head goes up

struct {
    std::vector<Vector3> way;  // ten for each cell, from the entrance on
    float nose = 0;
    float raised = 0;          // 1 when it looks at the moon
    float from = 0;            // seconds
    int bursts = 0;
} roof;
constexpr float ROOF_SPACING = 0.1f, ROOF_X = 0.3f, ROOF_Z = 2.0f;

void PlanRoof()
{
    constexpr float WIDEST = 4.3f, PITCH = 0.86f, CIRCLES = 3.25f, START = 10.5f;
    auto at = [](float t) {
        // first over to the right, and then around to the left
        if (t < 1) {
            float z = Mix(12.0f, ROOF_Z, t);
            return Vector3{Mix(0.5f, ROOF_X + WIDEST, Smooth((START - z) / (START - ROOF_Z))), 0, z};
        }
        float angle = (t - 1) * 2.0f * PI, radius = WIDEST - PITCH * (t - 1);
        return Vector3{ROOF_X + radius * std::cos(angle), 0, ROOF_Z - radius * std::sin(angle)};
    };
    roof.way = {at(0)};
    float gone = 0;
    Vector3 last = at(0);
    constexpr int PARTS = 8000;
    for (int i = 1; i <= PARTS; i++) {
        Vector3 now = at((1.0f + CIRCLES) * static_cast<float>(i) / PARTS), step = now - last;
        gone += std::sqrt(step.x * step.x + step.z * step.z);
        last = now;
        if (gone >= ROOF_SPACING * static_cast<float>(roof.way.size()))
            roof.way.push_back(now);
    }
}

float RoofLength() { return ROOF_SPACING * static_cast<float>(roof.way.size() - 1); }

Place OnRoof(float along, float waves)
{
    auto at = [](float s) {
        Vector3 place;
        float part = s / ROOF_SPACING;
        if (part <= 0) {
            place = {0.5f, 0, 12.0f - s};
        } else {
            size_t i = std::min(static_cast<size_t>(part), roof.way.size() - 2);
            place = Mix(roof.way[i], roof.way[i + 1], part - static_cast<float>(i));
        }
        place.y = art::GroundAt(place.z + 12.5f) + 2.25f * roof.raised * Smooth((4.3f - (roof.nose - s)) / 3.1f);
        return place;
    };
    Place place{at(along), Normalize(at(along + 0.1f) - at(along - 0.1f))};
    Vector3 right{-place.forward.z, 0, place.forward.x};
    // up there it sways instead
    float up = place.at.y > 0 ? place.at.y / 2.25f : 0.0f;
    place.at = place.at + right * (std::sin(along * 1.85f) * waves * (1.0f - Clamp(up)) + 0.16f * up * up * std::sin(seconds * 1.7f));
    return place;
}

// Where the way is after so many cells. Round in the corners, and with the waves of a snake.
Place PlaceAt(float along, float waves)
{
    if (phase == Phase::ENDING)
        return OnRoof(along, waves);
    float whole = std::floor(along), part = along - whole;
    const Cell &cell = CellAt(static_cast<int>(whole));
    auto x = static_cast<float>(cell.x) - 15.5f, z = static_cast<float>(cell.y) - 12.5f;
    Vector3 in{static_cast<float>(STEP_X[cell.in]), 0, static_cast<float>(STEP_Y[cell.in])};
    Vector3 out{static_cast<float>(STEP_X[cell.out]), 0, static_cast<float>(STEP_Y[cell.out])};
    Vector3 middle{x, 0, z};
    Place place;
    if (cell.in == cell.out) {
        place.at = middle + in * (part - 0.5f);
        place.forward = in;
    } else {
        float angle = part * PI * 0.5f;
        place.at = middle + (out - in) * 0.5f + (in * std::sin(angle) - out * std::cos(angle)) * 0.5f;
        place.forward = in * std::cos(angle) + out * std::sin(angle);
    }
    Vector3 right{-place.forward.z, 0, place.forward.x};
    constexpr float WAVE = 2.0f * PI / 3.4f;
    place.at = place.at + right * (std::sin(along * WAVE) * waves);
    place.forward = Normalize(place.forward + right * (std::cos(along * WAVE) * waves * WAVE));
    if (along > static_cast<float>(headAt) - SHIFTED) {
        float sample = std::floor(along / SHIFT_SPACING);
        Vector3 shift = ShiftAt(static_cast<int>(sample)), next = ShiftAt(static_cast<int>(sample) + 1);
        place.at = place.at + Mix(shift, next, along / SHIFT_SPACING - sample);
        Vector3 bent = place.forward + (next - shift) * (1.0f / SHIFT_SPACING);
        if (bent.x * bent.x + bent.z * bent.z > 0.01f)
            place.forward = Normalize(bent);
    }
    place.at.y = art::GroundAt(place.at.z + 12.5f);
    float slope = art::GroundAt(place.at.z + 12.5f + place.forward.z * 0.2f) - place.at.y;
    place.forward = Normalize(place.forward + Vector3{0, slope * 5.0f, 0});
    return place;
}

float StepDone(uint32_t now)
{
    auto length = static_cast<int32_t>(stepUntil - stepFrom), done = static_cast<int32_t>(now - stepFrom);
    return length <= 0 ? 1.0f : Clamp(static_cast<float>(done) / static_cast<float>(length));
}

constexpr float WAVES = 0.075f;
float noseNow = 0;  // where it was in the last picture

// The snake leaves the cell of its head to this side. What is already past the place where the way changes stays where it
// is for now, and MendShifts() brings it over.
void Aim(int direction)
{
    constexpr int AHEAD = 12;
    Vector3 before[AHEAD];
    auto along = [](int i) { return std::min(static_cast<float>(headAt) + static_cast<float>(i) * SHIFT_SPACING, noseNow); };
    Cell &cell = CellAt(headAt);
    bool changes = cell.out != direction && noseNow > static_cast<float>(headAt);
    for (int i = 0; i < AHEAD && changes; i++)
        before[i] = PlaceAt(along(i), WAVES * 0.8f).at;
    cell.out = static_cast<uint8_t>(direction);
    CellAt(headAt + 1) = {cell.x + STEP_X[direction], cell.y + STEP_Y[direction], cell.out, cell.out};
    if (!changes)
        return;
    // all of them first, as they are part of what PlaceAt() says
    for (int i = 0; i < AHEAD; i++)
        before[i] = before[i] - PlaceAt(along(i), WAVES * 0.8f).at;
    for (int i = 0; i < AHEAD; i++) {
        before[i].y = 0;
        Vector3 &shift = ShiftAt(static_cast<int>(static_cast<float>(headAt) / SHIFT_SPACING) + i);
        shift = shift + before[i];
    }
}

void MendShifts(float time)
{
    // quicker when the snake is
    float rest = std::min(0.030f, 0.35f * static_cast<float>(static_cast<int32_t>(stepUntil - stepFrom)) * 1e-6f);
    float keep = std::exp(-time / std::max(rest, 0.001f));
    for (Vector3 &shift : shifts)
        shift = shift * keep;
}

// --- Bits that fly around

struct Bit {
    Vector3 at, speed, colour;
    float life, size;
    bool light = false;  // it burns in the sky, and hardly falls
};
std::vector<Bit> bits;

void Throw(Vector3 from, int count, Vector3 colour, float speed, float size)
{
    for (int i = 0; i < count && bits.size() < 200; i++) {
        float angle = Dice() * 2.0f * PI, fast = speed * (0.4f + 0.6f * Dice());
        bits.push_back({from, {std::cos(angle) * fast, speed * (0.5f + 0.9f * Dice()), std::sin(angle) * fast}, colour, 0.35f + 0.5f * Dice(), size});
    }
}

// A rocket, far behind the walls
void Burst()
{
    constexpr Vector3 COLOURS[4] = {{0.35f, 1.0f, 0.12f}, {1.0f, 0.62f, 0.10f}, {1.0f, 0.20f, 0.10f}, {0.75f, 0.90f, 1.0f}};
    Vector3 from{-17.0f + 34.0f * Dice(), 9.0f + 7.0f * Dice(), -24.0f - 8.0f * Dice()}, colour = COLOURS[roof.bursts++ % 4];
    for (int i = 0; i < 44 && bits.size() < 260; i++) {
        float up = 2.0f * Dice() - 1.0f, angle = Dice() * 2.0f * PI, across = std::sqrt(1.0f - up * up), fast = 10.0f + 3.0f * Dice();
        bits.push_back({from, Vector3{across * std::cos(angle), up, across * std::sin(angle)} * fast, colour, 0.9f + 0.7f * Dice(), 0.55f, true});
    }
}

void MoveBits(float time)
{
    for (Bit &bit : bits) {
        if (bit.light) {
            bit.speed = bit.speed * std::exp(-1.7f * time);
            bit.speed.y -= 1.6f * time;
            bit.at = bit.at + bit.speed * time;
            bit.life -= time;
            continue;
        }
        bit.speed.y -= 11.0f * time;
        bit.at = bit.at + bit.speed * time;
        if (bit.at.y < 0.05f && bit.speed.y < 0) {
            bit.at.y = 0.05f;
            bit.speed = Vector3{bit.speed.x * 0.6f, -bit.speed.y * 0.4f, bit.speed.z * 0.6f};
        }
        bit.life -= time;
    }
    std::erase_if(bits, [](const Bit &bit) { return bit.life <= 0; });
}

// --- Words

struct {
    char text[32];
    Vector3 at;
    float born = -10;
} points;

struct {
    char text[32], below[48];
    Vector3 colour;
    float from = -10, until = -10;
} banner;

void Say(const char *text, const char *below, Vector3 colour, float time)
{
    std::snprintf(banner.text, sizeof banner.text, "%s", text);
    std::snprintf(banner.below, sizeof banner.below, "%s", below);
    banner.colour = colour;
    banner.from = seconds;
    banner.until = seconds + time;
}

float scoreShown = 0;
float hurry = 0;

// --- The music: every part of the tower has its own, unless the player wants to hear another one

struct Choice {
    const char *name;
    sound::Tune tune;
};
constexpr Choice CHOICES[] = {{"AS YOU CLIMB", sound::SILENCE}, {"THE MOUNTAIN KING", sound::KING}, {"SLITHER", sound::SLITHER},
                              {"LITTLE FUGUE", sound::FUGUE}, {"STORM", sound::STORM}, {"NEW WORLD", sound::NEW_WORLD},
                              {"MOONLIGHT", sound::MOONLIGHT}};
constexpr int COUNT = static_cast<int>(std::size(CHOICES));
constexpr sound::Tune TUNE_OF_ZONE[art::ZONES] = {sound::KING, sound::SLITHER, sound::FUGUE, sound::STORM, sound::NEW_WORLD};
int choice = 0;

void PlayTune()
{
    sound::Music(choice == 0 ? TUNE_OF_ZONE[art::ZoneOf(game.maze)] : CHOICES[choice].tune);
}

// --- The camera

enum Mode { TOWER, HUNTER, SNAKE, MODES };
constexpr const char *MODE_NAMES[MODES] = {"FROM THE TOWER", "CLOSE", "BEHIND THE SNAKE"};
Mode mode = TOWER, modeBefore = TOWER;
float modeChange = 1;     // from the one before to this one
float arrived = 0;        // when this maze began
Vector3 towerAt, towerSpeed, hunterAt, hunterSpeed, snakeAt, snakeSpeed;
float yaw = 0, yawSpeed = 0;          // of the one behind the snake
float lookX = 0, lookXSpeed = 0, lookY = 0, lookYSpeed = 0;

struct Shot {
    Vector3 eye, target;
    float view;
};

float Wide()
{
    return static_cast<float>(render::Width()) / static_cast<float>(render::Height());
}

// Looks at a point from so far away, so steep and so far around it.
Shot Look(Vector3 at, float far, float steep, float around, float opening)
{
    around -= lookX * 0.7f;
    steep = std::clamp(steep - lookY * 0.45f, 0.18f, 1.45f);
    Vector3 to{std::sin(around) * std::cos(steep), std::sin(steep), std::cos(around) * std::cos(steep)};
    return {at + to * far, at, opening};
}

Shot ShotOf(Mode which)
{
    if (which == TOWER) {
        // so far away that the front row fits on the screen, and the panels fit next to the back row or above it
        constexpr float OPENING = 0.55f, STEEP = 1.02f;
        float side = std::tan(OPENING * 0.5f) * Wide();
        float far = (Wide() > 1.5f ? 17.2f : 16.6f) / side + 12.0f * std::cos(STEEP);
        return Look(towerAt + Vector3{0, 0, Wide() > 1.5f ? 0.9f : -0.8f}, far, STEEP, 0, OPENING);
    }
    if (which == HUNTER)
        return Look(hunterAt, Wide() > 1.5f ? 19.5f : 22.0f, 0.90f, 0, 0.66f);
    return Look(snakeAt, 6.6f, 0.62f, yaw, 1.02f);
}

float Turned(float from, float to)
{
    float turn = std::fmod(to - from, 2.0f * PI);
    if (turn > PI)
        turn -= 2.0f * PI;
    if (turn < -PI)
        turn += 2.0f * PI;
    return turn;
}

void MoveCamera(Vector3 nose, Vector3 forward, float time)
{
    // up to the next maze it has to be there before the snake sets off
    float hurried = phase == Phase::WAITING ? 0 : Smooth(seconds - arrived - 0.55f);
    // the whole maze stays in the picture, and leans a little towards the snake
    Follow(towerAt, towerSpeed, Vector3{nose.x * 0.045f, 0, nose.z * 0.045f}, Mix(0.22f, 0.9f, hurried), time);
    // a look ahead, but never far outside the walls
    Vector3 ahead = nose + forward * 2.6f;
    float edgeX = Wide() > 1.5f ? 6.0f : 7.5f;
    ahead.x = std::clamp(ahead.x, -edgeX, edgeX);
    ahead.z = std::clamp(ahead.z, -7.2f, 6.6f);
    if (phase == Phase::LEAVING)
        ahead.z = -9.5f;
    ahead.y = 0;
    Follow(hunterAt, hunterSpeed, ahead, Mix(0.34f, 0.62f, hurried), time);
    Follow(snakeAt, snakeSpeed, nose + Vector3{forward.x, 0, forward.z} * 1.7f + Vector3{0, 0.5f, 0}, 0.16f, time);
    float heading = std::atan2(-forward.x, -forward.z);
    float target = yaw + Turned(yaw, heading);
    Follow(yaw, yawSpeed, target, 0.34f, time);
    Follow(lookX, lookXSpeed, machine::LookX(), 0.22f, time);
    Follow(lookY, lookYSpeed, machine::LookY(), 0.22f, time);
    modeChange = std::min(1.0f, modeChange + time / 0.7f);
}

void ChangeMode(Mode to)
{
    modeBefore = mode;
    mode = to;
    modeChange = 0;
    machine::SetSteering(mode == SNAKE ? machine::Steering::HEAD : machine::Steering::SCREEN);
}

// --- A new maze

void BuildKinds(const Wall *wall)
{
    auto brick = [](int kind, int x, int y) { kinds[x][y] = kind == 10 ? art::POST : art::WALL; };
    for (; wall->kind != END; wall++) {
        if (wall->kind == ACROSS) {
            for (int x = wall->b; x <= wall->c; x++)
                brick(wall->brick, x, wall->a);
        } else if (wall->kind == DOWN) {
            for (int y = wall->b; y <= wall->c; y++)
                brick(wall->brick, wall->a, y);
        } else if (wall->kind == BRICK) {
            brick(wall->brick, wall->a, wall->b);
        } else {
            kinds[wall->a][wall->b] = art::FLOOR;
        }
    }
}

void ShowMaze(int which, int number, bool top = false)
{
    for (int y : {1, HEIGHT}) {
        bool wall = top && y == 1;
        kinds[DOOR - 1][y] = kinds[DOOR + 1][y] = wall ? art::WALL : art::POST;
        kinds[DOOR][y] = wall ? art::WALL : art::DOORWAY;
    }
    render::SetMaze(which, art::BuildMaze(kinds, top), art::ZoneOf(number), art::ZoneOf(number % MAZES + 1));
    uint8_t dots[32][32] = {};
    for (int y = 1; y <= HEIGHT; y++) {
        for (int x = 1; x <= WIDTH; x++)
            dots[y][x] = kinds[x][y] == art::WALL || kinds[x][y] == art::POST ? 255 : 0;
    }
    render::SetMap(dots[0]);
}

// The snake is at the entrance, with its tail in the light.
void PutSnake()
{
    headAt = tailAt = 0;
    for (int i = -CELLS / 2; i < CELLS / 2; i++)
        CellAt(i) = {DOOR, HEIGHT - i, UP, UP};
    noseFrom = noseTo = noseNow = -1.0f;
    tailFrom = tailTo = -FIRST_LENGTH;
    std::fill(std::begin(shifts), std::end(shifts), Vector3{0, 0, 0});
    meals.clear();
}

void Enter()
{
    building = false;
    bool climbing = game.maze != lastMaze && lastMaze != 0;
    if (climbing || lastMaze == 0)
        maze = 1 - maze;
    twoMazes = climbing;
    lastMaze = game.maze;
    ShowMaze(maze, game.maze);
    PlayTune();
    PutSnake();
    noseTo = 1;
    entranceShut = exitOpen = false;
    shutIn = 0;
    shutOut = 1;
    lightOut = 0;
    crash = 0;
    if (climbing) {
        // everything is a floor lower now, and the camera goes up from there
        const Vector3 lower{0, -art::RISE, art::NEXT_Z};
        for (Vector3 *at : {&towerAt, &hunterAt, &snakeAt})
            *at = *at + lower;
        for (Vector3 *speed : {&towerSpeed, &hunterSpeed, &snakeSpeed})
            *speed = Vector3{0, 0, 0};
        for (Bit &bit : bits)
            bit.at = bit.at + lower;
        lightIn = 1.2f;
        dark = 0;
    } else {
        towerAt = towerSpeed = Vector3{0, 0, 0};
        hunterAt = Vector3{0, 0, 6.6f};
        snakeAt = Vector3{0.5f, 0.5f, 10.0f};
        hunterSpeed = snakeSpeed = Vector3{0, 0, 0};
        yaw = yawSpeed = 0;
        dark = 1;
        bits.clear();
    }
    hurry = 0;
    char name[32], stage[48];
    std::snprintf(name, sizeof name, "MAZE %d", static_cast<int>(game.maze));
    std::snprintf(stage, sizeof stage, "STAGE %d", static_cast<int>(game.stage));
    Say(name, stage, GREEN, 1.5f);
    phase = Phase::WAITING;
    phaseAt = arrived = seconds;
}

// --- What happens at once

void Bite(int x, int y)
{
    for (Bait &bait : baits) {
        if (bait.x == x && bait.y == y && !bait.eaten) {
            bait.eaten = true;
            bait.place = static_cast<float>(headAt);
        }
    }
}

// The mouth has reached it.
void Swallow(const Bait &bait)
{
    Vector3 at{art::CELL_X(static_cast<float>(bait.x)), 0.45f, art::CELL_Z(static_cast<float>(bait.y))};
    Throw(at, 9, {1.0f, 0.25f, 0.08f}, 3.4f, 0.16f);
    Throw(at, 5, {0.45f, 0.9f, 0.15f}, 2.8f, 0.13f);
    meals.push_back(0.6f);
    flash = 1;
    sound::Play(sound::BITE, 1.0f + 0.05f * static_cast<float>(10 - game.apples));
    machine::Rumble(0.15f, 0.55f, 90);
    std::snprintf(points.text, sizeof points.text, "+%d", static_cast<int>(5 * (game.stage + 1) * game.maze));
    points.at = at;
    points.born = seconds;
}

void OpenExit()
{
    exitOpen = true;
    sound::Play(sound::GATE);
    machine::Rumble(0.6f, 0.2f, 450);
    Say("THE GATE IS OPEN", "", GREEN, 1.6f);
}

void Crash(Vector3 nose)
{
    phase = Phase::CRASHED;
    phaseAt = seconds;
    crash = 1;
    Throw(nose + Vector3{0, 0.3f, 0}, 26, {1.0f, 0.55f, 0.15f}, 5.5f, 0.15f);
    sound::Play(sound::CRASH);
    machine::Rumble(1.0f, 0.7f, 380);
}

// --- The numbers and signs around the picture

void Label(float x, float y, const char *text, render::Align align)
{
    render::Text(x, y, 13, GREEN, 0.75f, text, align);
}

// A number shines for a moment when it is another one than before.
struct Counter {
    int value = 0;
    float changed = -10;

    float Fresh(int now)
    {
        if (now != value) {
            value = now;
            changed = seconds;
        }
        return 1.0f - Smooth((seconds - changed) / 0.5f);
    }
};

constexpr float PANEL = 134;  // how wide everything on a panel is
constexpr Vector3 FRESH{1.0f, 1.0f, 0.75f};

void DrawScore(float x, float y)
{
    static Counter counter;
    Label(x, y, "SCORE", render::Align::LEFT);
    scoreShown += (static_cast<float>(game.score) - scoreShown) * 0.2f;
    if (std::fabs(static_cast<float>(game.score) - scoreShown) < 1.0f)
        scoreShown = static_cast<float>(game.score);
    char text[16];
    int zeros = 0;
    std::snprintf(text, sizeof text, "%06d", static_cast<int>(scoreShown + 0.5f));
    while (zeros < 5 && text[zeros] == '0')
        zeros++;
    // the places that are still empty are dark
    constexpr float SIZE = 24, PITCH = 5.9f * SIZE / 6.0f;
    float fresh = counter.Fresh(game.score);
    render::Text(x + static_cast<float>(zeros) * PITCH, y + 21, SIZE, Mix(GREEN, FRESH, fresh), 0.95f, text + zeros);
    text[zeros] = 0;
    render::Text(x, y + 21, SIZE, GREEN * 0.6f, 0.16f, text);
}

void DrawLives(float x, float y, float wide, float size)
{
    static Counter counter;
    char text[16];
    float fresh = counter.Fresh(game.lives);
    bool last = game.lives <= 1;
    Vector3 colour = Mix(last ? AMBER : GREEN, FRESH, fresh);
    float pulse = last ? 0.75f + 0.2f * std::sin(seconds * 4.0f) : 0.95f;
    std::snprintf(text, sizeof text, "%d", static_cast<int>(game.lives));
    Label(x, y + (size - 13) * 0.5f, "LIVES", render::Align::LEFT);
    render::Text(x + wide, y, size, colour, pulse, text, render::Align::RIGHT);
}

void DrawStage(float x, float y, float wide, float size)
{
    static Counter counter;
    char text[16];
    float fresh = counter.Fresh(game.stage);
    std::snprintf(text, sizeof text, "%d", static_cast<int>(game.stage));
    Label(x, y + (size - 13) * 0.5f, "STAGE", render::Align::LEFT);
    render::Text(x + wide, y, size, Mix(GREEN, FRESH, fresh), 0.95f, text, render::Align::RIGHT);
}

// How far up the tower this is: a notch for each maze, and a long one where the next part begins.
void DrawTower(float x, float y)
{
    static Counter counter;
    char text[16];
    float fresh = counter.Fresh(game.maze);
    std::snprintf(text, sizeof text, "%d", static_cast<int>(game.maze));
    Label(x, y, "MAZE", render::Align::LEFT);
    render::Text(x + PANEL, y - 6, 24, Mix(GREEN, FRESH, fresh), 0.95f, text, render::Align::RIGHT);
    render::Box notches[MAZES];
    constexpr float PITCH = (PANEL + 1.6f) / MAZES;
    for (int i = 0; i < MAZES; i++) {
        bool first = i == 0 || art::ZoneOf(i + 1) != art::ZoneOf(i), here = i + 1 == game.maze, below = i + 1 < game.maze;
        float left = x + static_cast<float>(i) * PITCH, high = here ? 12.0f : first ? 9.0f : 6.0f;
        float light = here ? 0.80f + 0.20f * std::sin(seconds * 5.0f) : below ? 0.55f : 0.16f;
        notches[i] = {left, y + 38 - high, left + PITCH - 1.6f, y + 38, here ? Vector3{0.8f, 1.0f, 0.5f} : GREEN, light};
    }
    render::Boxes(notches, MAZES);
}

// An apple, how long there is to eat it, and how many there are after it.
void DrawApples(float x, float y, bool strip)
{
    static Counter counter;
    char text[16];
    const float radius = 27, middleX = x + radius + 2, middleY = y + (strip ? radius + 2 : radius + 22), right = x + PANEL;
    float fresh = counter.Fresh(game.apples + game.extra);
    if (game.all_eaten) {
        // up there
        Label(strip ? right : x, y, "GO NORTH", strip ? render::Align::RIGHT : render::Align::LEFT);
        float pulse = 0.75f + 0.25f * std::sin(seconds * 6.0f);
        render::Arc(middleX, middleY, radius, 5, 1, GREEN, pulse);
        for (int i = 0; i < 3; i++) {
            float up = std::fmod(seconds * 1.3f + static_cast<float>(i) / 3.0f, 1.0f), light = std::sin(up * PI) * 0.95f, at = middleY + 14 - up * 24;
            render::Line(middleX - 10, at + 8, middleX, at, 3, GREEN, light);
            render::Line(middleX + 10, at + 8, middleX, at, 3, GREEN, light);
        }
        render::Text(right, middleY - 9, 18, GREEN, pulse, "OPEN", render::Align::RIGHT);
        return;
    }
    Label(strip ? right : x, y, "APPLES", strip ? render::Align::RIGHT : render::Align::LEFT);
    float left = Clamp(static_cast<float>(game.timer) / 70.0f);
    bool late = left < 0.3f;
    Vector3 colour = left > 0.55f ? GREEN : left > 0.3f ? Mix(AMBER, GREEN, (left - 0.3f) / 0.25f) : Mix(RED, AMBER, left / 0.3f);
    render::Arc(middleX, middleY, radius, 5, 1, GREEN * 0.5f, 0.16f);
    render::Arc(middleX, middleY, radius, 5, left, colour, late ? 0.70f + 0.30f * std::sin(seconds * 14.0f) : 0.95f);
    // it jumps when one of its kind is eaten
    float jump = std::sin(Clamp(fresh) * PI);
    render::Fruit(middleX, middleY + 1 - 3 * jump, 36 * (1.0f + 0.25f * jump), seconds * 1.5f + 5.0f * fresh * fresh);

    std::snprintf(text, sizeof text, "%d", static_cast<int>(game.apples));
    render::Text(right, middleY - (strip ? 6 : 21), strip ? 27 : 32, Mix({1.0f, 0.34f, 0.16f}, FRESH, fresh), 0.95f, text, render::Align::RIGHT);
    if (game.extra > 0) {
        std::snprintf(text, sizeof text, "+%d", static_cast<int>(game.extra));
        render::Text(strip ? right - 52 : right, strip ? middleY + 5 : y, 15, AMBER, 0.95f, text, render::Align::RIGHT);
    }
    render::Box pips[10];
    const float pitch = strip ? 6.4f : 6.6f, row = strip ? middleY + 29 : middleY + 21;
    for (int i = 0; i < 10; i++) {
        bool there = i < game.apples;
        float at = right - static_cast<float>(10 - i) * pitch + 2;
        pips[i] = {at, row, at + pitch - 2, row + 5, there ? RED : GREEN, there ? 0.9f : 0.22f};
    }
    render::Boxes(pips, 10);
}

void DrawPanel()
{
    // beside the maze when all of it is on the screen, and above it where there is no room for that
    const bool strip = mode == TOWER && Wide() < 1.5f;
    const int best = static_cast<int>(scores::table.places[0].score);
    const float left = 44, right = render::Across() - 44 - PANEL, top = 36, bottom = 180;
    if (strip) {
        DrawScore(left, top);
        DrawLives(left + PANEL + 54, top - 6, 92, 19);
        DrawStage(left + PANEL + 54, top + 23, 92, 19);
        DrawApples(right - PANEL - 62, top - 8, true);
        DrawTower(right, top);
        return;
    }
    render::Glass(left - 14, 22, left + PANEL + 14, best > 0 ? bottom + 30 : bottom, GREEN, 0.9f);
    DrawScore(left, top);
    render::Line(left, 96, left + PANEL, 96, 1, GREEN, 0.22f);
    DrawLives(left, 108, PANEL, 24);
    DrawStage(left, 141, PANEL, 24);
    if (best > 0) {
        // it goes along with somebody who does better
        char text[16];
        bool better = game.score > best;
        std::snprintf(text, sizeof text, "%d", std::max(best, static_cast<int>(game.score)));
        Label(left, 180, "BEST", render::Align::LEFT);
        render::Text(left + PANEL, 178, 17, better ? AMBER : GREEN, better ? 0.95f : 0.8f, text, render::Align::RIGHT);
    }
    render::Glass(right - 14, 22, right + PANEL + 14, bottom, GREEN, 0.9f);
    DrawTower(right, top);
    render::Line(right, 86, right + PANEL, 86, 1, GREEN, 0.22f);
    DrawApples(right, 97, false);
}

// Where everything is, when the camera does not show all of the maze.
void DrawMap(float nose, float tail, float shown)
{
    if (shown <= 0)
        return;
    constexpr float CELL = 6;
    const float left = 48 - CELL, top = 720 - 44 - (HEIGHT + 1) * CELL;
    static std::vector<render::Box> boxes;
    boxes.clear();
    boxes.push_back({left + CELL, top + CELL, left + (WIDTH + 1) * CELL, top + (HEIGHT + 1) * CELL, {0, 0.03f, 0.01f}, 0.55f * shown});
    render::Boxes(boxes.data(), 1);
    render::Map(left, top, CELL, GREEN * 0.75f, 0.55f * shown);
    boxes.clear();
    auto dot = [&](float x, float y, float size, Vector3 colour) {
        float cx = left + (x + 0.5f) * CELL, cy = top + (y + 0.5f) * CELL, half = size * 0.5f * CELL;
        boxes.push_back({cx - half, cy - half, cx + half, cy + half, colour, shown});
    };
    for (int cell = std::max(0, static_cast<int>(std::floor(tail))); cell < static_cast<int>(std::ceil(nose)); cell++) {
        const Cell &at = CellAt(cell);
        if (at.y >= 1 && at.y <= HEIGHT)
            dot(static_cast<float>(at.x), static_cast<float>(at.y), 0.9f, cell + 1 >= static_cast<int>(std::ceil(nose)) ? Vector3{1, 1, 0.8f} : Vector3{0.6f, 1.0f, 0.3f});
    }
    float pulse = 1.35f + 0.25f * std::sin(seconds * 6.0f);
    for (const Bait &bait : baits)
        dot(static_cast<float>(bait.x), static_cast<float>(bait.y), pulse, {1.0f, 0.15f, 0.08f});
    if (exitOpen)
        dot(DOOR, 1, pulse * 1.2f, {0.5f, 1.0f, 0.2f});
    render::Boxes(boxes.data(), static_cast<int>(boxes.size()));
}

void DrawWords(bool paused)
{
    using render::Align;
    const float middle = render::Across() * 0.5f;
    float age = seconds - points.born;
    if (age < 0.9f) {
        float x = 0, y = 0;
        if (render::Project(points.at + Vector3{0, 0.8f + age * 1.6f, 0}, x, y))
            render::Text(x, y, 20, {1.0f, 0.8f, 0.2f}, 1.0f - Smooth(age / 0.9f), points.text, Align::MIDDLE);
    }
    if (paused) {
        render::Bar(0, 0, render::Across(), 720, {0, 0.02f, 0}, 0.55f);
        render::Text(middle, 270, 58, GREEN, 1, "PAUSED", Align::MIDDLE);
        render::Text(middle, 368, 19, PALE, 0.9f, "START - GO ON", Align::MIDDLE);
        render::Text(middle, 404, 19, PALE, 0.9f, "BACK - END THE GAME", Align::MIDDLE);
        render::Line(middle - 190, 456, middle + 190, 456, 1, GREEN, 0.25f);
        render::Text(middle, 478, 13, GREEN, 0.75f, "MUSIC", Align::MIDDLE);
        render::Text(middle, 502, 24, GREEN, 0.95f, CHOICES[choice].name, Align::MIDDLE);
        render::Text(middle - 230, 502, 24, GREEN, 0.8f, "<", Align::MIDDLE);
        render::Text(middle + 230, 502, 24, GREEN, 0.8f, ">", Align::MIDDLE);
        return;
    }
    if (seconds < banner.until) {
        float shown = Smooth((seconds - banner.from) / 0.18f) * Smooth((banner.until - seconds) / 0.3f);
        // above the snake, which has to be seen
        if (banner.text[0] != 0)
            render::Bar(0, 176, render::Across(), 278, {0, 0.02f, 0.01f}, 0.38f * shown);
        render::Text(middle, 192, 40, banner.colour, shown, banner.text, Align::MIDDLE);
        render::Text(middle, 248, 18, banner.colour, shown * 0.9f, banner.below, Align::MIDDLE);
    }
}

// --- Pages in front of the picture: how the game went, and the high scores

enum class Page { NOTHING, RESULT, LIST };
struct {
    Page now = Page::NOTHING, next = Page::NOTHING;
    float shown = 0;
    float from = 0;   // seconds
    int rank = -1;    // of this game
    int letter = -1;  // which one of the name is being written
    int lasted = 0;   // seconds
} page;

char *TimeText(char (&text)[32], int lasted)
{
    int hours = lasted / 3600, minutes = lasted / 60 % 60, rest = lasted % 60;
    if (hours > 0)
        std::snprintf(text, sizeof text, "%d H %d:%02d MIN", hours, minutes, rest);
    else if (minutes > 0)
        std::snprintf(text, sizeof text, "%d:%02d MIN", minutes, rest);
    else
        std::snprintf(text, sizeof text, "%d SEC", rest);
    return text;
}

void DrawResult(float shown)
{
    using render::Align;
    const float middle = render::Across() * 0.5f;
    char text[64], time[32];
    render::Glass(middle - 330, 176, middle + 330, 544, GREEN, 0.95f * shown);
    std::snprintf(text, sizeof text, "YOU LASTED %s", TimeText(time, page.lasted));
    render::Text(middle, 212, 22, PALE, 0.95f * shown, text, Align::MIDDLE);
    render::Text(middle, 252, 17, PALE, 0.75f * shown, "AND IN THAT TIME SCORED", Align::MIDDLE);
    // it counts up to it
    std::snprintf(text, sizeof text, "%d", static_cast<int>(static_cast<float>(game.score) * Smooth((seconds - page.from) / 1.1f) + 0.5f));
    render::Text(middle, 306, 66, GREEN, shown, text, Align::MIDDLE);
    render::Text(middle, 394, 17, GREEN, 0.75f * shown, game.score == 1 ? "POINT" : "POINTS", Align::MIDDLE);
    render::Line(middle - 290, 440, middle + 290, 440, 1, GREEN, 0.25f * shown);
    float told = shown * Smooth((seconds - page.from - 1.0f) / 0.4f);
    if (page.rank == 0)
        render::Text(middle, 474, 25, AMBER, told * (0.8f + 0.2f * std::sin(seconds * 5.0f)), "AND THAT IS A HIGH SCORE!", Align::MIDDLE);
    else if (page.rank > 0) {
        std::snprintf(text, sizeof text, "THIS RANKS NO %d OVERALL!", page.rank + 1);
        render::Text(middle, 474, 25, AMBER, told, text, Align::MIDDLE);
    } else
        render::Text(middle, 476, 19, PALE, told * 0.9f, "SADLY, THAT IS NOT ENOUGH FOR THE LIST", Align::MIDDLE);
}

void DrawList(float shown)
{
    using render::Align;
    constexpr float HALF = 350, ROW = 50, PITCH = 20.5f, SIZE = 21;
    const float middle = render::Across() * 0.5f, left = middle - HALF, right = middle + HALF, names = left + 58;
    const bool writing = page.letter >= 0;
    render::Glass(left - 26, 72, right + 26, 652, GREEN, 0.95f * shown);
    render::Text(middle, 100, 31, GREEN, shown, "THE BEST APPLE EATERS", Align::MIDDLE);
    render::Line(left, 154, right, 154, 1, GREEN, 0.3f * shown);
    render::Text(names, 168, 11, GREEN, 0.6f * shown, "NAME");
    render::Text(right - 152, 168, 11, GREEN, 0.6f * shown, "TIME", Align::RIGHT);
    render::Text(right, 168, 11, GREEN, 0.6f * shown, "SCORE", Align::RIGHT);
    for (int i = 0; i < scores::PLACES; i++) {
        const scores::Place &place = scores::table.places[i];
        char text[32];
        const float y = 200 + ROW * static_cast<float>(i);
        bool mine = i == page.rank, there = place.score > 0;
        Vector3 colour = mine ? AMBER : i == 0 ? Vector3{0.8f, 1.0f, 0.5f} : GREEN;
        // one after the other
        float light = shown * (there ? 0.95f : 0.25f) * Smooth((seconds - page.from - 0.05f * static_cast<float>(i)) / 0.25f);
        if (mine)
            render::Bar(left - 12, y - 13, right + 12, y + SIZE + 13, AMBER * 0.25f, 0.30f * light);
        std::snprintf(text, sizeof text, "%d", i + 1);
        render::Text(left + 26, y, SIZE, colour, light * 0.8f, text, Align::RIGHT);
        if (!there) {
            render::Text(names, y, SIZE, colour, light, "-");
            continue;
        }
        for (int j = 0; place.name[j] != 0; j++) {
            const char letter[2] = {place.name[j], 0};
            render::Text(names + (static_cast<float>(j) + 0.5f) * PITCH, y, SIZE, colour, light, letter, Align::MIDDLE);
        }
        std::snprintf(text, sizeof text, "%d:%02d", static_cast<int>(place.seconds / 60), static_cast<int>(place.seconds % 60));
        render::Text(right - 152, y, SIZE, colour, light * 0.85f, text, Align::RIGHT);
        std::snprintf(text, sizeof text, "%d", static_cast<int>(place.score));
        render::Text(right, y, SIZE, colour, light, text, Align::RIGHT);
        if (mine && writing) {
            float at = names + (static_cast<float>(page.letter) + 0.5f) * PITCH, pulse = shown * (0.65f + 0.35f * std::sin(seconds * 7.0f));
            render::Line(at - 8, y + SIZE + 7, at + 8, y + SIZE + 7, 2.5f, PALE, pulse);
            for (int side : {-1, 1}) {
                auto way = static_cast<float>(side);
                float tip = y + SIZE * 0.5f + way * 27.0f;
                render::Line(at - 5, tip - way * 5, at, tip, 2, PALE, pulse);
                render::Line(at + 5, tip - way * 5, at, tip, 2, PALE, pulse);
            }
        }
    }
    const char *note = writing ? "UP AND DOWN: LETTER    A: NEXT    B: BACK    START: DONE" : scores::Kept() ? "" : "NO HARD DISK: THE LIST ENDS WITH THE CONSOLE";
    render::Text(middle, 618, 13, PALE, 0.85f * shown, note, Align::MIDDLE);
}

void DrawPages(float time)
{
    if (page.now != page.next && page.shown <= 0) {
        page.now = page.next;
        page.from = seconds;
    }
    page.shown = page.now == page.next && page.now != Page::NOTHING ? std::min(1.0f, page.shown + time * 4.0f) : std::max(0.0f, page.shown - time * 5.0f);
    float shown = Smooth(page.shown) * (1.0f - dark);
    if (shown <= 0)
        return;
    render::Bar(0, 0, render::Across(), 720, {0, 0.02f, 0}, 0.45f * shown);
    if (page.now == Page::RESULT)
        DrawResult(shown);
    if (page.now == Page::LIST)
        DrawList(shown);
}

// START or a while makes room for what is next. True when somebody pressed it.
bool WaitForStart(float least, float most)
{
    float from = seconds;
    machine::TookStart();
    while (seconds - from < most) {
        bool pressed = machine::TookStart();
        if (pressed && seconds - from >= least)
            return true;
        machine::Frame();
    }
    return false;
}

void WriteName()
{
    static const char LETTERS[] = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-!&'";
    constexpr int COUNT_OF_LETTERS = static_cast<int>(sizeof LETTERS) - 1;
    char name[scores::NAME + 1] = {};
    scores::Place &place = scores::table.places[page.rank];
    // the one from the last time is there already
    std::snprintf(name, sizeof name, "%-*s", scores::NAME, place.name);
    page.letter = 0;
    machine::OpenForm(true);
    for (bool done = false; !done;) {
        std::memcpy(place.name, name, sizeof name);
        machine::Frame();
        for (machine::Press press; (press = machine::TookPress()) != machine::Press::NOTHING;) {
            char &letter = name[page.letter];
            int turn = press == machine::Press::UP ? 1 : press == machine::Press::DOWN ? -1 : 0;
            if (turn != 0) {
                const char *at = std::strchr(LETTERS, letter);
                int number = at != nullptr && letter != 0 ? static_cast<int>(at - LETTERS) : 0;
                letter = LETTERS[(number + turn + COUNT_OF_LETTERS) % COUNT_OF_LETTERS];
            }
            if ((press == machine::Press::NEXT || press == machine::Press::RIGHT) && page.letter < scores::NAME - 1)
                page.letter++;
            if (press == machine::Press::BACK)
                letter = ' ';
            if ((press == machine::Press::BACK || press == machine::Press::LEFT) && page.letter > 0)
                page.letter--;
            done = done || press == machine::Press::DONE;
            sound::Play(done ? sound::START : sound::TICK);
        }
    }
    machine::OpenForm(false);
    page.letter = -1;
    for (int i = scores::NAME; i > 0 && name[i - 1] == ' '; i--)
        name[i - 1] = 0;
    std::memcpy(place.name, name, sizeof name);
    std::memcpy(scores::table.last, name, sizeof name);
}

// --- The end of the climb

constexpr float ROOF_TIME = 10.0f;  // until the snake lies on the roof
Shot roofBegin;

float RoofAge() { return seconds - roof.from; }

Shot RoofShot()
{
    float age = RoofAge(), t = Smooth(age / 11.5f), drift = std::max(0.0f, age - 11.5f);
    float around = Mix(0.75f, -0.33f, t) + 0.07f * std::sin(drift * 0.16f), far = Mix(19.0f, 9.6f, t), high = Mix(12.5f, 1.30f, t);
    Vector3 middle{ROOF_X, 0, Mix(ROOF_Z, ROOF_Z - 1.5f, t)};
    Shot shot;
    shot.eye = middle + Vector3{std::sin(around) * far, high, std::cos(around) * far};
    shot.target = middle + Vector3{Mix(0.0f, -0.9f, t), Mix(0.0f, 2.75f, t), 0};
    shot.view = Mix(0.62f, 0.80f, t);
    float here = Smooth(age / 1.8f);
    return {Mix(roofBegin.eye, shot.eye, here), Mix(roofBegin.target, shot.target, here), Mix(roofBegin.view, shot.view, here)};
}

void DrawEndingWords()
{
    using render::Align;
    static const char TEXT[] = "CONGRATULATIONS";
    const float middle = render::Across() * 0.5f, size = render::Across() * 0.05f, light = 1.0f - dark;
    float since = RoofAge() - ROOF_TIME - 1.0f;
    char text[32];
    int letters = std::clamp(static_cast<int>(since / 0.09f), 0, static_cast<int>(sizeof TEXT) - 1);
    if (letters == 0)
        return;
    std::snprintf(text, sizeof text, "%.*s", letters, TEXT);
    render::Text(middle - render::TextWidth(size, TEXT) * 0.5f, 62, size, GREEN, light, text);
    float first = Smooth((since - 2.0f) / 0.5f) * Smooth((7.5f - since) / 0.5f), second = Smooth((since - 8.0f) / 0.5f);
    render::Bar(0, 544, render::Across(), 676, {0, 0.02f, 0.01f}, 0.62f * light * Smooth((since - 1.8f) / 0.6f));
    render::Text(middle, 566, 25, PALE, first * light, "YOU HAVE CLIMBED THE CASTLE", Align::MIDDLE);
    render::Text(middle, 566, 25, PALE, second * light, "NEW APPLES HAVE FALLEN AT THE GATE", Align::MIDDLE);
    if (since > 4.0f && std::fmod(seconds, 1.4f) < 1.0f) {
        std::snprintf(text, sizeof text, "START - STAGE %d", std::max(2, static_cast<int>(game.stage)));
        render::Text(middle, 636, 18, GREEN, light, text, Align::MIDDLE);
    }
}

// --- The title: the snake goes its own way through the first maze

void SetTitleMaze()
{
    std::memset(kinds, 0, sizeof kinds);
    BuildKinds(frame);
    BuildKinds(mazes[0]);
    maze = 0;
    twoMazes = false;
    ShowMaze(maze, 1);
    PutSnake();
    baits.clear();
    static const int PLACES[6][2] = {{6, 16}, {23, 15}, {11, 12}, {26, 7}, {4, 8}, {19, 4}};
    for (const auto &place : PLACES) {
        if (kinds[place[0]][place[1]] == art::FLOOR)
            baits.push_back({place[0], place[1], -5, false, 0});
    }
    shutIn = 0;
    shutOut = 1;
    lightIn = 1;
    lightOut = 0;
    crash = 0;
}

void Wander()
{
    // straight on as a rule, and never into a wall or itself
    const Cell &head = CellAt(headAt);
    int from = headAt == 0 ? int{UP} : head.in;
    auto free = [&head](int direction, int far) {
        for (int i = 1; i <= far; i++) {
            int x = head.x + STEP_X[direction] * i, y = head.y + STEP_Y[direction] * i;
            if (x < 2 || x >= WIDTH || y < 2 || y >= HEIGHT || kinds[x][y] != art::FLOOR)
                return false;
            for (int cell = headAt - 9; cell < headAt; cell++) {
                if (CellAt(cell).x == x && CellAt(cell).y == y)
                    return false;
            }
        }
        return true;
    };
    int left = (from + 1) & 3, right = (from + 3) & 3, to = from;
    if (!free(from, 2) || Dice() < 0.12f) {
        bool first = Dice() < 0.5f;
        int one = first ? left : right, other = first ? right : left;
        if (free(one, 3))
            to = one;
        else if (free(other, 3))
            to = other;
        else if (!free(from, 1))
            to = free(one, 1) ? one : other;
    }
    CellAt(headAt).out = static_cast<uint8_t>(to);
    const Cell last = CellAt(headAt);
    headAt++;
    CellAt(headAt) = {last.x + STEP_X[to], last.y + STEP_Y[to], static_cast<uint8_t>(to), static_cast<uint8_t>(to)};
    noseFrom = noseTo;
    noseTo = static_cast<float>(headAt);
    tailFrom = tailTo;
    tailTo = noseTo - 9.0f;
    size_t before = baits.size();
    Bite(CellAt(headAt).x, CellAt(headAt).y);
    for (const Bait &bait : baits)
        before -= bait.eaten && bait.place >= noseTo ? 1 : 0;
    if (before < baits.size()) {
        int x = 3 + static_cast<int>(Dice() * (WIDTH - 5)), y = 4 + static_cast<int>(Dice() * (HEIGHT - 11));
        if (kinds[x][y] == art::FLOOR)
            baits.push_back({x, y, seconds, false, 0});
    }
}

// --- From the key to the picture

// The direction after a key, as in steer() of the rules.
int After(int direction, int key)
{
    constexpr int KEYS[4] = {KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT};
    for (int i = 0; i < 4; i++) {
        if (key == KEYS[i] && ((i + 2) & 3) != direction)
            return i;
    }
    if (key == KEY_TURN_LEFT)
        return (direction + 1) & 3;
    if (key == KEY_TURN_RIGHT)
        return (direction + 3) & 3;
    return direction;
}

struct Pressed {
    uint32_t at;
    int direction, cell;
};
std::vector<Pressed> pressed;
struct {
    int count;
    float time, longest, steps, place;
} turns;

void WatchTurns(uint32_t now, float nose, Vector3 forward)
{
    int to = After(game.direction, machine::NextKey());
    if (phase == Phase::PLAYING && to != game.direction && (pressed.empty() || pressed.back().cell != headAt)) {
        pressed.push_back({machine::PressedAt(), to, headAt});
        turns.place += nose - static_cast<float>(headAt);
    }
    // a third of the way around counts as a turn
    while (!pressed.empty()) {
        int direction = pressed.front().direction;
        if (forward.x * static_cast<float>(STEP_X[direction]) + forward.z * static_cast<float>(STEP_Y[direction]) < 0.5f)
            break;
        float took = static_cast<float>(static_cast<int32_t>(now - pressed.front().at)) * 1e-3f;
        turns.count++;
        turns.time += took;
        turns.longest = std::max(turns.longest, took);
        turns.steps += took * 1e3f / static_cast<float>(stepUntil - stepFrom);
        pressed.erase(pressed.begin());
    }
}

// --- One picture

// What changes by itself while time goes by.
void Live(float time, float nose, float tail)
{
    auto toward = [time](float &value, float target, float perSecond) {
        float step = perSecond * time;
        value = value < target ? std::min(target, value + step) : std::max(target, value - step);
    };
    MoveBits(time);
    for (float &meal : meals)
        meal += 7.0f * time;
    std::erase_if(meals, [=](float meal) { return meal > nose - tail; });
    for (size_t i = 0; i < baits.size(); i++) {
        if (baits[i].eaten && nose >= baits[i].place + 0.12f) {
            Bait bait = baits[i];
            baits.erase(baits.begin() + static_cast<std::ptrdiff_t>(i--));
            if (phase != Phase::TITLE)
                Swallow(bait);
        }
    }
    toward(flash, 0, 3.2f);
    toward(crash, 0, 1.1f);
    if (exitOpen)
        toward(shutOut, 0, 1.8f);
    toward(lightOut, exitOpen ? 1.0f : 0.0f, 2.5f);
    // the bars come up behind its tail
    if (entranceShut && tail >= 0.9f)
        toward(shutIn, 1, 4.0f);
    if (phase != Phase::TITLE)
        toward(lightIn, tail > -1.0f ? 0.0f : 1.0f, 2.0f);
    float wanted = 0;
    if (goingDark || (phase == Phase::CRASHED && !game.game_over && seconds - phaseAt > 0.34f))
        wanted = 1;
    toward(dark, wanted, wanted > dark ? 4.5f : 2.8f);
}

void Draw(uint32_t now, bool paused)
{
    static uint32_t before = now;
    float time = std::min(0.1f, static_cast<float>(now - before) * 1e-6f);
    before = now;
    if (paused)
        time = 0;
    seconds += time;

    bool title = phase == Phase::TITLE, ending = phase == Phase::ENDING;
    if (!paused && (phase == Phase::WAITING || phase == Phase::PLAYING) && !game.maze_over && !game.dead)
        Aim(After(game.direction, machine::NextKey()));
    MendShifts(time);
    float done = StepDone(now);
    if (phase == Phase::WAITING)
        done = Smooth(done);
    float nose = Mix(noseFrom, noseTo, done), tail = Mix(tailFrom, tailTo, done);
    if (ending) {
        constexpr float LENGTH = 61;
        float left = 1.0f - Clamp(RoofAge() / ROOF_TIME);
        nose = Mix(RoofLength(), -1.0f, left * std::sqrt(left));
        tail = nose - LENGTH;
        roof.nose = nose;
        roof.raised = Smooth((RoofAge() - ROOF_TIME + 0.8f) / 1.8f);
    }
    noseNow = nose;
    Live(time, nose, tail);

    static render::Scene scene;
    scene.seconds = seconds;
    scene.maze = maze;
    scene.apart = twoMazes ? 1.0f : 0.0f;
    scene.sky = title || ending ? 1.0f : 0.0f;
    scene.above = ending ? 13.0f : 0.0f;

    // the part of its way that is not in the light on the stairs
    constexpr float LIGHT = static_cast<float>(HEIGHT) + 0.5f - art::LIGHT_IN;
    float end = nose + 100;
    if (phase == Phase::LEAVING)
        end = static_cast<float>(exitAt) + 1.5f - art::LIGHT_OUT;
    constexpr float SPACING = 0.25f;
    float from = std::max(tail, LIGHT), neck = std::min(nose - 0.72f, end);
    scene.rings.clear();
    auto ring = [&](float along) {
        float toTail = along - tail, toNose = nose - along;
        float radius = 0.31f * std::pow(Clamp((toTail + 0.05f) / 3.6f), 0.62f);
        radius *= 1.0f - 0.16f * std::exp(-(toNose - 0.7f) * (toNose - 0.7f) * 2.2f);  // the neck
        for (float meal : meals)
            radius += 0.115f * std::exp(-(toNose - meal) * (toNose - meal) * 3.2f) * Clamp(toTail / 2.0f);
        Place place = PlaceAt(along, WAVES * Clamp(toTail) * Clamp(toNose * 0.5f + 0.3f));
        scene.rings.push_back({place.at, place.forward, std::max(0.012f, radius), along - nose});
    };
    if (neck > from) {
        ring(from);
        for (float along = std::floor(from / SPACING + 1.0f) * SPACING; along < neck - 0.02f; along += SPACING) {
            if (along > from + 0.02f)
                ring(along);
        }
        ring(neck);
    }
    // the head looks from its middle to its nose, which is at the front
    Place front = PlaceAt(nose, WAVES * 0.8f), behind = PlaceAt(nose - 0.95f, WAVES * 0.8f);
    Vector3 forward = Normalize(front.at - behind.at);
    WatchTurns(now, nose, forward);
    Vector3 right = Normalize(Vector3{-forward.z, 0, forward.x}), up = Cross(right, forward);
    constexpr float SIZE = 1.08f;
    Vector3 middle = front.at - forward * (0.58f * SIZE + 0.12f * crash);
    scene.head.columns[0] = {right.x * SIZE, right.y * SIZE, right.z * SIZE, 0};
    scene.head.columns[1] = {up.x * SIZE, up.y * SIZE, up.z * SIZE, 0};
    scene.head.columns[2] = {-forward.x * SIZE, -forward.y * SIZE, -forward.z * SIZE, 0};
    scene.head.columns[3] = {middle.x, middle.y, middle.z, 1};
    scene.snake = true;
    scene.headHidden = nose - 0.5f > end || nose - 0.35f < LIGHT;
    float flick = std::fmod(seconds, 1.7f);
    scene.tongue = flick < 0.42f ? std::sin(flick / 0.42f * PI) * (0.75f + 0.25f * std::sin(flick * 60.0f)) : 0.0f;

    scene.apples.clear();
    for (const Bait &bait : baits) {
        float age = seconds - bait.born;
        float size = age < 0.35f ? Smooth(age / 0.25f) * (1.0f + 0.35f * std::sin(Clamp(age / 0.35f) * PI)) : 1.0f;
        float number = static_cast<float>(bait.x * 7 + bait.y * 3);
        scene.apples.push_back({{art::CELL_X(static_cast<float>(bait.x)), 0.40f + 0.05f * std::sin(seconds * 3.0f + number), art::CELL_Z(static_cast<float>(bait.y))},
                                std::max(0.02f, size), seconds * 1.2f + number});
    }
    scene.sparks.clear();
    for (const Bit &bit : bits)
        scene.sparks.push_back({bit.at, bit.colour * Clamp(bit.life * 4.0f), bit.size});

    scene.lantern = middle + forward * 0.5f + Vector3{0, 1.25f, 0};
    scene.lanternColour = Mix(Vector3{0.20f, 0.62f, 0.14f} * (1.0f + 0.6f * flash), Vector3{1.0f, 0.12f, 0.04f}, Clamp(crash * 2.0f));
    scene.reach = 5.5f + 1.5f * flash + 3.0f * crash;
    if (scene.headHidden)
        scene.lanternColour = Vector3{0, 0, 0};
    scene.shutIn = shutIn;
    scene.shutOut = shutOut;
    scene.lightIn = lightIn;
    scene.lightOut = lightOut;
    scene.dark = dark;

    if (title) {
        float swing = std::sin(seconds * 0.13f);
        scene.eye = {swing * 7.0f - 1.0f, 4.6f, 18.5f};
        scene.target = scene.eye + Vector3{swing * 0.8f, -0.6f, -28.0f};
        scene.view = 0.80f;
    } else if (ending) {
        Shot shot = RoofShot();
        scene.eye = shot.eye;
        scene.target = shot.target;
        scene.view = shot.view;
    } else {
        // the camera does not go into the light
        Place seen = PlaceAt(std::min(nose, end), 0);
        MoveCamera(nose < end ? front.at : seen.at, nose < end ? forward : seen.forward, time);
        Shot shot = ShotOf(mode);
        if (modeChange < 1) {
            Shot last = ShotOf(modeBefore);
            float t = Smooth(modeChange);
            shot = {Mix(last.eye, shot.eye, t), Mix(last.target, shot.target, t), Mix(last.view, shot.view, t)};
        }
        // a blow
        float shake = crash * crash * 0.35f;
        Vector3 shaken{std::sin(seconds * 71.0f) * shake, std::sin(seconds * 83.0f) * shake, 0};
        scene.eye = shot.eye + shaken;
        scene.target = shot.target + shaken;
        scene.view = shot.view;
    }
    // what the camera does not show, the snake smells
    scene.pointers.clear();
    if (phase == Phase::PLAYING && mode != TOWER) {
        auto point = [&](float x, float y, Vector3 colour) {
            Vector3 to{art::CELL_X(x) - front.at.x, 0, art::CELL_Z(y) - front.at.z};
            float screenX = 0, screenY = 0;
            if (render::Project(front.at + to, screenX, screenY) && screenX > 10 && screenX < render::Across() - 10 && screenY > 10 && screenY < 710)
                return;
            Vector3 toward = Normalize(to);
            scene.pointers.push_back({Vector3{middle.x, 0.1f, middle.z} + toward * (1.45f + 0.08f * std::sin(seconds * 7.0f)), toward, colour});
        };
        for (const Bait &bait : baits) {
            if (!bait.eaten)
                point(static_cast<float>(bait.x), static_cast<float>(bait.y), {0.95f, 0.22f, 0.10f});
        }
        if (exitOpen)
            point(DOOR, 1, {0.30f, 0.90f, 0.12f});
    }
    render::Draw(scene);

    using render::Align;
    const float centre = render::Across() * 0.5f;
    if (title) {
        float shown = Smooth(seconds * 0.8f) * (1.0f - dark) * (1.0f - Smooth(page.shown * 1.5f));
        render::Text(88, 84, 104, GREEN, shown, "SNAKE");
        render::Text(88, 226, 104, GREEN, shown, "BYTE");
        if (std::fmod(seconds, 1.4f) < 1.0f)
            render::Text(centre, 512, 26, PALE, shown, "PRESS START", Align::MIDDLE);
        render::Text(centre, 652, 14, GREEN, shown * 0.8f, "@ 2026 CLAUDE & JONAS FOLLESOE", Align::MIDDLE);
    } else if (ending) {
        DrawEndingWords();
    } else {
        float whole = mode == TOWER ? modeChange : modeBefore == TOWER ? 1 - modeChange : 0;
        DrawMap(nose + 0.001f, tail, 1 - whole);
        if (page.now == Page::NOTHING)
            DrawPanel();
        DrawWords(paused);
    }
    DrawPages(time);
    render::Show();
}

}  // namespace

bool Start()
{
    if (!render::Start())
        return false;
    SetTitleMaze();
    return true;
}

void TakeSettings()
{
    choice = std::clamp(static_cast<int>(scores::table.music), 0, COUNT - 1);
}

void Title()
{
    phase = Phase::TITLE;
    page.next = page.now = Page::NOTHING;
    page.shown = 0;
    page.rank = -1;
    const float from = seconds;
    SetTitleMaze();
    dark = 1;
    bits.clear();
    machine::TookStart();
    noseFrom = noseTo = -1;
    constexpr uint32_t STEP = 150000;
    stepUntil = machine::Now();
    goingDark = false;
    while (!goingDark || dark < 1) {
        if (static_cast<int32_t>(machine::Now() - stepUntil) >= 0) {
            stepFrom = stepUntil;
            stepUntil += STEP;
            Wander();
        }
        // nobody there? Then this is who they have to beat
        page.next = scores::table.places[0].score > 0 && std::fmod(seconds - from, 27.0f) > 17.0f ? Page::LIST : Page::NOTHING;
        if (!goingDark && machine::TookStart()) {
            goingDark = true;
            sound::Play(sound::START);
            machine::Rumble(0.3f, 0.3f, 120);
        }
        machine::Frame();
    }
}

void Open()
{
    goingDark = atTheTop = false;
    lastMaze = 0;
    scoreShown = 0;
    page.next = Page::NOTHING;
    banner.until = points.born = -10;
    ChangeMode(mode);
    modeChange = 1;
}

void UseCamera(int number)
{
    ChangeMode(static_cast<Mode>(number % MODES));
    modeChange = 1;
}

void Over(int lasted)
{
    phase = Phase::OVER;
    char score[48];
    std::snprintf(score, sizeof score, "SCORE %d", static_cast<int>(game.score));
    Say("GAME OVER", score, RED, 3600);
    sound::Play(sound::OVER);
    WaitForStart(0.8f, 3.6f);
    banner.until = seconds + 0.3f;

    page.lasted = lasted;
    page.rank = scores::Enter(game.score, lasted);
    page.next = Page::RESULT;
    sound::Music(sound::MOONLIGHT);
    if (page.rank >= 0)
        sound::Play(sound::PERFECT);
    WaitForStart(0.5f, 12);
    if (scores::table.places[0].score > 0) {
        page.next = Page::LIST;
        if (page.rank >= 0) {
            WaitForStart(0.4f, 0.4f);
            WriteName();
        }
    }
    if (page.rank >= 0 || scores::table.music != choice) {
        scores::table.music = choice;
        scores::Save();
    }
    if (page.next == Page::LIST)
        WaitForStart(0.3f, 7);
    goingDark = true;
    while (dark < 1)
        machine::Frame();
    goingDark = false;
}

void Ending()
{
    phase = Phase::ENDING;
    std::memset(kinds, 0, sizeof kinds);
    BuildKinds(frame);
    baits.clear();
    bits.clear();
    const bool climbing = lastMaze != 0;
    maze = 1 - maze;
    twoMazes = climbing;
    ShowMaze(maze, MAZES, true);
    PutSnake();
    if (roof.way.empty())
        PlanRoof();
    roof.nose = -1;
    roof.raised = 0;
    roof.from = seconds;
    entranceShut = exitOpen = goingDark = false;
    shutIn = shutOut = lightOut = crash = 0;
    lightIn = 1.2f;
    dark = climbing ? 0.0f : 1.0f;
    // everything is a floor lower now
    const Vector3 lower{0, -art::RISE, art::NEXT_Z};
    roofBegin = ShotOf(mode);
    if (climbing) {
        roofBegin.eye = roofBegin.eye + lower;
        roofBegin.target = roofBegin.target + lower;
    }
    sound::Music(sound::MOONLIGHT);
    machine::TookStart();
    std::printf("snake-byte: on the roof\n");
    bool there = false;
    float next = ROOF_TIME + 0.4f;
    while (!goingDark || dark < 1) {
        if (!there && RoofAge() > ROOF_TIME) {
            there = true;
            sound::Play(sound::PERFECT);
            machine::Rumble(0.5f, 0.5f, 300);
        }
        if (RoofAge() > next && !goingDark) {
            Burst();
            next = RoofAge() + 0.35f + 0.6f * Dice();
        }
        bool pressed = machine::TookStart();
        if (pressed && !goingDark && RoofAge() > 1.5f) {
            goingDark = true;
            sound::Play(sound::START);
        }
        machine::Frame();
    }
    // the first maze begins as it did in the beginning
    goingDark = false;
    lastMaze = 0;
    bits.clear();
}

#ifndef ENDING_IN_TESTS
#define ENDING_IN_TESTS false  // a recording of the last maze goes on to the roof
#endif

void Clear()
{
    if (atTheTop && (!machine::Recorded() || ENDING_IN_TESTS)) {
        // the rules go straight on with the first maze, and this takes them no time
        uint32_t from = machine::Now();
        Ending();
        machine::StartClock();
        machine::TakeOffWatch(machine::Now() - from);
    }
    atTheTop = false;
    building = true;
    std::memset(kinds, 0, sizeof kinds);
    baits.clear();
}

static bool headMoved, tailMoved;

void Draw(int picture, int x, int y)
{
    if (building) {
        if (picture >= PICTURE_BRICK && picture < PICTURE_HEAD)
            kinds[x][y] = art::WALL;
        else if (picture == PICTURE_EMPTY)
            kinds[x][y] = art::FLOOR;
    } else if (x == DOOR && y == HEIGHT && picture >= PICTURE_BRICK && picture < PICTURE_HEAD) {
        entranceShut = true;
    } else if (y == 1 && picture == PICTURE_BRICK + 20 && !exitOpen) {
        OpenExit();
    }
    if (picture == PICTURE_APPLE)
        baits.push_back({x, y, seconds, false, 0});
    if (picture >= PICTURE_HEAD && picture < PICTURE_HEAD + 8) {
        auto direction = static_cast<uint8_t>((picture - PICTURE_HEAD) >> 1);
        Aim(direction);
        headAt++;
        headMoved = true;
        Bite(x, y);
    }
    if (picture >= PICTURE_TAIL && picture < PICTURE_TAIL + 8) {
        tailAt++;
        tailMoved = true;
    }
}

void Step(uint32_t from, uint32_t until, bool pause)
{
    static int extraBefore;
    stepFrom = from;
    stepUntil = until;
    if (building) {
        Enter();
        headMoved = tailMoved = false;
        extraBefore = 0;
        return;
    }
    noseFrom = noseTo;
    tailFrom = tailTo;
    bool leaving = game.maze_over && game.all_eaten && !headMoved;
    if (leaving) {
        if (phase != Phase::LEAVING) {
            phase = Phase::LEAVING;
            phaseAt = seconds;
            exitAt = headAt;
            atTheTop = game.maze == MAZES;
            if (game.flawless) {
                char text[48];
                std::snprintf(text, sizeof text, "+%d", static_cast<int>(10 * (game.stage + 1) * game.maze));
                Say("PERFECT", text, AMBER, 1.6f);
                sound::Play(sound::PERFECT);
            } else {
                sound::Play(sound::CLIMB);
            }
        }
        for (int i = 0; i < (pause ? 5 : 1); i++) {
            Cell last = CellAt(headAt);
            CellAt(++headAt) = {DOOR, last.y - 1, UP, UP};
        }
        if (pause)
            tailAt += 4;
    } else if (headMoved && phase == Phase::WAITING) {
        phase = Phase::PLAYING;
    }
    if (game.dead) {
        // the head is in the wall now, and the nose stays in front of it
        if (phase != Phase::CRASHED)
            Crash(PlaceAt(noseTo, 0).at);
    } else {
        Aim(CellAt(headAt).out);
        noseTo = static_cast<float>(headAt + 1);
        tailTo = static_cast<float>(std::min(tailAt, headAt - FIRST_LENGTH));
    }
    if (game.extra > extraBefore) {
        sound::Play(sound::LATE);
        machine::Rumble(0.4f, 0.4f, 220);
        Say("TOO LATE", "THREE MORE APPLES", AMBER, 1.3f);
    }
    if (phase == Phase::PLAYING && !game.all_eaten && game.timer <= 20 && game.timer % 4 == 0)
        sound::Play(sound::TICK);
    extraBefore = game.extra;
    headMoved = tailMoved = false;
}

void TellTurns()
{
    if (turns.count > 0) {
        auto count = static_cast<float>(turns.count);
        std::printf("snake-byte: %d turns, from the key to a third of the turn %.1f ms (longest %.1f), %.2f steps; the key came when the nose was %.2f cells into the cell to turn in\n",
                    turns.count, static_cast<double>(turns.time / count), static_cast<double>(turns.longest), static_cast<double>(turns.steps / count),
                    static_cast<double>(turns.place / count));
    }
    turns = {};
    pressed.clear();
}

void Frame(uint32_t now, bool paused)
{
    // on the title and on the roof there is no other camera
    if (machine::TookCamera() && phase != Phase::TITLE && phase != Phase::ENDING) {
        ChangeMode(static_cast<Mode>((mode + 1) % MODES));
        if (phase != Phase::OVER)
            Say("", MODE_NAMES[mode], PALE, 1.2f);
    }
    if (paused) {
        int side = machine::TookSide();
        if (side != 0) {
            choice = (choice + side + COUNT) % COUNT;
            PlayTune();
            sound::Play(sound::TICK);
        }
    }
    sound::SetLoudness(paused ? 0.75f : 1.0f);
    // while somebody plays down here, the stones for the next part of the tower are cut
    render::Prepare(phase == Phase::TITLE ? 1 : phase == Phase::ENDING ? 0 : (art::ZoneOf(game.maze) + 1) % art::ZONES);
    Draw(now, paused);
}

}  // namespace view
