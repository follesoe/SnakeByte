/* The rules of Snake-Byte 2.41. See rules.h. The numbers in brackets are the addresses in SNAKE.EXE. */

#include "rules.h"
#include "mazes.h"

#define TIME_PER_APPLE 70
#define CELLS_PER_APPLE 6
#define APPLES 10
#define EXTRA_APPLES 3
#define LAST_STAGE 4

#define POINTS_APPLE 5
#define POINTS_FLAWLESS 10
#define HIGHEST_SCORE 999995

#define SLOWEST 5000
#define FASTEST 1000
#define FASTEST_START 2000
#define FASTER_PER_STEP 3
#define FASTER_PER_STAGE 1000

#define FRAME_BRICK 5
#define GATE_POST 10

/* How long the original was busy with other things than counting, on the emulated Apricot */
#define WORK_MAZE ROUNDS(247000)
#define WORK_STAGE ROUNDS(148500)
#define WORK_SCORE ROUNDS(28300)
#define WORK_PLACE_APPLE ROUNDS(6900)
#define WORK_STEP ROUNDS(2550)
#define WORK_TIME_BAR ROUNDS(1950) /* while there is one */
#define WORK_BAR_BLOCKS ROUNDS(8 * 200) /* eight of them */
#define WORK_CRAWL ROUNDS(540)

enum { UP, LEFT, DOWN_, RIGHT };

Game game;

static uint8_t opposite(uint8_t direction) /* [0038] */
{
    return (direction + 2) & 3;
}

void set_clock(uint8_t minutes, uint8_t seconds) /* [31c3] */
{
    /* The program meant to add 1000, but it forgot to turn the digits from characters into numbers. */
    game.seed = 54328UL + 100 * minutes + seconds;
}

/*
 * The original multiplies the seed by 9749, keeps 17 bits of that, and takes seed * n / 2^17 + 1. This is the same with
 * 16 bits at a time, because 32 of them take this processor longer than a step of the snake at top speed.
 */
static uint8_t chance(uint8_t n) /* [0081] */
{
    uint16_t low = game.seed;
    uint8_t high = (uint8_t)(game.seed >> 16) & 1;

    uint16_t half = (uint16_t)((low >> 1) * 9749U);
    high ^= half >> 15;
    half <<= 1;
    if (low & 1) {
        half += 9749;
        if (half < 9749) high ^= 1;
    }
    game.seed = half | (uint32_t)high << 16;

    uint16_t part = (uint16_t)(uint8_t)(half >> 8) * n + (((uint16_t)(uint8_t)half * n) >> 8);
    if (high) part += (uint16_t)n << 8;
    return (uint8_t)(part >> 9) + 1;
}

static void flush_keys(void) /* [03a2] */
{
    while (next_key()) {
    }
}

/* --- The field --- */

static void put(uint8_t picture, uint8_t code, uint8_t x, uint8_t y)
{
    draw(picture, x, y);
    game.field[x][y] = code;
}

static void put_empty(uint8_t x, uint8_t y) /* [059b] */
{
    put(PICTURE_EMPTY, EMPTY, x, y);
}

static void put_brick(uint8_t brick, uint8_t x, uint8_t y) /* [0724] */
{
    put(PICTURE_BRICK + 2 * brick, DEADLY, x, y);
}

static void open_door(uint8_t y) /* [099a] */
{
    put_brick(GATE_POST, DOOR - 1, y);
    put_brick(GATE_POST, DOOR + 1, y);
    put_empty(DOOR, y);
    game.field[DOOR][y] = EXIT;
}

static void close_door(uint8_t y) /* [09d3] */
{
    for (uint8_t x = DOOR - 1; x <= DOOR + 1; x++) put_brick(FRAME_BRICK, x, y);
}

static void put_apple(void) /* [0a10] */
{
    uint8_t x, y;
    do {
        x = chance(WIDTH - 2) + 1;
        y = chance(HEIGHT - 2) + 1;
    } while (game.field[x][y] != EMPTY);
    put(PICTURE_APPLE, APPLE, x, y);
    work(WORK_PLACE_APPLE);
}

