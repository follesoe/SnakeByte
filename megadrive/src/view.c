/* What the player sees of the game. See view.h. */

#include "view.h"
#include "art.h"
#include "machine.h"
#include "mazes.h"
#include "music.h"
#include "rules.h"
#include "screens.h"
#include "sound.h"
#include "video.h"

#define ON(palette, tile) (LIT | PALETTE(palette) | (tile))

/* Directions, and how the snake goes through a cell: the side it comes in and the side it leaves */
enum { UP, LEFT, DOWN_, RIGHT };
#define WAY(from, to) ((from) << 2 | (to))
#define STRAIGHT_UP WAY(DOWN_, UP)
static const int8_t STEP_X[4] = {0, -1, 0, 1};
static const int8_t STEP_Y[4] = {-1, 0, 1, 0};

/* --- The cells: rows -1 to 26 are on the screen, and 1 to 24 are the field --- */

#define ABOVE 1 /* add this to y */
#define SHAFT_LEFT 1
#define SHAFT_RIGHT 2
#define FIRST_BRICK (PICTURE_BRICK + 2)
#define LAST_BRICK (PICTURE_BRICK + 16)
#define GATE_POST (PICTURE_BRICK + 20)

/* There is an empty row before the first and after the last, so that every cell on the screen has neighbours. */
static uint8_t cells[1 + SCREEN_ROWS + 1][WIDTH + 2]; /* the original's characters */
static uint8_t walls[1 + SCREEN_ROWS + 1][WIDTH + 2]; /* 1 for a wall */
#define shown (cells + 1)
#define solid (walls + 1)
static int page; /* the row of the plane where this maze begins */

static bool on_screen(int x, int y)
{
    return x >= 1 && x <= WIDTH && y >= -ABOVE && y < SCREEN_ROWS - ABOVE;
}

static int cell(int x, int y)
{
    return on_screen(x, y) ? shown[y + ABOVE][x] : 0;
}

#define FARTHEST 40 /* more than any cell from any other */

static bool is_wall(int picture)
{
    return (picture >= FIRST_BRICK && picture <= GATE_POST) || picture == SHAFT_LEFT || picture == SHAFT_RIGHT;
}

static void set_cell(int x, int y, int picture)
{
    shown[y + ABOVE][x] = picture;
    solid[y + ABOVE][x] = is_wall(picture);
}

static bool is_body(int picture)
{
    return picture >= PICTURE_BODY && picture < PICTURE_BODY + 32;
}

/* --- The tail: three cells whose tiles change with every picture. It leaves the first and comes to the second. --- */

typedef struct {
    int8_t x, y; /* x is 0 if there is none */
    uint8_t way;
} Part;
enum { LEAVING, COMING, AHEAD, PARTS };
static Part tail[PARTS];
static uint32_t tail_from, tail_until;

#define ACROSS_CELLS (WIDTH + 2) /* from a cell to the one below it */

static uint16_t tile_of(const uint8_t *here)
{
    const uint8_t *wall = here - cells[0] + walls[0];
    int picture = *here;
    if (!picture) {
        /* the floor, with the shadows of the walls */
        int shadow = wall[-ACROSS_CELLS] | wall[-1] << 1;
        if (!shadow) shadow = wall[-ACROSS_CELLS - 1] << 2;
        return PALETTE(WALLS) | (shadow ? TILE_SHADOW + shadow : TILE_BLANK);
    }
    if (picture >= FIRST_BRICK && picture <= LAST_BRICK) {
        int beside = wall[-ACROSS_CELLS] | wall[-1] << 1 | wall[ACROSS_CELLS] << 2 | wall[1] << 3;
        /* every other one the other way around, so that a block is two cells long */
        int across = here - shown[0], turned = 0;
        if (picture <= FIRST_BRICK + 4) {
            if ((beside & 10) == 10 && across % ACROSS_CELLS & 1) turned |= 1 << 11;
            if ((beside & 5) == 5 && across / ACROSS_CELLS & 1) turned |= 1 << 12;
        }
        return PALETTE(WALLS) | turned | (TILE_WALL + ((picture - FIRST_BRICK) << 3) + beside);
    }
    if (picture == GATE_POST) return PALETTE(WALLS) | TILE_POST;
    if (picture == SHAFT_LEFT || picture == SHAFT_RIGHT) return PALETTE(WALLS) | (TILE_SHAFT + picture - SHAFT_LEFT);
    if (is_body(picture)) return PALETTE(SNAKE) | (TILE_BODY + ((picture - PICTURE_BODY) >> 1));
    return PALETTE(WALLS) | TILE_BLANK;
}

