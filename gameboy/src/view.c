/* What the player sees of the game. See view.h. */

#include "view.h"
#include "art.h"
#include "colour.h"
#include "machine.h"
#include "mazes.h"
#include "rules.h"
#include "screens.h"
#include "sound.h"
#include "video.h"

enum { UP, LEFT, DOWN_, RIGHT };
static const int8_t STEP_X[4] = {0, -1, 0, 1};
static const int8_t STEP_Y[4] = {-1, 0, 1, 0};

#define FIELD_TOP 12        /* the line of the screen where the field begins */
#define FIELD_LINES 120
#define CELL_X(x) ((uint8_t)(((x) - 1) << 2))
#define CELL_Y(y) ((uint8_t)(FIELD_TOP + ((y) - 1) * 5))
#define SHAFT_X CELL_X(DOOR)

/* --- The tower: a field of 15 rows of tiles, and a floor of 3 before the next one --- */

#define FIELD_ROWS 15
#define SLAB_ROWS 3
#define FLOOR_ROWS (FIELD_ROWS + SLAB_ROWS)
#define FLOOR_HEIGHT (FLOOR_ROWS * 8)
#define CONTROL (SCREEN_ON | PANEL_ON | SPRITES_ON | TILES_ON)
#define ANY_BLOCK 2

static uint8_t base;       /* the row of the map with the first row of the field */
static uint8_t blocks[32]; /* the block of memory with the tiles of each row of the map: the first, the last, or any */
static uint8_t scene;      /* the number of the room */
static uint8_t normal_shades, flash_shades;
#define SLAB_PALETTE 3

/* A row of the tower, from the slab above the field (-3 to -1) to the one below it (15 to 17) */
static void put_row(int8_t i)
{
    static uint8_t tiles[16];
    uint8_t row = (base + i) & 31;
    if (i >= 0 && i < FIELD_ROWS) {
        uint8_t slot = ((ring >> 3) + i) & 15;
        uint8_t tile = slot & 7;
        for (uint8_t x = 0; x < 15; x++, tile += 8) tiles[x] = tile;
        blocks[row] = slot >> 3;
    } else {
        const uint8_t *from = slab_map[i < 0 ? i + SLAB_ROWS : i - FIELD_ROWS];
        for (uint8_t x = 0; x < 15; x++) tiles[x] = *from++;
        blocks[row] = ANY_BLOCK;
    }
    uint8_t *place = MAP + ((uint16_t)row << 5);
    blit_count = 8;
    blit(place, tiles);
    if (!in_colour) return;
    if (blocks[row] == ANY_BLOCK) tint(place, SLAB_PALETTE, 15);
    else colour_tiles(place, zone_maps[scene][i], 15);
}

/* Finds the lines at which the tiles come from the other block. */
static void find_splits(void)
{
    uint8_t row = screen.scroll_y >> 3;
    uint8_t line = -(screen.scroll_y & 7);
    uint8_t now_in = ANY_BLOCK;
    uint8_t *to = next_splits;
    for (uint8_t count = 19; count; count--) {
        uint8_t block = blocks[row];
        if (block != ANY_BLOCK && block != now_in) {
            if (now_in != ANY_BLOCK) *to++ = line - 1;
            *to++ = block ? CONTROL : CONTROL | FIRST_BLOCKS;
            now_in = block;
        }
        row = (row + 1) & 31;
        line += 8;
    }
    *to = 255;
}

/* --- What is going on --- */

static bool building, first_maze, paused;
static uint8_t last_maze;
static bool at_the_top; /* the last maze is done */
/* For test/play_in_console.py: the clock of the game stands still. */
volatile bool ending;

/* The head goes from one cell to the next, while the body and the tail jump. */
static struct {
    uint8_t x, y; /* where it started, on the screen */
    uint8_t direction;
    uint16_t from, time;
    bool moves, here, dazed;
} head;
static bool head_moved;

