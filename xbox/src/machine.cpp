// The Xbox: the clock, the controller, and what the rules ask a machine for. See machine.hpp.

#include "machine.hpp"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <utility>
#include <vector>

#include "game.hpp"
#include "view.hpp"

namespace machine {

namespace {

// A game that falls further behind than this, in microseconds, does not try to catch up.
constexpr int32_t LATE = 100000;

SDL_Gamepad *pad = nullptr;  // the one that is played with. Any other one takes over with START
std::vector<SDL_Gamepad *> pads;
bool padLost = false;        // nobody has held it since, and the game is not paused yet
Steering steering = Steering::SCREEN;
bool startPressed = false;
int sidePushed = 0;
bool cameraPressed = false;
bool paused = false;
uint64_t watch = 0;  // when the game would have begun without the pauses

// --- Something to fill in

bool form = false;
std::vector<Press> presses;
int stickSide = 4, heldSide = 4;
uint32_t heldSince = 0;

// --- Keys: whatever the thumbs do is typed, as on the original's keyboard

constexpr size_t TYPED_AHEAD = 4;
struct Key {
    int key;
    uint32_t at;
};
std::vector<Key> typed;

enum { UP, LEFT, DOWN_, RIGHT, NOWHERE };
constexpr int KEYS[4] = {KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT};

void Type(int key)
{
    // a pause is never too much
    if (typed.size() < TYPED_AHEAD || key == KEY_PAUSE)
        typed.push_back({key, Now()});
}

// A thumb has gone to one side.
void Push(int side)
{
    if (form) {
        constexpr Press PRESSES[4] = {Press::UP, Press::LEFT, Press::DOWN, Press::RIGHT};
        presses.push_back(PRESSES[side]);
        return;
    }
    if (paused) {
        sidePushed = side == LEFT ? -1 : side == RIGHT ? 1 : sidePushed;
        return;
    }
    if (steering == Steering::SCREEN)
        Type(KEYS[side]);
    else if (side == LEFT)
        Type(KEY_TURN_LEFT);
    else if (side == RIGHT)
        Type(KEY_TURN_RIGHT);
}

void PressButton(int button)
{
    if (form) {
        if (button == SDL_GAMEPAD_BUTTON_SOUTH)
            presses.push_back(Press::NEXT);
        if (button == SDL_GAMEPAD_BUTTON_EAST || button == SDL_GAMEPAD_BUTTON_BACK)
            presses.push_back(Press::BACK);
        if (button == SDL_GAMEPAD_BUTTON_START)
            presses.push_back(Press::DONE);
        if (button < SDL_GAMEPAD_BUTTON_DPAD_UP || button > SDL_GAMEPAD_BUTTON_DPAD_RIGHT)
            return;
    }
    switch (button) {
    case SDL_GAMEPAD_BUTTON_DPAD_UP: return Push(UP);
    case SDL_GAMEPAD_BUTTON_DPAD_LEFT: return Push(LEFT);
    case SDL_GAMEPAD_BUTTON_DPAD_DOWN: return Push(DOWN_);
    case SDL_GAMEPAD_BUTTON_DPAD_RIGHT: return Push(RIGHT);
    case SDL_GAMEPAD_BUTTON_NORTH: cameraPressed = true; return;
    case SDL_GAMEPAD_BUTTON_START:
        startPressed = true;
        Type(KEY_PAUSE);
        return;
    case SDL_GAMEPAD_BUTTON_SOUTH:
        startPressed = true;
        if (paused)
            Type(KEY_PAUSE);
        return;
    case SDL_GAMEPAD_BUTTON_BACK:
        if (paused) {
            Type(KEY_PAUSE);
            Type(KEY_END_GAME);
        }
        return;
    default: break;
    }
    if (paused)
        return;
    if (button == SDL_GAMEPAD_BUTTON_WEST)
        Type(KEY_TURN_LEFT);
    if (button == SDL_GAMEPAD_BUTTON_EAST)
        Type(KEY_TURN_RIGHT);
    // what Ctrl+Q and Ctrl+I did
    if (button == SDL_GAMEPAD_BUTTON_LEFT_SHOULDER)
        Type(KEY_NEXT_MAZE);
    if (button == SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER)
        Type(KEY_NEXT_STAGE);
}

float Axis(SDL_GamepadAxis axis)
{
    return pad != nullptr ? std::max(-1.0f, static_cast<float>(SDL_GetGamepadAxis(pad, axis)) / 32767.0f) : 0.0f;
}

// The stick counts as pushed from half of its way, until it is back at a third. It has to lean clearly more to another
// side before that side is the one, so that a thumb near a corner does not steer back and forth.
void ReadStick()
{
    constexpr float PUSHED = 0.5f, LET_GO = 0.33f, CLEARLY = 1.25f;
    int &side = stickSide;
    float x = Axis(SDL_GAMEPAD_AXIS_LEFTX), y = Axis(SDL_GAMEPAD_AXIS_LEFTY);
    float across = std::fabs(x), along = std::fabs(y);
    if (std::max(across, along) < (side == NOWHERE ? PUSHED : LET_GO)) {
        side = NOWHERE;
        return;
    }
    if (side == UP || side == DOWN_)
        along *= CLEARLY;
    if (side == LEFT || side == RIGHT)
        across *= CLEARLY;
    int now = across > along ? (x < 0 ? LEFT : RIGHT) : (y < 0 ? UP : DOWN_);
    if (now != side)
        Push(now);
    side = now;
}

void ReadTriggers()
{
    static bool held[2];
    const SDL_GamepadAxis axes[2] = {SDL_GAMEPAD_AXIS_LEFT_TRIGGER, SDL_GAMEPAD_AXIS_RIGHT_TRIGGER};
    for (int i = 0; i < 2; i++) {
        float pressed = Axis(axes[i]);
        if (pressed > 0.5f && !held[i] && !paused)
            Type(i == 0 ? KEY_TURN_LEFT : KEY_TURN_RIGHT);
        held[i] = pressed > (held[i] ? 0.3f : 0.5f);
    }
}

// Who holds a thumb up or down goes through the letters.
void RepeatPress()
{
    constexpr int32_t FIRST = 380000, NEXT = 75000;
    int side = NOWHERE;
    if (stickSide == UP || (pad != nullptr && SDL_GetGamepadButton(pad, SDL_GAMEPAD_BUTTON_DPAD_UP)))
        side = UP;
    if (stickSide == DOWN_ || (pad != nullptr && SDL_GetGamepadButton(pad, SDL_GAMEPAD_BUTTON_DPAD_DOWN)))
        side = DOWN_;
    if (side != heldSide) {
        heldSide = side;
        heldSince = Now() + FIRST - NEXT;
    }
    if (side != NOWHERE && static_cast<int32_t>(Now() - heldSince) > NEXT) {
        heldSince += NEXT;
        Push(side);
    }
}

void AddPad(SDL_JoystickID which)
{
    SDL_Gamepad *added = SDL_OpenGamepad(which);
    if (added == nullptr)
        return;
    if (std::find(pads.begin(), pads.end(), added) == pads.end())
        pads.push_back(added);
    if (pad == nullptr)
        pad = added;
}

void RemovePad(SDL_JoystickID which)
{
    auto removed = std::find_if(pads.begin(), pads.end(), [which](SDL_Gamepad *one) { return SDL_GetGamepadID(one) == which; });
    if (removed == pads.end())
        return;
    SDL_Gamepad *gone = *removed;
    pads.erase(removed);
    if (gone == pad) {
        pad = pads.empty() ? nullptr : pads.front();
        padLost = !paused;
    }
    SDL_CloseGamepad(gone);
}

void ReadPad()
{
    SDL_Event event;
    while (SDL_PollEvent(&event)) {
        if (event.type == SDL_EVENT_GAMEPAD_ADDED)
            AddPad(event.gdevice.which);
        if (event.type == SDL_EVENT_GAMEPAD_REMOVED)
            RemovePad(event.gdevice.which);
        if (event.type == SDL_EVENT_GAMEPAD_BUTTON_DOWN) {
            SDL_Gamepad *from = SDL_GetGamepadFromID(event.gbutton.which);
            if (event.gbutton.button == SDL_GAMEPAD_BUTTON_START && from != nullptr)
                pad = from;
            if (from == pad)
                PressButton(event.gbutton.button);
        }
    }
    ReadStick();
    ReadTriggers();
    if (form)
        RepeatPress();
}

// --- The clock

uint32_t due;    // when the original would have been done with everything so far
uint32_t began;  // the same, when it began with the latest

// --- Recordings of the original, for the tests

struct Recording {
    std::vector<int> keys;
    std::vector<uint32_t> pauses;  // everything the original knew at each pause, as one number
    size_t key = 0;
    size_t pause = 0;
    size_t wrong = 0;
    bool paced = false;  // at the speed of a game, with pictures: the number is 1 more than that of the camera
};
Recording *recording = nullptr;
uint8_t screen[40][HEIGHT + 2];
uint32_t slowest;  // the longest time between two pictures

// A recording knows its keys only by step. So that there is something to see before the step, each one is pressed at some
// moment of the step before, a different one each time.
uint32_t PressOf(size_t key)
{
    auto part = static_cast<float>(key) * 0.618034f;
    part -= std::floor(part);
    return began + static_cast<uint32_t>(static_cast<float>(due - began) * part);
}

uint32_t NumberOf(const char *text)
{
    uint32_t number = 2166136261u;
    for (; *text != 0; text++)
        number = (number ^ static_cast<uint8_t>(*text)) * 16777619u;
    return number;
}

// The same line as in ../../megadrive/test/host.c
void Compare(int rounds)
{
    const Game *g = &game;
    uint32_t field = 0, picture = 0;
    for (int x = 1; x <= WIDTH; x++) {
        for (int y = 1; y <= HEIGHT; y++) {
            field = field * 31 + g->field[x][y];
            picture = picture * 31 + (screen[x][y] == PICTURE_EMPTY ? 0 : screen[x][y]);
        }
    }
    for (int y = 11; y <= 19; y++)
        picture = picture * 31 + (screen[32][y] == PICTURE_EMPTY ? 0 : screen[32][y]);
    char line[512];
    std::snprintf(line, sizeof line,
                  "%d head %ld,%ld,%d tail %ld,%ld,%d apples %ld+%ld maze %ld stage %ld lives %ld growing %ld timer %ld delay %ld/%ld "
                  "score %ld flags %d%d%d%d%d seed %lu field %08lx picture %08lx",
                  rounds, long(g->head_x), long(g->head_y), g->direction, long(g->tail_x), long(g->tail_y), g->tail_direction, long(g->apples),
                  long(g->extra), long(g->maze), long(g->stage), long(g->lives), long(g->growing), long(g->timer), long(g->delay),
                  long(g->first_delay), long(g->score), g->all_eaten, g->maze_over, g->dead, g->game_over, g->flawless,
                  static_cast<unsigned long>(g->seed), static_cast<unsigned long>(field), static_cast<unsigned long>(picture));
    if (recording->pause < recording->pauses.size() && NumberOf(line) != recording->pauses[recording->pause] && recording->wrong++ == 0)
        std::printf("snake-byte: pause %u is not as in the original: %s\n", static_cast<unsigned>(recording->pause + 1), line);
    if (++recording->pause >= recording->pauses.size())
        game.game_over = true;
}

}  // namespace

bool Start()
{
    if (!SDL_Init(SDL_INIT_VIDEO | SDL_INIT_GAMEPAD)) {
        std::printf("snake-byte: SDL_Init: %s\n", SDL_GetError());
        return false;
    }
    return true;
}

uint32_t Now()
{
    return static_cast<uint32_t>(SDL_GetTicksNS() / 1000);
}

void StartClock()
{
    due = began = Now();
    typed.clear();
    if (pad != nullptr)
        padLost = false;
}

void SetSteering(Steering now)
{
    steering = now;
}

int NextKey()
{
    if (recording != nullptr) {
        bool pressed = recording->key < recording->keys.size() && static_cast<int32_t>(Now() - PressOf(recording->key)) >= 0;
        return pressed ? recording->keys[recording->key] : 0;
    }
    return typed.empty() ? 0 : typed.front().key;
}

uint32_t PressedAt()
{
    if (recording != nullptr)
        return PressOf(recording->key);
    return typed.empty() ? Now() : typed.front().at;
}

bool TookStart()
{
    return std::exchange(startPressed, false);
}

bool TookCamera()
{
    return std::exchange(cameraPressed, false);
}

int TookSide()
{
    return std::exchange(sidePushed, 0);
}

void OpenForm(bool open)
{
    form = open;
    presses.clear();
    heldSide = NOWHERE;
}

Press TookPress()
{
    if (presses.empty())
        return Press::NOTHING;
    Press press = presses.front();
    presses.erase(presses.begin());
    return press;
}

bool Recorded()
{
    return recording != nullptr;
}

void StartWatch()
{
    watch = SDL_GetTicksNS() / 1000;
}

int WatchSeconds()
{
    return static_cast<int>((SDL_GetTicksNS() / 1000 - watch) / 1000000);
}

void TakeOffWatch(uint32_t microseconds)
{
    watch += microseconds;
}

float LookX()
{
    float x = Axis(SDL_GAMEPAD_AXIS_RIGHTX);
    return std::fabs(x) < 0.25f ? 0.0f : x;
}

float LookY()
{
    float y = Axis(SDL_GAMEPAD_AXIS_RIGHTY);
    return std::fabs(y) < 0.25f ? 0.0f : y;
}

void Rumble(float heavy, float light, int milliseconds)
{
    if (pad != nullptr)
        SDL_RumbleGamepad(pad, static_cast<Uint16>(heavy * 65535.0f), static_cast<Uint16>(light * 65535.0f), static_cast<Uint32>(milliseconds));
}

void Frame()
{
    static uint32_t before = Now();
    ReadPad();
    uint32_t now = Now();
    slowest = std::max(slowest, now - before);
    before = now;
    view::Frame(now, paused);
}

bool PlayRecordings()
{
    unsigned played = 0, steps = 0, wrong = 0;
    for (int i = 1; i <= 99; i++) {
        char name[32];
        std::snprintf(name, sizeof name, "D:\\test\\recordings\\%02d.txt", i);
        std::FILE *file = std::fopen(name, "r");
        if (file == nullptr)
            break;
        Recording now;
        int minutes = 0, seconds = 0, paced = 0, key = 0;
        unsigned long pause = 0;
        if (std::fscanf(file, "%d %d %d", &minutes, &seconds, &paced) != 3) {
            std::fclose(file);
            break;
        }
        now.paced = paced != 0;
        while (std::fscanf(file, "%d %lx", &key, &pause) == 2) {
            // the original looks for a key less often than it pauses
            if (key >= 0)
                now.keys.push_back(key);
            if (pause != 0)
                now.pauses.push_back(static_cast<uint32_t>(pause));
        }
        std::fclose(file);
        recording = &now;
        std::memset(screen, 0, sizeof screen);
        set_clock(minutes, seconds);
        if (now.paced) {
            view::Open();
            view::UseCamera(paced - 1);
        }
        StartClock();
        slowest = 0;
        uint32_t from = Now();
        uint32_t expected = due;
        play(1);
        expected = due - expected;
        if (now.paced) {
            auto took = static_cast<double>(Now() - from);
            view::TellTurns();
            std::printf("snake-byte: pace of %02d: %.3f s, the original %.3f s; longest time for a picture %.1f ms\n", i, took / 1e6,
                        static_cast<double>(expected) / 1e6, static_cast<double>(slowest) / 1e3);
        }
        recording = nullptr;
        // the pauses that never came are wrong as well
        now.wrong += now.pauses.size() - std::min(now.pause, now.pauses.size());
        played++;
        steps += static_cast<unsigned>(now.pauses.size());
        wrong += static_cast<unsigned>(now.wrong);
        if (now.wrong != 0)
            std::printf("snake-byte: recording %02d: FAIL, %u of %u pauses are wrong\n", i, static_cast<unsigned>(now.wrong),
                        static_cast<unsigned>(now.pauses.size()));
    }
    if (played == 0)
        return false;
    std::printf("snake-byte: recordings: %s, %u games, %u pauses, %u wrong\n", wrong == 0 ? "PASS" : "FAIL", played, steps, wrong);
    return true;
}

}  // namespace machine