static void refresh(int x, int y)
{
    if (!on_screen(x, y)) return;
    uint16_t tile = tile_of(&shown[y + ABOVE][x]);
    for (int i = 0; i < PARTS; i++) {
        if (tail[i].x == x && tail[i].y == y) tile = PALETTE(SNAKE) | (TILE_TAIL_LIVE + i);
    }
    /* the light stays as it is */
    put_tile(x - 1, page + y + ABOVE, tile | (tile_at(x - 1, page + y + ABOVE) & LIT));
}

/* A new maze, still in the dark. It is drawn from the bottom up, a part with each picture, ahead of the camera. */
#define ROWS_AT_ONCE 4
static int rows_to_draw;

static void draw_rows(void)
{
    for (int count = ROWS_AT_ONCE; count && rows_to_draw; count--) {
        int row = --rows_to_draw;
        const uint8_t *from = &shown[row][1];
        uint16_t *to = change_row(page + row);
        for (int x = 0; x < WIDTH; x++) *to++ = tile_of(from++);
    }
}

static void refresh_around(int x, int y)
{
    for (int j = y - 1; j <= y + 1; j++) {
        for (int i = x - 1; i <= x + 1; i++) refresh(i, j);
    }
}

static Part part_at(int x, int y)
{
    int picture = cell(x, y);
    if (is_body(picture)) return (Part){x, y, (picture - PICTURE_BODY) >> 1};
    return (Part){x, y, STRAIGHT_UP};
}

static void empty_cell(int x, int y)
{
    if (on_screen(x, y)) set_cell(x, y, 0);
}

static void drop_part(int i)
{
    Part old = tail[i];
    tail[i].x = 0;
    if (old.x) refresh(old.x, old.y);
}

static void move_tail_to(Part to, uint32_t from, uint32_t until)
{
    Part before[PARTS] = {tail[LEAVING], tail[COMING], tail[AHEAD]};
    tail[LEAVING] = tail[COMING];
    tail[COMING] = to;
    /* in the shaft there are no rules that empty the cell */
    if (tail[LEAVING].y < 1 || tail[LEAVING].y > HEIGHT) empty_cell(tail[LEAVING].x, tail[LEAVING].y);
    int way = to.way & 3;
    int x = to.x + STEP_X[way], y = to.y + STEP_Y[way];
    tail[AHEAD] = is_body(cell(x, y)) ? part_at(x, y) : (Part){0};
    for (int i = 0; i < PARTS; i++) {
        refresh(before[i].x, before[i].y);
        refresh(tail[i].x, tail[i].y);
    }
    tail_from = from;
    tail_until = until;
}

/* --- Things on the field --- */

static struct {
    int x, y;           /* pixels from the upper left corner of the field's first cell */
    int from_x, from_y; /* cells */
    int to_x, to_y;
    int direction;
    uint32_t from, until;
    bool here;
} head;
static bool head_moved, tail_moved, crashed;
static Part next_tail;

/* Apples are sprites, a little larger than a cell. If there are too many, the rest are tiles. */
#define APPLES 16
static struct {
    uint8_t x, y; /* x is 0 if there is none */
} apples[APPLES];