/* On a Game Boy Color each apple also is a sprite, because there cannot be another colour in the field. */
#define RED_APPLES 24
static struct {
    uint8_t x, y; /* the cell */
} red_apples[RED_APPLES];
static uint8_t red_count;
static uint8_t head_x, head_y; /* the cell */

static bool crawling, exit_open;
static uint8_t out;       /* how far it has crawled out */
static uint8_t climbed;   /* how far the camera is on its way to the next maze */
static bool climbing;
static uint8_t next_line; /* of the new maze, to be sent */
static int8_t next_row;   /* and of the map */
static bool wiping;
static uint8_t wiped_lines;
static uint8_t shake;     /* pictures left */

#define BITS 6
static struct {
    uint8_t x, y, tile, life;
    int8_t speed_x, speed_y;
} bits[BITS];
static uint8_t next_bit;

static struct {
    uint8_t x, y, life;
    uint8_t letters[6];
    uint8_t length;
} points;
static const char *banner;
static uint8_t banner_left;

static void throw_bit(uint8_t x, uint8_t y, int8_t speed_x, int8_t speed_y, uint8_t tile, uint8_t life)
{
    bits[next_bit].x = x;
    bits[next_bit].y = y;
    bits[next_bit].speed_x = speed_x;
    bits[next_bit].speed_y = speed_y;
    bits[next_bit].tile = tile;
    bits[next_bit].life = life;
    if (++next_bit == BITS) next_bit = 0;
}

static void show_banner(const char *text)
{
    banner = text;
    banner_left = 50;
}

/* "+275", above or below the cell */
static void show_points(uint16_t value, uint8_t x, uint8_t y)
{
    uint8_t zeros = find_digits(value);
    points.length = 1;
    points.letters[0] = TILE_DIGIT + 10;
    for (uint8_t i = zeros; i < 6; i++) points.letters[points.length++] = TILE_DIGIT + digits[i];
    uint8_t half = points.length * 3;
    x = x < half + 4 ? 4 : x - half;
    if (x > 116 - 2 * half) x = 116 - 2 * half;
    points.x = x;
    points.y = y > 40 ? y - 9 : y + 14;
    points.life = 40;
}

/* --- What the rules draw --- */

static const uint8_t (*cells)[5]; /* how they look on this console */

/* A cell at easel_line. An empty one shows what is behind the maze. */
static void paint_cell(uint8_t picture, uint8_t column)
{
    if (picture == PICTURE_EMPTY) clear_cell(column);
    else paint(cells[(uint8_t)(picture - PICTURE_EMPTY) >> 1], column);
}

/* What is in a cell now */
static void note_apple(uint8_t picture, uint8_t x, uint8_t y)
{
    if (!in_colour) return;
    for (uint8_t i = 0; i < red_count; i++) {
        if (red_apples[i].x != x || red_apples[i].y != y) continue;
        if (picture == PICTURE_APPLE) return;
        /* the last one takes its place */
        red_count--;
        red_apples[i].x = red_apples[red_count].x;
        red_apples[i].y = red_apples[red_count].y;
        return;
    }
    if (picture != PICTURE_APPLE || red_count == RED_APPLES) return;
    red_apples[red_count].x = x;
    red_apples[red_count].y = y;
    red_count++;
}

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
    scene = (uint8_t)(game.maze - 1) / 5;
    room = rooms[scene];
    building = true;
    crawling = exit_open = head.dazed = false;
    points.life = banner_left = shake = 0;
    red_count = 0;
    clear_easel();
}