static void put_body(uint8_t from, uint8_t to, uint8_t x, uint8_t y) /* [08d6] */
{
    put(PICTURE_BODY + 8 * from + 2 * to, DEADLY, x, y);
}

static void build(const Wall *wall)
{
    for (; wall->kind != END; wall++) {
        uint8_t picture = PICTURE_BRICK + 2 * wall->brick, from = wall->b, to = wall->c, line = wall->a;
        uint8_t *cell;
        switch (wall->kind) {
        case ACROSS:
            cell = &game.field[from][line];
            for (; from <= to; from++, cell += sizeof game.field[0]) {
                draw(picture, from, line);
                *cell = DEADLY;
            }
            break;
        case DOWN:
            cell = &game.field[line][from];
            for (; from <= to; from++) {
                draw(picture, line, from);
                *cell++ = DEADLY;
            }
            break;
        case BRICK:
            put_brick(wall->brick, wall->a, wall->b);
            break;
        case GAP:
            put_empty(wall->a, wall->b);
            break;
        }
    }
}

/* Eight steps to a block, two dots of the last block at a time. */
static void show_time(uint8_t steps) /* [1833] */
{
    if (game.all_eaten) return;
    uint8_t blocks = steps >> 3;
    uint8_t rest = steps & 7;
    for (uint8_t i = 1; i <= blocks; i++) draw_bar(PICTURE_BAR_FULL, 20 - i);
    draw_bar(PICTURE_BAR_EMPTY - 2 * rest, 19 - blocks);
    draw_bar(PICTURE_EMPTY, 18 - blocks);
    work(WORK_TIME_BAR + (uint8_t)((uint16_t)(blocks * WORK_BAR_BLOCKS) >> 3));
}

/* --- Stages, mazes and points --- */

static void next_stage(void) /* [1aeb] */
{
    if (++game.stage > LAST_STAGE) game.stage = LAST_STAGE;
    game.first_delay -= FASTER_PER_STAGE;
    if (game.first_delay < FASTEST_START) game.first_delay = FASTEST_START;
    else if (game.delay >= FASTEST_START) game.delay -= FASTER_PER_STAGE;
    show_panel();
    work(WORK_STAGE);
}

static void next_maze(void) /* [1b3b] */
{
    if (++game.maze > MAZES) {
        game.maze = 1;
        next_stage();
    }
}

static void tell_score(void)
{
    show_score();
    work(WORK_SCORE);
}

static void add_points(uint8_t points)
{
    game.score += (uint16_t)((uint8_t)(points * (game.stage + 1)) * game.maze);
    if (game.score > HIGHEST_SCORE) game.score -= 1000000;
    tell_score();
}

static void eat(void) /* [1cd4] */
{
    game.growing += CELLS_PER_APPLE;
    if (game.extra > 0) game.extra--;
    else if (--game.apples == 0) {
        open_door(1);
        game.all_eaten = true;
    } else put_apple();
    add_points(POINTS_APPLE);
}

/* --- Steering --- */

static void steer(void) /* [1b5d] */
{
    static const uint8_t keys[4] = {KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT};
    uint8_t key = next_key();

    if (!key) return;
    for (uint8_t i = 0; i < 4; i++) {
        if (key == keys[i] && opposite(i) != game.direction) game.direction = i;
    }
    if (key == KEY_TURN_LEFT) game.direction = (game.direction + 1) & 3;
    if (key == KEY_TURN_RIGHT) game.direction = (game.direction - 1) & 3;

    if (key == KEY_PAUSE) {
        flush_keys();
        while (!next_key()) idle();
    }
    if (key == KEY_END_GAME) game.game_over = true;
    if (key == KEY_NEXT_MAZE) {
        game.maze_over = true;
        game.all_eaten = false;
        game.score = 0;
        tell_score();
        next_maze();
    }
    if (key == KEY_NEXT_STAGE) next_stage();
}

/* --- The snake --- */