#define BITS 16
static struct {
    int16_t x, y, speed_x, speed_y; /* 1/16 pixels */
    uint8_t life, kind;
} bits[BITS];
static int next_bit;

static struct {
    char text[12];
    int x, y, life;
} popup;

static const char *banner;
static int banner_left;
static bool paused;

static bool building, entering, climbing, crawling, first_maze, exit_open, dying;
static uint32_t event_from, event_until; /* of entering or dying */
static int last_maze;
static bool at_the_top; /* the last maze is done */
/* For test/play_in_console.py: the clock of the game stands still. */
volatile bool ending;
static int zone;
static int world_from, world_to;
static int rise; /* how much further the camera has to climb */
static int virtual_tail; /* the snake comes out of the shaft: the row its tail would be in */
static int out;          /* and it leaves through the shaft: the row its head would be in */
static int tail_steps;   /* left after the game has ended it */
static uint32_t tail_step;

static void begin_light(bool dark);

static void show_banner(const char *text)
{
    banner = text;
    banner_left = 45;
}

static void throw_bit(int x, int y, int speed_x, int speed_y, int kind, int life)
{
    bits[next_bit].x = x << 4;
    bits[next_bit].y = y << 4;
    bits[next_bit].speed_x = speed_x;
    bits[next_bit].speed_y = speed_y;
    bits[next_bit].kind = kind;
    bits[next_bit].life = life;
    if (++next_bit == BITS) next_bit = 0;
}

static void splash(int x, int y)
{
    static const int8_t SPEEDS[8][2] = {{-20, -28}, {20, -28}, {-30, -12}, {30, -12}, {-12, -38}, {12, -38}, {-24, 2}, {24, 2}};
    for (int i = 0; i < 8; i++) throw_bit(FIELD_X(x), FIELD_Y(y), SPEEDS[i][0], SPEEDS[i][1], i & 1, 18 + i);
}

static void sparkle(int x, int y)
{
    throw_bit(FIELD_X(x) - 4, FIELD_Y(y) - 4, 0, 0, 2, 10);
    throw_bit(FIELD_X(x) + 5, FIELD_Y(y) + 1, 0, 0, 3, 14);
    throw_bit(FIELD_X(x), FIELD_Y(y) + 5, 0, 0, 2, 18);
}

static void pop_up(int x, int y, const char *before, uint32_t value, const char *after)
{
    char digits[8], *to = popup.text;
    int count = 0;
    do digits[count++] = '0' + value % 10;
    while (value /= 10);
    while (*before) *to++ = *before++;
    while (count) *to++ = digits[--count];
    while (*after) *to++ = *after++;
    *to = 0;
    int width = (to - popup.text) * 8;
    popup.x = x - width / 2;
    if (popup.x < 8) popup.x = 8;
    if (popup.x > WIDTH * 8 - 8 - width) popup.x = WIDTH * 8 - 8 - width;
    popup.y = y;
    popup.life = 45;
}

static bool add_apple(int x, int y)
{
    for (int i = 0; i < APPLES; i++) {
        if (apples[i].x) continue;
        apples[i].x = x;
        apples[i].y = y;
        return true;
    }
    return false;
}

static void bite(int x, int y)
{
    for (int i = 0; i < APPLES; i++) {
        if (apples[i].x == x && apples[i].y == y) apples[i].x = 0;
    }
    splash(x, y);
    play_sound(SOUND_BITE);
}

/* --- What the rules draw --- */

void clear_screen(void)
{
    if (at_the_top) {
        /* The original goes straight on with the first maze. Here the way up has an end, and it takes no time. */
        at_the_top = false;
        ending = true;
        show_ending();
        view_open();
        start_clock();
        ending = false;
    }
    building = entering = true;
    /* after a death the picture is dark already, also for somebody who asks for the next maze right then */
    climbing = !first_maze && !dying && game.maze == last_maze + 1;
    if (!climbing) {
        while (dimmed < 7) {
            dimmed++;
            next_frame();
        }
    }
    for (int row = 0; row < SCREEN_ROWS; row++) {
        for (int x = 0; x < WIDTH + 2; x++) shown[row][x] = solid[row][x] = 0;
    }
    for (int i = 0; i < APPLES; i++) apples[i].x = 0;
    for (int i = 0; i < PARTS; i++) tail[i].x = 0;
    head.here = crawling = exit_open = dying = false;
    tail_steps = 0;
    banner = 0;
}