// --- What the rules ask for (../../megadrive/src/rules.h)

using namespace machine;

extern "C" {

int next_key(void)
{
    if (recording != nullptr) {
        if (recording->key < recording->keys.size())
            return recording->keys[recording->key++];
        // after the last key nothing may wait for another, neither for one nor for the end of them
        static bool one;
        return (one = !one) ? 0 : -1;
    }
    if (typed.empty())
        return 0;
    int key = typed.front().key;
    typed.erase(typed.begin());
    return key;
}

void idle(void)
{
    if (recording != nullptr)
        return;
    uint32_t from = Now();
    padLost = false;
    paused = true;
    Frame();
    paused = false;
    due = began = Now();
    TakeOffWatch(due - from);
}

void work(uint32_t microseconds)
{
    due += microseconds;
}

// The counting loop took the 8086 91 clocks a round, and a little more when the screen was using the memory: 18.5
// microseconds.
void count_to(int rounds)
{
    due += 62u + static_cast<uint32_t>(rounds) * 18u + static_cast<uint32_t>(rounds >> 1);
    if (recording != nullptr) {
        Compare(rounds);
        if (!recording->paced)
            return;
    }
    if (static_cast<int32_t>(Now() - due) > LATE) {
        began += Now() - due;
        due = Now();
    }
    view::Step(began, due, rounds == LONG_PAUSE);
    while (static_cast<int32_t>(due - Now()) > 0)
        Frame();
    began = due;
    // what was pressed since the last picture still counts for the step that comes now
    if (recording == nullptr)
        ReadPad();
    // Without a controller the game waits. The rules forget the keys when they build a maze, so this asks after every step
    if (recording == nullptr && padLost && (typed.empty() || typed.front().key != KEY_PAUSE))
        typed.insert(typed.begin(), {KEY_PAUSE, Now()});
}

void clear_screen(void)
{
    std::memset(screen, 0, sizeof screen);
    if (recording == nullptr || recording->paced)
        view::Clear();
}

void draw(int picture, int x, int y)
{
    screen[x][y] = static_cast<uint8_t>(picture);
    if (recording == nullptr || recording->paced)
        view::Draw(picture, x, y);
}

void draw_bar(int picture, int y)
{
    screen[32][y] = static_cast<uint8_t>(picture);
}

void show_panel(void) {}
void show_score(void) {}

}