void draw(uint8_t picture, uint8_t x, uint8_t y)
{
    if (building) {
        /* some mazes have hundreds of bricks, and the camera is waiting */
        easel_line = (uint8_t)(y << 2) + y - 5;
        paint_cell(picture, x - 1);
        if (picture == PICTURE_APPLE) note_apple(picture, x, y);
        return;
    }
    if (picture >= PICTURE_HEAD && picture < PICTURE_TAIL) {
        /* An apple in this cell stays there, under the head. In the next step the body is drawn over it. */
        head.direction = (picture - PICTURE_HEAD) >> 1;
        head_moved = true;
        if (game.field[x][y] == DEADLY) {
            head.dazed = true;
            return;
        }
        head_x = x;
        head_y = y;
        if (game.field[x][y] == APPLE) {
            uint8_t left = CELL_X(x), top = CELL_Y(y);
            throw_bit(left, top, -1, -1, TILE_SPARK + 2, 9);
            throw_bit(left, top, 1, -1, TILE_SPARK + 2, 9);
            throw_bit(left, top, -1, 1, TILE_SPARK + 2, 7);
            throw_bit(left, top, 1, 1, TILE_SPARK + 2, 7);
            play_sound(SOUND_BITE);
        }
        return;
    }
    note_apple(picture, x, y);
    easel_line = y * 5 - 5;
    paint_cell(picture, x - 1);
    while (queued > QUEUE_SIZE - CELL_SIZE) next_frame();
    send_cell(x - 1);
    if (picture == PICTURE_APPLE) throw_bit(CELL_X(x) - 2, CELL_Y(y) - 1, 0, 0, TILE_SPARK, 20);
    if (y == 1 && picture == PICTURE_BRICK + 20 && !exit_open) {
        exit_open = true;
        play_sound(SOUND_OPEN);
    }
}

/* The panel has a glass instead of the time bar beside the field. */
void draw_bar(uint8_t picture, uint8_t y)
{
    (void)picture;
    (void)y;
}

void show_panel(void)
{
    static uint8_t stage;
    /* only after the last maze there is another stage and nobody has asked for it */
    if (game.maze_over && game.all_eaten) at_the_top = true;
    else if (game.stage > stage && !building) {
        show_banner("FASTER!");
        play_sound(SOUND_FASTER);
    }
    stage = game.stage;
    update_panel();
}

void show_score(void)
{
    static int32_t score;
    static int16_t extra;
    if (game.score > score && !building) show_points(game.score - score, CELL_X(head_x) + 2, CELL_Y(head_y));
    score = game.score;
    if (game.extra > extra) play_sound(SOUND_LATE);
    extra = game.extra;
    if (game.maze_over && game.all_eaten) {
        show_banner("PERFECT!");
        play_sound(SOUND_PERFECT);
    }
    update_panel();
}

/* --- From one maze to the next: the camera goes up, and the new maze is written ahead of it --- */

#define CLIMB_SPEED 4 /* lines for each picture, as many as can be copied */

static uint8_t last_scene;
static bool to_another_room;

static void begin_climb(void)
{
    base = (base - FLOOR_ROWS) & 31;
    ring = (ring + 8) & 127;
    climbing = true;
    climbed = 0;
    to_another_room = scene != last_scene;
    next_line = FIELD_LINES;
    next_row = FIELD_ROWS - 1;
    load_colours(last_scene, LAYOUT_CLIMB);
    play_sound(SOUND_CLIMB);
}

static void climb(void)
{
    climbed += CLIMB_SPEED;
    screen.scroll_y -= CLIMB_SPEED;
    /* memory has eight lines more than the field: the ones that have just left the screen */
    uint8_t to = climbed > 128 ? 0 : climbed < 8 ? FIELD_LINES : 128 - climbed;
    while (next_line > to) send_line(--next_line);
    /* a row for each picture is faster than the camera. The upper ones are in the place of what is still on the screen. */
    if (next_row > 2 || (climbed >= 48 && next_row >= -SLAB_ROWS)) put_row(next_row--);
    find_splits();
    if (to_another_room && !(climbed & 15)) blend_rooms(scene, climbed >> 4);
    if (climbed == FLOOR_HEIGHT) {
        climbing = false;
        load_colours(scene, scene);
    }
}

/* The same maze again: every eighth line, and then those between them */
static void wipe(void)
{
    while (wiped_lines < FIELD_LINES && queued <= QUEUE_SIZE - LINE_SIZE) {
        uint8_t line = wiped_lines, first = 0;
        while (line >= 15) {
            line -= 15;
            first++;
        }
        send_line((line << 3) + first);
        wiped_lines++;
    }
    if (wiped_lines == FIELD_LINES) wiping = false;
}