void draw(int picture, int x, int y)
{
    uint8_t *here = &shown[y + ABOVE][x];
    if (picture == PICTURE_EMPTY) picture = 0;

    if (picture == PICTURE_APPLE) {
        if (add_apple(x, y)) picture = 0;
        if (!building) sparkle(x, y);
    } else if (picture >= PICTURE_HEAD && picture < PICTURE_TAIL) {
        head.from_x = head.to_x;
        head.from_y = head.to_y;
        head.to_x = x;
        head.to_y = y;
        head.direction = (picture - PICTURE_HEAD) >> 1;
        head_moved = true;
        if (is_wall(*here) || *here >= PICTURE_HEAD) {
            crashed = true;
            return;
        }
        for (int i = 0; i < APPLES; i++) {
            if (apples[i].x == x && apples[i].y == y) bite(x, y);
        }
    } else if (picture >= PICTURE_TAIL && picture < PICTURE_BODY) {
        next_tail = part_at(x, y);
        tail_moved = true;
    } else if (is_body(picture) && x == DOOR && y == 1 && game.maze_over) {
        crawling = true;
        out = 1;
    }
    bool wall = is_wall(*here) || is_wall(picture);
    set_cell(x, y, picture);
    if (building) return;
    if (wall) refresh_around(x, y);
    else refresh(x, y);
    if (picture == GATE_POST && y == 1 && !exit_open) {
        exit_open = true;
        play_sound(SOUND_OPEN);
    }
}

/* The panel has its own idea of a time bar */
void draw_bar(int picture, int y)
{
    (void)picture;
    (void)y;
}

void show_panel(void)
{
    static int stage;
    /* only after the last maze there is another stage and nobody has asked for it */
    if (game.maze_over && game.all_eaten) at_the_top = true;
    else if (game.stage > stage && !building) {
        show_banner("FASTER");
        play_sound(SOUND_FASTER);
    }
    stage = game.stage;
    update_panel();
}

void show_score(void)
{
    static int extra, score;
    if (game.score > score && !building) {
        if (game.maze_over) pop_up(WIDTH * 4, 124, "+", game.score - score, "");
        else pop_up(FIELD_X(head.to_x) + 4, FIELD_Y(head.to_y) + (head.to_y > 5 ? -10 : 40), "+", game.score - score, "");
    }
    score = game.score;
    if (game.extra > extra) {
        pop_up(WIDTH * 4, FIELD_Y(5), "+", game.extra - extra, " APPLES");
        play_sound(SOUND_LATE);
    }
    extra = game.extra;
    if (game.maze_over && game.all_eaten) {
        show_banner("PERFECT");
        play_sound(SOUND_PERFECT);
    }
    update_panel();
}

/* --- One step after the other --- */

/* The world is lower down behind each maze, a quarter as fast as the maze itself */
#define MAZE_HEIGHT (SCREEN_ROWS * 8)
static int world_behind(int maze)
{
    return WORLD_BOTTOM - (maze - 1) * MAZE_HEIGHT / 4;
}

static void colour_zone(void)
{
    zone = (game.maze - 1) / 5;
    want_colours(WALLS, wall_colours[zone]);
    want_colours(WORLD, world_colours[zone]);
}