static void move(uint8_t *x, uint8_t *y, uint8_t direction)
{
    if (direction == UP) --*y;
    else if (direction == LEFT) --*x;
    else if (direction == DOWN_) ++*y;
    else ++*x;
}

static void move_head(void) /* [3289] */
{
    uint8_t from = opposite(game.direction);
    steer();
    game.way[game.head_x][game.head_y] = game.direction;
    put_body(from, game.direction, game.head_x, game.head_y);
    move(&game.head_x, &game.head_y, game.direction);

    switch (game.field[game.head_x][game.head_y]) {
    case DEADLY:
        game.dead = true;
        break;
    case APPLE:
        eat();
        game.timer = TIME_PER_APPLE;
        break;
    case EMPTY:
        if (--game.timer == 0 && !game.all_eaten) {
            for (uint8_t i = 0; i < EXTRA_APPLES; i++) put_apple();
            game.extra += EXTRA_APPLES;
            tell_score();
            game.timer = TIME_PER_APPLE;
        }
        break;
    case EXIT:
        game.maze_over = true;
        break;
    }
    put(PICTURE_HEAD + 2 * game.direction, DEADLY, game.head_x, game.head_y);
    show_time(game.timer);
}

static void move_tail(void) /* [33aa] */
{
    if (game.growing > 0) {
        game.growing--;
        return;
    }
    if (game.tail_x == DOOR && game.tail_y == HEIGHT) close_door(HEIGHT);
    else put_empty(game.tail_x, game.tail_y);
    move(&game.tail_x, &game.tail_y, game.tail_direction);
    game.tail_direction = game.way[game.tail_x][game.tail_y];
    put(PICTURE_TAIL + 2 * game.tail_direction, DEADLY, game.tail_x, game.tail_y);
}

static void step(void) /* [345a] */
{
    move_head();
    move_tail();
    if (game.delay > FASTEST && !game.all_eaten) game.delay -= FASTER_PER_STEP;
    work(WORK_STEP);
    count_to(game.delay);
}

/* The rest of the snake follows its head through the exit. */
static void crawl_out(void)
{
    put_body(opposite(UP), UP, DOOR, 1);
    do {
        move_tail();
        work(WORK_CRAWL);
        count_to(game.delay);
    } while (game.tail_y != 1 || game.tail_x != DOOR);
    close_door(1);
}

/* --- The game --- */

static void enter_maze(void) /* [30c7] */
{
    game.head_x = game.tail_x = DOOR;
    game.head_y = game.tail_y = HEIGHT;
    game.direction = game.tail_direction = UP;
    game.growing = CELLS_PER_APPLE;
    game.delay = game.first_delay;
    game.timer = TIME_PER_APPLE;
    game.apples = APPLES;
    game.extra = 0;
    game.all_eaten = game.maze_over = game.dead = false;
    for (uint8_t x = 1; x <= WIDTH; x++) {
        uint8_t *cell = &game.field[x][1];
        for (uint8_t y = HEIGHT + 1; y; y--) *cell++ = EMPTY;
    }
    flush_keys();
    clear_screen();
    build(frame);
    build(mazes[game.maze - 1]);
    show_panel();
    put_apple();
    open_door(HEIGHT);
    work(WORK_MAZE);
    count_to(PAUSE);
}

void play(uint8_t first_maze) /* [317a], [34b8] */
{
    game.score = 0;
    game.maze = first_maze;
    game.stage = 1;
    game.first_delay = SLOWEST;
    game.lives = 3;
    game.flawless = true;
    game.game_over = false;

    do {
        enter_maze();
        do step();
        while (!game.maze_over && !game.dead && !game.game_over);

        if (game.maze_over && game.all_eaten) {
            if (game.flawless) add_points(POINTS_FLAWLESS);
            crawl_out();
            game.lives++;
            game.flawless = true;
            next_maze();
        } else if (game.dead) {
            game.flawless = false;
            if (--game.lives == 0) game.game_over = true;
        }
        count_to(PAUSE);
    } while (!game.game_over);
}