static void begin_maze(void)
{
    building = false;
    head.here = true;
    head.moves = false;
    head.direction = UP;
    head_x = DOOR;
    head_y = HEIGHT;
    head.x = CELL_X(DOOR) - 2;
    head.y = CELL_Y(HEIGHT) - 1;
    if (first_maze) load_colours(scene, scene);
    if (!demo) dress_music(scene);
    if (first_maze) {
        first_maze = false;
        uint32_t begin = clock();
        /* the tiles of a column are in both blocks: 8 of them in one, and 7 in the other */
        for (uint8_t x = 0; x < 15; x++) {
            const uint8_t *from = EASEL + ((uint16_t)x << 8);
            uint8_t *to = TILES + ((uint16_t)x << 7);
            copy(to, from, 128);
            copy(to + 0x1000, from + 128, 112);
        }
        for (int8_t i = -SLAB_ROWS; i < FLOOR_ROWS; i++) put_row(i);
        find_splits();
        open_panel();
        shine(FULL, FULL);
        screen_on(next_splits[0]);
        if (!demo) play_song(SONG_GAME);
        /* the pause begins when there is something to see */
        uint32_t lost = clock() - begin;
        began += lost;
        due += lost;
    } else if (game.maze != last_maze) {
        begin_climb();
    } else {
        wiping = true;
        wiped_lines = 0;
        rest_music(false);
    }
    last_maze = game.maze;
    last_scene = scene;
}

/* --- One step after the other --- */

void view_step(void)
{
    if (paused) {
        paused = false;
        screen.shades = normal_shades;
        shine(FULL, FULL);
        pause_music(false);
    }
    if (building) {
        begin_maze();
        return;
    }
    uint8_t x = CELL_X(head_x) - 2, y = CELL_Y(head_y) - 1;
    if (head_moved) {
        head_moved = false;
        if (head.dazed) {
            /* it stops where it was */
            head.moves = false;
            shake = 24;
            rest_music(true);
            play_sound(SOUND_CRASH);
        } else {
            head.x = x - (STEP_X[head.direction] << 2);
            head.y = y - STEP_Y[head.direction] * 5;
            head.from = began;
            head.time = due - began;
            head.moves = true;
        }
    } else if (game.maze_over && game.all_eaten && head.here) {
        /* The rest of the snake follows its head, which is in the shaft by now. */
        crawling = true;
        out++;
        head.x = x;
        head.y = y - 5 * (out - 1);
        head.from = began;
        head.time = due - began;
        head.moves = true;
        if (out > 4) head.here = false;
    }
    if (!game.maze_over) out = 0;
    if (game.tail_y == 1 && game.tail_x == DOOR) crawling = false;
    hurry_music(game.stage, in_a_hurry());
    if (in_a_hurry() && !(game.timer & 3) && !game.dead) play_sound(SOUND_HURRY);
}

/* --- Pictures --- */

static void add_head(void)
{
    uint8_t x = head.x, y = head.y, direction = head.direction;
    if (climbing) y += climbed - FLOOR_HEIGHT;
    if (climbing && y > 143 && y < 240) return;
    if (head.moves) {
        /* where it is by the time the picture is shown: a division by counting, because it has no more than 5 dots to go */
        uint16_t gone = (uint16_t)clock() + FRAME - head.from;
        uint8_t dots = direction & 1 ? 4 : 5, reached = dots;
        if (gone < head.time) {
            uint32_t part = (uint32_t)gone << 2;
            if (dots == 5) part += gone;
            for (reached = 0; part >= head.time; reached++) part -= head.time;
        }
        if (direction == UP) y -= reached;
        else if (direction == DOWN_) y += reached;
        else if (direction == LEFT) x -= reached;
        else x += reached;
    }
    uint8_t flip = direction == DOWN_ ? FLIP_Y : direction == RIGHT ? FLIP_X : 0;
    uint8_t sideways = direction & 1;
    if (!head.dazed && (uint8_t)(frames & 127) < 10) {
        if (sideways) add_sprite(direction == LEFT ? x - 3 : x + 2, y + 2, TILE_TONGUE + 1, flip | OF_APPLE);
        else add_sprite(x + 2, direction == UP ? y - 3 : y + 2, TILE_TONGUE, flip | OF_APPLE);
    }
    /* the pictures are 7 dots wide and high, so turned over they are one dot further */
    if (flip & FLIP_X) x--;
    if (flip & FLIP_Y) y--;
    add_sprite(x, y, (head.dazed ? TILE_DAZED : TILE_HEAD) + sideways, flip | OF_HEAD);
}