static void begin_entering(uint32_t from, uint32_t until)
{
    entering = building = false;
    event_until = until;
    world_from = climbing ? world_behind(last_maze) : world_behind(game.maze);
    world_to = world_behind(game.maze);
    if (climbing) page = (page - SCREEN_ROWS) & (PLANE_SIZE - 1);
    last_maze = game.maze;
    if (!climbing) {
        colour_zone();
        take_colours();
    }
    first_maze = false;
    for (int row = 0; row < SCREEN_ROWS; row++) {
        if (row >= ABOVE + 1 && row <= ABOVE + HEIGHT) continue;
        set_cell(DOOR - 1, row - ABOVE, SHAFT_LEFT);
        set_cell(DOOR + 1, row - ABOVE, SHAFT_RIGHT);
    }
    rows_to_draw = SCREEN_ROWS;
    begin_light(true);
    if (climbing) play_sound(SOUND_CLIMB);
    if (!demo) {
        dress_music((game.maze - 1) / 5);
        play_song(song_of_the_game);
    }
    virtual_tail = HEIGHT + 6;
    head.to_x = head.from_x = DOOR;
    head.to_y = head.from_y = HEIGHT;
    head.direction = UP;
    /* what came before may have taken a moment longer than planned */
    event_from = (int32_t)(now - from) > 0 ? now : from;
}

static void glide_head(int x, int y, uint32_t from, uint32_t until)
{
    head.from_x = head.to_x;
    head.from_y = head.to_y;
    head.to_x = x;
    head.to_y = y;
    head.from = from;
    head.until = until;
}

static Part shaft_part(int y)
{
    return on_screen(DOOR, y) ? part_at(DOOR, y) : (Part){DOOR, y, STRAIGHT_UP};
}

void view_step(uint32_t from, uint32_t until)
{
    if (entering) {
        begin_entering(from, until);
        head_moved = tail_moved = crashed = false;
        return;
    }
    if (crawling && !tail_moved) crawling = false;
    if (crawling) {
        /* the head is already on its way through the shaft */
        if (on_screen(DOOR, out)) set_cell(DOOR, out, PICTURE_BODY + 8 * DOWN_ + 2 * UP);
        refresh(DOOR, out);
        out--;
        glide_head(DOOR, out, from, until);
        head_moved = true;
    } else if (head_moved) {
        head.from = from;
        head.until = until;
        head.here = true;
    } else if (game.dead || game.game_over) {
        dying = true;
        begin_light(false);
        event_from = from;
        event_until = until;
        if (!demo) rest_music();
        play_sound(game.dead ? SOUND_CRASH : SOUND_LATE);
    } else if (game.maze_over && game.all_eaten) {
        /* the rest of the tail */
        tail_steps = 3;
        tail_step = tail_until - tail_from;
    }

    if (tail_moved) {
        move_tail_to(next_tail, from, until);
    } else if (head_moved && virtual_tail > HEIGHT) {
        virtual_tail--;
        move_tail_to(shaft_part(virtual_tail), from, until);
    } else drop_part(LEAVING);
    head_moved = tail_moved = false;
}

/* --- Every picture --- */

/* How far something has come at the moment the next picture is shown, from 0 to `whole` */
static int part_of(int whole, uint32_t from, uint32_t until)
{
    uint32_t at = now + frame_time;
    if ((int32_t)(at - until) >= 0) return whole;
    if ((int32_t)(at - from) <= 0) return 0;
    return ((at - from) >> 4) * whole / ((until - from) >> 4);
}

/* The same, but it starts and stops gently */
static int gently(int whole, uint32_t from, uint32_t until)
{
    uint32_t part = part_of(256, from, until);
    return (part * part * (768 - 2 * part) >> 16) * whole >> 8;
}

/* Light that spreads from a cell, or draws back to it. Only the cells between the last circle and this one change. */
static int8_t reached[SCREEN_ROWS]; /* how far to the left and right, in every row */

static void begin_light(bool dark)
{
    for (int row = 0; row < SCREEN_ROWS; row++) reached[row] = dark ? -1 : WIDTH;
}

static void light(int x, int y, int radius)
{
    int farthest = x > WIDTH - x ? x : WIDTH - x; /* nothing changes beyond this */
    for (int row = 0; row < SCREEN_ROWS; row++) {
        int away = row - ABOVE - y;
        if (away < 0) away = -away;
        /* nearly a circle: the longer way and half of the shorter one */
        int wide = radius - (away >> 1) > away ? radius - (away >> 1) - 1 : radius > away ? 2 * (radius - away) - 1 : -1;
        if (wide > farthest) wide = farthest;
        int now_at = reached[row];
        if (now_at > farthest) now_at = farthest;
        if (now_at != wide) {
            uint16_t *first = change_row(page + row), *last = first + WIDTH - 1, *middle = first + x - 1;
            if (now_at < wide) {
                uint16_t *left = middle - now_at - 1, *right = middle + now_at + 1;
                for (int count = wide - now_at; count; count--, left--, right++) {
                    if (left >= first) *left |= LIT;
                    if (right <= last) *right |= LIT;
                }
            } else {
                uint16_t *left = middle - now_at, *right = middle + now_at;
                for (int count = now_at - wide; count; count--, left++, right--) {
                    if (left >= first) *left &= ~LIT;
                    if (right <= last) *right &= ~LIT;
                }
            }
        }
        reached[row] = wide;
    }
}

/* The switch: all of it at once */
static void light_all(bool on)
{
    begin_light(on);
    light(DOOR, HEIGHT, on ? FARTHEST : 0);
}

#define FADE_TIME 130000
#define CLIMB_TIME 540000
#define HEAD_TIME 200000  /* before the first step, the snake begins to come out */
#define LIGHT_TIME 130000 /* and here all of the light is on */

static void animate_entering(void)
{
    draw_rows();
    if (climbing) {
        dimmed = 0;
        uint32_t until = event_from + CLIMB_TIME;
        rise = MAZE_HEIGHT - gently(MAZE_HEIGHT, event_from, until);
        show_world(world_from - gently(world_from - world_to, event_from, until));
        if (rise < MAZE_HEIGHT / 2 && zone != (game.maze - 1) / 5) colour_zone();
        light(DOOR, HEIGHT, part_of(FARTHEST, event_from + CLIMB_TIME / 2, event_until - LIGHT_TIME));
    } else {
        rise = 0;
        show_world(world_to);
        dimmed = 7 - part_of(7, event_from + 60000, event_from + 60000 + FADE_TIME);
        light(DOOR, HEIGHT, part_of(FARTHEST, event_from + FADE_TIME, event_until - LIGHT_TIME));
    }
    /* the snake climbs out of the shaft */
    uint32_t begin = event_until - HEAD_TIME;
    if ((int32_t)(now - begin) >= 0) {
        int up = part_of(4 * 8, begin, event_until);
        head.here = true;
        head.x = FIELD_X(DOOR);
        head.y = FIELD_Y(HEIGHT + 4) - up;
        for (int y = HEIGHT + 2; y > HEIGHT; y--) {
            if (up < (HEIGHT + 4 - y) * 8 || cell(DOOR, y)) continue;
            set_cell(DOOR, y, PICTURE_BODY + 8 * DOWN_ + 2 * UP);
            refresh(DOOR, y);
        }
    }
}

#define SHAKE_TIME 260000

static void animate_dying(void)
{
    int left = game.dead ? 6 - part_of(6, event_from, event_from + SHAKE_TIME) : 0;
    scroll_x = frames & 1 ? left : -left;
    dimmed = left > 4 ? 4 - left : 0;
    light(head.to_x, head.to_y, FARTHEST - part_of(FARTHEST, event_from + SHAKE_TIME / 2, event_until - FADE_TIME));
    if (game.game_over && !demo) show_banner("GAME OVER");
    else dimmed += part_of(7, event_until - FADE_TIME - frame_time * 2, event_until - frame_time * 2);
}