/* The part of the snake that is in the shaft, above or below the field */
static void add_shaft(void)
{
    if (crawling && out > 1) {
        add_sprite(SHAFT_X, FIELD_TOP - 8, TILE_BODY, OF_BODY);
        if (out > 2) add_sprite(SHAFT_X, FIELD_TOP - 16, TILE_BODY, OF_BODY);
    }
    if (game.growing && game.tail_y == HEIGHT && game.tail_x == DOOR && !game.extra && game.apples == 10) {
        uint8_t y = FIELD_TOP + FIELD_LINES;
        if (climbing) y += climbed - FLOOR_HEIGHT;
        if (y < 144) add_sprite(SHAFT_X, y, TILE_BODY, OF_BODY);
        if (y < 136 && game.growing > 1) add_sprite(SHAFT_X, y + 8, TILE_BODY, OF_BODY);
    }
    if (exit_open && !crawling && !game.maze_over && frames & 16) add_sprite(SHAFT_X - 2, frames & 8 ? 1 : 2, TILE_ARROW, OTHER_SHADES | OF_WORDS);
}

static void add_word(const char *text, uint8_t x, uint8_t y)
{
    for (; *text; text++, x += 8) {
        uint8_t letter = 0;
        while (WORD_LETTERS[letter] != *text) letter++;
        add_sprite(x, y, TILE_WORD + letter, OTHER_SHADES | OF_WORDS);
    }
}

static uint8_t length_of(const char *text)
{
    uint8_t length = 0;
    while (text[length]) length++;
    return length;
}

static void add_things(void)
{
    for (uint8_t i = 0; i < BITS; i++) {
        if (!bits[i].life) continue;
        uint8_t life = --bits[i].life;
        uint8_t tile = bits[i].tile;
        if (tile == TILE_SPARK) tile += life >> 2 & 1; /* a new apple */
        else {
            bits[i].x += bits[i].speed_x;
            bits[i].y += bits[i].speed_y;
        }
        add_sprite(bits[i].x, bits[i].y, tile, OF_CRUMBS);
    }
    if (points.life) {
        points.life--;
        if (!(points.life & 3)) points.y--;
        uint8_t x = points.x;
        for (uint8_t i = 0; i < points.length; i++, x += 6) add_sprite(x, points.y, points.letters[i], OTHER_SHADES | OF_WORDS);
    }
    if (banner_left) {
        banner_left--;
        add_word(banner, 60 - (length_of(banner) << 2), 64);
    }
}

/* The head beside the number of lives */
static void add_life(void)
{
    add_sprite(120 + 7, 14 * 8 + 1, TILE_HEAD, OF_HEAD);
}

/* Behind everything else. They move with the field. */
static void add_apples(void)
{
    if (!in_colour) return;
    uint8_t top = (base << 3) - screen.scroll_y - 1; /* where the field begins, and a dot higher */
    for (uint8_t i = 0; i < red_count; i++) {
        uint8_t x = red_apples[i].x;
        uint8_t y = red_apples[i].y * 5 - 5 + top;
        if (y < 144 || y > 248) add_sprite((x << 2) - 5, y, 0, OTHER_HALF | OF_APPLE);
    }
}