void add_big_text(const char *text, int middle, int y, bool waves)
{
    static const int8_t WAVE[8] = {0, -1, -2, -1, 0, 1, 2, 1};
    int length = 0;
    while (text[length]) length++;
    int x = middle - length * 8;
    for (int i = 0; i < length; i++, x += 16) {
        int up = waves ? WAVE[((frames >> 2) + i) & 7] : 0;
        if (text[i] != ' ') add_sprite(x, y + up, 2, 2, ON(LETTERS, TILE_BIG + (text[i] - 'A') * 4));
    }
}

static void show_sprites(void)
{
    int shift = scroll_x, down = -rise;

    if (banner) add_big_text(banner, WIDTH * 4, 92, true);
    if (demo && frames & 32) add_big_text("DEMO", WIDTH * 4, FIELD_Y(HEIGHT + 1), false);
    if (popup.life) {
        popup.life--;
        int x = popup.x;
        for (const char *at = popup.text; *at; at++, x += 8) {
            if (*at != ' ') add_sprite(x, popup.y - 16 + (popup.life > 30 ? popup.life - 30 : 0), 1, 1, ON(LETTERS, TILE_FREE + *at - ' '));
        }
    }
    for (int i = 0; i < BITS; i++) {
        if (!bits[i].life) continue;
        bits[i].life--;
        bits[i].x += bits[i].speed_x;
        bits[i].y += bits[i].speed_y;
        if (bits[i].kind < 2) bits[i].speed_y += 3;
        int tile = bits[i].kind == 2 && bits[i].life < 5 ? 3 : bits[i].kind;
        add_sprite((bits[i].x >> 4) + shift, (bits[i].y >> 4) + down, 1, 1, ON(SNAKE, TILE_CRUMB + tile));
    }

    uint16_t head_tile = 0;
    int head_x = head.x - 4 + shift, head_y = head.y - 4 + down;
    if (head.here) {
        bool hungry = false;
        for (int i = 0; i < APPLES; i++) {
            int dx = apples[i].x - head.to_x, dy = apples[i].y - head.to_y;
            if (apples[i].x && dx * dx + dy * dy <= 5) hungry = true;
        }
        int mood = game.dead ? 3 : hungry ? 1 : (frames & 127) < 7 ? 2 : 0;
        int way = head.direction;
        uint16_t flip = way == DOWN_ ? FLIP_V : way == RIGHT ? FLIP_H : 0;
        head_tile = (way & 1 ? 4 : 0) | flip;
        /* the tongue */
        if (!mood && (frames & 63) < 10) {
            add_sprite(head_x + 4 + STEP_X[way] * 9, head_y + 4 + STEP_Y[way] * 9, 1, 1, ON(SNAKE, (TILE_TONGUE + (way & 1)) | flip));
        }
        add_sprite(head_x, head_y, 2, 2, ON(SNAKE, head_tile + TILE_HEAD + mood * 8));
        if (dying && game.dead) {
            static const int8_t CIRCLE[8][2] = {{0, -10}, {8, -7}, {11, 0}, {8, 6}, {0, 9}, {-8, 6}, {-11, 0}, {-8, -7}};
            for (int i = 0; i < 3; i++) {
                const int8_t *at = CIRCLE[((frames >> 1) + i * 3) & 7];
                add_sprite(head_x + 4 + at[0], head_y + 4 + at[1], 1, 1, ON(SNAKE, TILE_CRUMB + 2));
            }
        }
    }
    for (int i = 0; i < APPLES; i++) {
        if (apples[i].x) add_sprite(FIELD_X(apples[i].x) - 4 + shift, FIELD_Y(apples[i].y) - 4 + down, 2, 2, ON(SNAKE, TILE_APPLE));
    }
    if (exit_open && head.to_y > 5) {
        int bounce = (frames >> 2) & 7;
        add_sprite(FIELD_X(DOOR) - 4 + shift, FIELD_Y(3) - 2 + (bounce > 3 ? 7 - bounce : bounce) + down, 2, 2, ON(SNAKE, TILE_ARROW));
    }
    /* Behind all that is what darkens or lights up the planes: colours 15 and 14 of the last palette */
    if (exit_open) add_sprite(FIELD_X(DOOR) - 12 + shift, FIELD_Y(2) + down, 4, 4, ON(LETTERS, TILE_BEAM));
    if (head.here) add_sprite(head_x + 2, head_y + 3, 2, 2, ON(LETTERS, head_tile + TILE_HEAD_SHADE));
    for (int i = 0; i < APPLES; i++) {
        if (apples[i].x) add_sprite(FIELD_X(apples[i].x) - 2 + shift, FIELD_Y(apples[i].y) - 1 + down, 2, 2, ON(LETTERS, TILE_APPLE_SHADE));
    }
}

static void show_snake(void)
{
    int d = part_of(8, head.from, head.until);
    if (crashed && d > 3) d = 3;
    head.x = FIELD_X(head.from_x) + (head.to_x - head.from_x) * d;
    head.y = FIELD_Y(head.from_y) + (head.to_y - head.from_y) * d;

    /* the pattern slides along all of the snake at once: the 16 tiles of its body are replaced */
    static int flow_before;
    int flow = d & 7;
    if (flow != flow_before) change_tiles(TILE_BODY, body_frames[flow], 16);
    flow_before = flow;

    while (tail_steps && (int32_t)(now + frame_time - tail_until) >= 0) {
        tail_steps--;
        move_tail_to((Part){DOOR, tail[COMING].y - 1, STRAIGHT_UP}, tail_until, tail_until + tail_step);
        if (!tail_steps) exit_open = false;
    }
    d = part_of(8, tail_from, tail_until);
    static const int8_t TIP[PARTS] = {4, -4, -12};
    for (int i = 0; i < PARTS; i++) {
        if (!tail[i].x) continue;
        int tip = TIP[i] + d - FIRST_TIP;
        change_tiles(TILE_TAIL_LIVE + i, tail_frames[tail[i].way][tip < 0 ? 0 : tip >= TIPS ? TIPS - 1 : tip], 1);
    }
}

static void show(void)
{
    scroll_y = page * 8 + rise;
    show_sprites();
    animate_panel();
    next_frame();
}

void view_frame(void)
{
    scroll_x = 0;
    if (paused) {
        paused = false;
        banner = 0;
        light_all(true);
        pause_music(false);
    }
    if (banner && !game.maze_over && !--banner_left) banner = 0;
    if (event_until && !dying) {
        animate_entering();
        if ((int32_t)(now + frame_time - event_until) >= 0) event_until = 0;
    } else {
        if (dying) animate_dying();
        else if (in_a_hurry() && !(frames & 15)) play_sound(SOUND_HURRY);
        show_snake();
    }
    if (!demo) hurry_music(game.stage, in_a_hurry() && !event_until);
    show();
}

/* While the game stands still, nothing on plane A is lit, so the chip shows the maze at half its brightness. */
void view_pause(void)
{
    if (!paused) {
        paused = true;
        light_all(false);
        pause_music(true);
        play_sound(SOUND_PAUSE);
    }
    banner = "PAUSE";
    show();
}

void view_open(void)
{
    first_maze = true;
    dimmed = 7;
    page = 0;
    rise = 0;
    clear_plane();
    for (int i = 0; i < BITS; i++) bits[i].life = 0;
    popup.life = 0;
    crashed = dying = paused = false;
    event_until = 0;
    show_window(true);
    game.apples = 10;
    open_panel();
    /* the lowest part of the castle has to be there before the light comes on */
    show_world((WORLD_ROWS - SCREEN_ROWS) * 8);
    do next_frame();
    while (!world_is_here());
}

void view_over(void)
{
    pause_music(false);
    play_song(SONG_OVER);
    for (uint32_t start = now; now - start < 2200000 && !next_key();) view_frame();
}