void view_frame(void)
{
    if (climbing) climb();
    else if (wiping) wipe();
    if (shake) {
        /* the picture turns over for a moment, and the tower trembles */
        static const int8_t PUSH[4] = {0, 2, 0, -2};
        shake--;
        screen.shades = shake > 20 ? flash_shades : normal_shades;
        if (shake == 23) shine(LIGHTNING, FULL);
        else if (shake == 20) shine(FULL, FULL);
        screen.scroll_y = (base << 3) - FIELD_TOP + (shake > 2 ? PUSH[shake >> 1 & 3] : 0);
        find_splits();
    }
    if (head.here && !(wiping && wiped_lines < 60)) add_head();
    add_shaft();
    add_things();
    if (demo && frames & 32) add_word("DEMO", 44, 134);
    add_life();
    add_apples();
    end_sprites();
    animate_panel();
    next_frame();
}

void view_pause(void)
{
    if (!paused) {
        paused = true;
        pause_music(true);
        play_sound(SOUND_PAUSE);
        screen.shades = 0x90; /* everything a shade lighter */
        shine(LITTLE, FULL);
    }
    if (head.here) {
        head.moves = false;
        head.x = CELL_X(head_x) - 2;
        head.y = CELL_Y(head_y) - 1;
        add_head();
    }
    if (frames & 32) add_word("PAUSE", 40, 64);
    add_life();
    add_apples();
    end_sprites();
    next_frame();
}

/* --- Beginning and end --- */

#define WINDOW_Y (*(volatile uint8_t *)0xFF4A)
#define WINDOW_X (*(volatile uint8_t *)0xFF4B)

void view_open(void)
{
    screen_off();
    split_lines();
    uint8_t look = in_colour ? DARK_LOOK : on_television ? SIMPLE_LOOK : LIGHT_LOOK;
    cells = cell_pictures[in_the_dark];
    copy_far(PICTURE_BANK, TILES + FIRST_SHARED * 16, shared_tiles[look], sizeof shared_tiles[0]);
    if (in_colour) {
        other_half(true);
        copy(TILES, apple_tile, sizeof apple_tile);
        other_half(false);
    }
    base = 2;
    ring = 0;
    screen.scroll_x = 0;
    screen.scroll_y = (base << 3) - FIELD_TOP;
    /* The head is white, to be seen in front of the castle. The letters have a light edge. */
    screen.sprite_shades = screen.word_shades = 0xE0;
    normal_shades = NORMAL_SHADES;
    flash_shades = (uint8_t)~NORMAL_SHADES;
    if (on_television) {
        /* there the first shade is the dark, and the last one is green */
        normal_shades = 0xE1;
        flash_shades = 0xE6;
        screen.sprite_shades = 0x2C;
    }
    screen.shades = normal_shades;
    WINDOW_X = 120 + 7;
    WINDOW_Y = 0;
    first_maze = true;
    climbing = wiping = paused = head.here = head_moved = false;
    out = 0;
    for (uint8_t i = 0; i < BITS; i++) bits[i].life = 0;
}

/* The field is walled up from below. */
void view_over(void)
{
    play_song(SONG_OVER);
    screen.shades = normal_shades;
    shine(FULL, FULL);
    screen.scroll_y = (base << 3) - FIELD_TOP;
    find_splits();
    end_sprites();
    uint8_t row = HEIGHT, line = FIELD_LINES;
    do {
        while (row && (uint8_t)(row * 5) + 4 > line) {
            easel_line = row * 5 - 5;
            for (uint8_t x = 0; x < WIDTH; x++) paint(cells[(PICTURE_BRICK + 2 * 5 - PICTURE_EMPTY) >> 1], x);
            row--;
        }
        for (uint8_t count = 4; count; count--) send_line(--line);
        add_life();
        end_sprites();
        next_frame();
    } while (line);
    for (uint8_t left = 150; left; left--) {
        add_word("GAME", 44, 60);
        add_word("OVER", 44, 72);
        add_life();
        end_sprites();
        next_frame();
        if (left < 120 && next_key()) break;
    }
}
