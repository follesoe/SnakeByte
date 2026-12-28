/* Everything around the mazes. See screens.h. The numbers in brackets are the addresses in SNAKE.EXE. */

#include "screens.h"
#include "art.h"
#include "colour.h"
#include "demo.h"
#include "machine.h"
#include "rules.h"
#include "sound.h"
#include "video.h"
#include "view.h"

#define PLAIN (SCREEN_ON | FIRST_BLOCKS | SPRITES_ON | TILES_ON)
#define COLUMNS 20
#define ROWS 18
#define PLACE(column, row) (MAP + ((uint16_t)(row) << 5) + (column))

/* --- Light --- */

static const uint8_t LIGHT[4] = {NORMAL_SHADES, 0x90, 0x40, WHITE};
/* The other way round: from the lightest to the darkest */
static const uint8_t NIGHT[4] = {0x1B, 0x06, 0x01, WHITE};
static const uint8_t *shades = LIGHT; /* of the picture that is shown */

static void set_light(uint8_t i)
{
    screen.shades = screen.sprite_shades = screen.word_shades = shades[i];
    shine(i, i);
}

static void wait_pictures(uint8_t count)
{
    while (count--) next_frame();
}

static void fade_out(void)
{
    for (uint8_t i = 1; i < 4; i++) {
        set_light(i);
        wait_pictures(3);
    }
    shades = LIGHT;
}

static void fade_in(void)
{
    for (uint8_t i = 4; i--;) {
        set_light(i);
        wait_pictures(3);
    }
}

/* Waits, but not longer than until a button is pressed, and returns that. */
static uint8_t wait_or_key(uint8_t seconds)
{
    uint16_t begin = frames, count = seconds * PICTURES_A_SECOND;
    while (frames - begin < count) {
        uint8_t key = next_key();
        if (key) return key;
        next_frame();
    }
    return 0;
}

static void empty_keyboard(void)
{
    while (next_key()) {
    }
}

static uint32_t started; /* the game */

/* --- Text: a letter's tile has the number of its character --- */

static void write_text(uint8_t column, uint8_t row, const char *text)
{
    uint8_t *to = PLACE(column, row);
    while (*text) poke(to++, *text++);
}

static uint8_t length_of(const char *text)
{
    uint8_t length = 0;
    while (text[length]) length++;
    return length;
}

static void write_centred(uint8_t row, const char *text)
{
    write_text((uint8_t)(COLUMNS - length_of(text)) >> 1, row, text);
}

/* Writes a number, with spaces in front of it, and returns where it ends. */
static char *number(char *to, uint32_t value, uint8_t width)
{
    uint8_t zeros = find_digits(value);
    for (uint8_t i = 6 - width; i < 6; i++) {
        if (i >= zeros) *to++ = '0' + digits[i];
        else *to++ = ' ';
    }
    *to = 0;
    return to;
}

static char *short_number(char *to, uint32_t value)
{
    return number(to, value, 6 - find_digits(value));
}

static char *add_text(char *to, const char *from)
{
    while (*from) *to++ = *from++;
    *to = 0;
    return to;
}

/* --- Pages: a sheet of paper on a wall of bricks. Leaves the screen off --- */

/* page is one of those in art.h: which of its letters are golden, for example */
static void open_page(uint8_t page)
{
    screen_off();
    split_lines();
    next_splits[1] = 255;
    load_colours(SCENE_PAGE, page);
    colour_page(page);
    copy(TILES, page_tiles[0], PAGE_TILES * 16);
    copy_letters(TILES + 32 * 16, letter_dots[0], LETTERS * 8);
    uint8_t *to = MAP;
    for (uint8_t row = 0; row < ROWS; row++) {
        for (uint8_t column = 0; column < COLUMNS; column++) {
            uint8_t tile = ' ';
            if (row == 0) tile = column == 0 ? PAGE_TOP_LEFT : column == COLUMNS - 1 ? PAGE_TOP_RIGHT : PAGE_TOP;
            else if (row == ROWS - 1) tile = column == 0 ? PAGE_BOTTOM_LEFT : column == COLUMNS - 1 ? PAGE_BOTTOM_RIGHT : PAGE_BOTTOM;
            else if (column == 0) tile = PAGE_LEFT;
            else if (column == COLUMNS - 1) tile = PAGE_RIGHT;
            poke(to++, tile);
        }
        to += 32 - COLUMNS;
    }
    end_sprites();
    screen.scroll_x = screen.scroll_y = 0;
}

static void show_page(void)
{
    set_light(3);
    screen_on(PLAIN);
    fade_in();
}

/* --- The title --- */

/* A sine with 64 steps, from -16 to 16 */
static const int8_t SINE[64] = {0, 2, 3, 5, 6, 8, 9, 10, 11, 12, 13, 14, 15, 15, 16, 16, 16, 16, 16, 15, 15, 14, 13, 12, 11, 10, 9, 8, 6, 5, 3, 2,
                                0, -2, -3, -5, -6, -8, -9, -10, -11, -12, -13, -14, -15, -15, -16, -16, -16, -16, -16, -15, -15, -14, -13, -12, -11, -10, -9, -8, -6, -5, -3, -2};
#define SHARES 5
#define SHARE_LINES 16
#define PUSH_START_ROW 15

/* Returns the button that ends it, or 0. */
static uint8_t show_title(void)
{
    fade_out();
    screen_off();
    load_colours(SCENE_TITLE, LAYOUT_TITLE);
    if (on_television) shades = NIGHT; /* the first shade is the dark there */
    if (in_colour) copy_far(COLOUR_BANK, TILES, colour_title_tiles, sizeof colour_title_tiles);
    else copy_far(PICTURE_BANK, TILES, title_tiles, sizeof title_tiles);
    uint8_t push_start[COLUMNS];
    for (uint8_t row = 0; row < ROWS; row++) {
        uint8_t *to = row == PUSH_START_ROW ? push_start : PLACE(0, row);
        for (uint8_t twice = row == PUSH_START_ROW ? 2 : 1; twice; twice--, to = PLACE(0, row)) {
            if (in_colour) copy_far(COLOUR_BANK, to, colour_title_map[row], COLUMNS);
            else copy_far(PICTURE_BANK, to, title_map[row], COLUMNS);
        }
        colour_tiles(PLACE(0, row), colour_title_palettes[row], COLUMNS);
        /* the sky goes on beside the screen, for when it moves sideways */
        for (uint8_t column = COLUMNS; column < 32; column++) poke(PLACE(column, row), TITLE_DARK);
        tint(PLACE(COLUMNS, row), 0, 32 - COLUMNS);
    }
    for (uint8_t line = 0; line < 144; line++) wave[line] = 0;
    next_splits[1] = 255;
    end_sprites();
    screen.scroll_x = screen.scroll_y = 0;
    set_light(3);
    wave_lines();
    screen_on(PLAIN);

    /* the snakes come wriggling, line by line, and then they lie still */
    uint8_t key = 0, phase = 0, light = 12;
    for (uint8_t left = 96; left && !key; left--) {
        next_frame();
        /* less and less of it as time goes by, and also further down, where the tower stands */
        uint8_t size = (left >> 3) + 1, line = 0;
        phase++;
        for (uint8_t share = SHARES; share; share--) {
            int8_t offsets[16];
            for (uint8_t i = 0; i < 16; i++) offsets[i] = (int16_t)(SINE[(uint8_t)(i << 2)] * (uint8_t)(size * share)) >> 6;
            for (uint8_t count = SHARE_LINES; count; count--, line++) wave[line] = offsets[(uint8_t)(phase + (line >> 2)) & 15];
        }
        if (light) set_light(--light >> 2);
        key = next_key();
    }
    for (uint8_t line = 0; line < 144; line++) wave[line] = 0;
    set_light(0);
    next_frame();
    split_lines();

    uint16_t begin = frames;
    while (!key && frames - begin < 14 * PICTURES_A_SECOND) {
        next_frame();
        uint8_t beat = (uint8_t)(frames - begin) & 63;
        if (beat == 40 || beat == 0) {
            for (uint8_t column = 4; column < 16; column++) poke(PLACE(column, PUSH_START_ROW), beat ? TITLE_DARK : push_start[column]);
        }
        key = next_key();
    }
    return key;
}

/* --- Instructions [1322], [156c] --- */

typedef struct {
    uint8_t row;
    const char *text;
} Line;

static void show_lines(uint8_t page, const Line *lines, uint8_t count)
{
    fade_out();
    open_page(page);
    for (; count; count--, lines++) write_text(2, lines->row, lines->text);
}

static uint8_t show_story(void)
{
    static const Line LINES[] = {
        {2, "YOU ARE A SNAKE"},  {3, "AND YOUR TASK IS"}, {4, "TO EAT THE"},       {5, "APPLES IN A MAZE"},
        {7, "IF YOU TAKE TOO"},  {8, "LONG YOU GET 3"},   {9, "MORE."},            {11, "ONCE YOU HAVE"},
        {12, "EATEN THEM ALL,"}, {13, "AN EXIT APPEARS"}, {14, "AT THE TOP."},
    };
    show_lines(PAGE_STORY, LINES, sizeof LINES / sizeof *LINES);
    for (uint8_t column = 13; column < 16; column++) poke(PLACE(column, 4), PAGE_APPLE);
    show_page();
    return wait_or_key(9);
}

static uint8_t show_buttons(void)
{
    static const Line LINES[] = {
        {2, "+     STEER"},   {4, "A,B   TURN RIGHT"}, {5, "      OR LEFT"},   {7, "START PAUSE"},
        {9, "HOLD SELECT AND"}, {11, "RIGHT NEXT MAZE"}, {12, "UP    NEXT STAGE"}, {13, "START GIVE UP"},
        {15, "30 MAZES. ENJOY!"},
    };
    show_lines(PAGE_BUTTONS, LINES, sizeof LINES / sizeof *LINES);
    show_page();
    return wait_or_key(9);
}

/* --- The ending: the snake winds its way around the highest tower, up to the moon --- */

#define CELL 8
#define TOWER_BOTTOM 112 /* where the screen begins, on a picture that is a whole map high */
#define DOTS_A_PICTURE 2 /* for the head */

enum { UP, LEFT, DOWN_, RIGHT };

/* The colours of this picture are the other way round, see art.h, and on a Super Game Boy that is what they should be. */
static void set_night(uint8_t i)
{
    static const uint8_t SNAKE[4] = {0xD0, 0x80, 0x40, WHITE};
    static const uint8_t SUPER_SNAKE[4] = {0x38, 0x24, 0x10, WHITE};
    screen.shades = on_television ? LIGHT[i] : NIGHT[i];
    screen.sprite_shades = screen.word_shades = on_television ? SUPER_SNAKE[i] : SNAKE[i];
    shine(i, i);
}

/* Its middle, on the screen. flags are for all of it. */
static void add_climber(uint8_t x, uint8_t y, uint8_t way, uint8_t flags)
{
    uint8_t tile = TILE_CLIMBER, life = frames, turn = 0;
    if (way & 1) tile += 4;
    else if (life < 8) tile += 8;
    if (way == RIGHT) turn = 1;
    if (turn) flags |= FLIP_X;
    x -= 8;
    y -= 8;
    if (life > 100 && life < 112) {
        if (way == UP) add_sprite(x + 4, y - 4, TILE_LICK, flags | OF_APPLE);
        else add_sprite(turn ? x + 12 : x - 4, y + 4, TILE_LICK + 1, flags | OF_APPLE);
    }
    for (uint8_t i = 0; i < 4; i++) add_sprite(x + ((i & 1) << 3), y + ((i & 2) << 2), tile + (i ^ turn), flags | OF_CLIMBER);
}

static void add_bats(void)
{
    static const uint8_t LINES[3] = {66, 82, 74}; /* below its head at the end */
    for (uint8_t i = 0; i < 3; i++) {
        uint8_t gone = (uint8_t)(frames >> 1) + i * 90, x = i & 1 ? 216 - gone : gone - 40;
        uint8_t dip = (uint8_t)(gone >> 1) & 15, y = LINES[i] + (dip & 8 ? 15 - dip : dip) - screen.scroll_y;
        /* those that are not on the screen: x is between -40 and 0, or beyond the right side */
        if (x >= 152 || y >= 144) continue;
        uint8_t tile = TILE_BAT + (frames & 16 ? 2 : 0);
        add_sprite(x, y, tile, OF_BATS);
        add_sprite(x + 8, y, tile + 1, OF_BATS);
    }
}

void show_ending(void)
{
    static const char *const LINES[2][2] = {{ENDING_DONE_1, ENDING_DONE_2}, {ENDING_NEXT_1, ENDING_NEXT_2}};
    static const char TITLE[] = ENDING_TITLE;
    uint32_t begin = clock();
    fade_out();
    screen_off();
    split_lines();
    next_splits[1] = 255;
    load_colours(SCENE_ENDING, LAYOUT_ENDING);
    if (in_colour) copy_far(COLOUR_BANK, TILES, colour_ending_tiles, sizeof colour_ending_tiles);
    else copy_far(NOTE_BANK, TILES, ending_tiles, sizeof ending_tiles);
    for (uint8_t row = 0; row < 32; row++) {
        if (in_colour) copy_far(COLOUR_BANK, PLACE(0, row), colour_ending_map[row], COLUMNS);
        else copy_far(NOTE_BANK, PLACE(0, row), ending_map[row], COLUMNS);
        colour_tiles(PLACE(0, row), colour_ending_palettes[row], COLUMNS);
    }
    /* the way does not have to be in the cartridge: there is room where the maze was */
    Step *step = (Step *)EASEL;
    copy_far(NOTE_BANK, EASEL, climb_steps, sizeof climb_steps);
    uint8_t *look = EASEL + sizeof climb_steps; /* the tile and its palette for each step in colour */
    copy_far(COLOUR_BANK, look, colour_steps, sizeof colour_steps);
    tint(PLACE(1, 1), ENDING_GOLD, COLUMNS - 2);
    screen.scroll_x = 0;
    screen.scroll_y = TOWER_BOTTOM;
    end_sprites();
    set_night(3);
    screen_on(PLAIN);
    play_song(SONG_BEST);
    empty_keyboard();

    uint8_t left = CLIMB_STEPS - 1, gone = 0, light = 12, came_from = 0;
    uint16_t since = 0; /* pictures at the top */
    for (;;) {
        uint8_t x = step->x * CELL + CELL / 2, y = step->y * CELL + CELL / 2, way = step->way & 3;
        if (left) {
            if (way == UP) y -= gone;
            else if (way == LEFT) x -= gone;
            else x += gone;
            uint8_t flags = came_from | (step->way & BEHIND);
            if (gone == CELL / 2) came_from = step->way & BEHIND;
            gone += DOTS_A_PICTURE;
            if (gone == CELL) {
                gone = 0;
                poke(PLACE(step->x, step->y), in_colour ? look[0] : step->tile);
                tint(PLACE(step->x, step->y), look[1], 1);
                look += 2;
                step++;
                left--;
            }
            add_climber(x, y - screen.scroll_y, way, flags);
        } else {
            add_climber(x, y - screen.scroll_y, UP, 0);
            since++;
        }
        /* the screen follows its head, up to the top */
        if (screen.scroll_y && frames & 1 && y < screen.scroll_y + 84) {
            screen.scroll_y--;
            if (!(screen.scroll_y & 7)) load_colours(SCENE_ENDING, LAYOUT_ENDING + ((uint8_t)(TOWER_BOTTOM - screen.scroll_y) >> 3));
        }
        add_bats();
        end_sprites();
        if (light) set_night(--light >> 2);
        /* or else it would be as light as the moon */
        if (on_television && !screen.scroll_y && y < 84) screen.sprite_shades = 0x2C;
        next_frame();

        if (since) {
            uint8_t letter = since >> 2;
            if (!(since & 3) && letter <= sizeof TITLE - 1 && since < 256) poke(PLACE(1 + letter, 1), TITLE[letter - 1]);
            for (uint8_t i = 0; i < 2; i++) {
                if (since != (i ? 600 : 120)) continue;
                for (uint8_t line = 0; line < 2; line++) {
                    write_text(1, 3 + line, "                  ");
                    write_centred(3 + line, LINES[i][line]);
                }
            }
            if (since == 300) {
                for (uint8_t row = 15; row < 17; row++) {
                    tint(PLACE(0, row), ENDING_GOLD, 5);
                    tint(PLACE(15, row), ENDING_GOLD, 5);
                }
            }
            if (since > 300) {
                bool on = frames & 32;
                char stage[4] = "  ";
                write_text(0, 15, on ? ENDING_PUSH : "     ");
                write_text(0, 16, on ? ENDING_START : "     ");
                write_text(15, 15, on ? ENDING_STAGE : "     ");
                number(stage + 2, game.stage, 1);
                write_text(15, 16, on ? stage : "   ");
            }
            if (since == 1000) since = 400;
        }
        if (next_key() == KEY_PAUSE) break;
    }
    play_sound(SOUND_START);
    for (uint8_t i = 1; i < 4; i++) {
        set_night(i);
        wait_pictures(3);
    }
    end_sprites();
    empty_keyboard();
    /* it is not a part of the game */
    started += clock() - begin;
}

/* --- High scores: the same table as in the original's SNAKE.TOP, with shorter names --- */

#define PLACES 6
#define NAME_LENGTH 9

typedef struct {
    char name[NAME_LENGTH + 1];
    int32_t score;
} Place;

struct {
    char mark[4];
    Place places[PLACES];
    uint8_t music;
    uint16_t sum;
} table;

static uint8_t rank; /* of the last game, or 0 */
static uint32_t lasted;

static uint16_t sum_of_table(void)
{
    uint16_t sum = 1983;
    const uint8_t *bytes = (const uint8_t *)&table;
    for (uint8_t i = 0; i < sizeof table - 2; i++) sum = (sum << 1 | sum >> 15) + bytes[i];
    return sum;
}

static void save_scores(void) /* [0dbb] */
{
    table.music = music_type;
    table.sum = sum_of_table();
    battery_write(&table, sizeof table);
}

void load_scores(void) /* [0d57] */
{
    static const char MARK[4] = {'S', 'N', 'K', 'G'};
    battery_read(&table, sizeof table);
    bool known = table.sum == sum_of_table();
    for (uint8_t i = 0; i < 4; i++) known = known && table.mark[i] == MARK[i];
    if (!known) {
        for (uint8_t i = 0; i < 4; i++) table.mark[i] = MARK[i];
        for (uint8_t i = 0; i < PLACES; i++) {
            Place *place = &table.places[i];
            for (uint8_t j = 0; j < NAME_LENGTH; j++) place->name[j] = ' ';
            place->name[NAME_LENGTH] = 0;
            place->score = 0;
        }
        table.music = TYPE_A;
    }
    music_type = table.music;
}

int32_t best_score(void)
{
    return table.places[0].score;
}

static void take_place(void) /* [0dff] */
{
    uint8_t i = PLACES;
    while (i > 0 && game.score >= table.places[i - 1].score) i--;
    rank = i < PLACES ? i + 1 : 0;
    if (!rank) return;
    for (uint8_t j = PLACES - 1; j > i; j--) table.places[j] = table.places[j - 1];
    Place *place = &table.places[i];
    for (uint8_t j = 0; j < NAME_LENGTH; j++) place->name[j] = ' ';
    place->score = game.score;
}

/* A line of the list: the place, the name and the points. While the name is written there is a cursor in it. */
#define NO_CURSOR 255
#define HIDDEN_CURSOR 254
static void write_place(uint8_t i, uint8_t row, uint8_t cursor)
{
    char text[20];
    const Place *place = &table.places[i];
    text[0] = '1' + i;
    text[1] = ' ';
    char *to = add_text(text + 2, place->name);
    if (cursor < NAME_LENGTH) text[2 + cursor] = '_';
    if (cursor == NO_CURSOR) {
        uint8_t letters = 0;
        for (uint8_t j = 0; j < NAME_LENGTH; j++) letters += place->name[j] != ' ';
        if (!letters) {
            for (uint8_t j = 0; j < NAME_LENGTH; j++) text[2 + j] = '.';
        }
    }
    *to++ = ' ';
    number(to, place->score, 6);
    write_text(1, row, text);
}

#define ROW_OF_PLACE(i) (5 + ((i) << 1))

static void open_list(void)
{
    fade_out();
    open_page(PAGE_LIST);
    write_centred(2, "BEST APPLE EATERS");
    for (uint8_t i = 0; i < PLACES; i++) write_place(i, ROW_OF_PLACE(i), NO_CURSOR);
}

static uint8_t show_list(void)
{
    open_list();
    show_page();
    return wait_or_key(8);
}

/* Up and down go through the letters, left and right through the name. */
static void enter_name(void) /* [0ef8] */
{
    static const char LETTERS_IN_ORDER[] = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-!?'&";
    const uint8_t count = sizeof LETTERS_IN_ORDER - 1;
    uint8_t i = rank - 1, row = ROW_OF_PLACE(i), at = 0, held_for = 0;
    Place *place = &table.places[i];

    empty_keyboard();
    for (uint8_t blink = 0;; blink++) {
        uint8_t key = next_key();
        if (key == KEY_PAUSE) break;
        int8_t turn = key == KEY_UP ? 1 : key == KEY_DOWN ? -1 : 0;
        if (key || !(pad & (PAD_UP | PAD_DOWN))) held_for = 0;
        else if (++held_for == 28) {
            held_for = 24;
            turn = pad & PAD_UP ? 1 : -1;
        }
        if (turn) {
            uint8_t letter = 0;
            while (LETTERS_IN_ORDER[letter] != place->name[at]) letter++;
            letter += turn;
            if (letter == 255) letter = count - 1;
            if (letter == count) letter = 0;
            place->name[at] = LETTERS_IN_ORDER[letter];
        }
        if ((key == KEY_RIGHT || key == KEY_TURN_RIGHT) && at < NAME_LENGTH - 1) at++;
        if (key == KEY_TURN_LEFT || key == KEY_ERASE) place->name[at] = ' ';
        if ((key == KEY_LEFT || key == KEY_TURN_LEFT || key == KEY_ERASE) && at > 0) at--;
        if (key || turn) {
            blink = 0;
            play_sound(SOUND_MOVE);
        }
        write_place(i, row, blink & 16 ? HIDDEN_CURSOR : at);
        next_frame();
    }
    write_place(i, row, NO_CURSOR);
    play_sound(SOUND_START);
    save_scores();
}

/* --- The result [0c2c] --- */

void start_watch(void)
{
    started = clock();
}

static char *write_time(char *to) /* [01b2], [0263] */
{
    uint16_t hours = 0;
    uint8_t minutes = 0, seconds = 0;
    for (; lasted >= 3600 * SECOND; lasted -= 3600 * SECOND) hours++;
    for (; lasted >= 60 * SECOND; lasted -= 60 * SECOND) minutes++;
    for (; lasted >= SECOND; lasted -= SECOND) seconds++;
    if (hours) to = add_text(short_number(to, hours), " H ");
    if (hours || minutes) return add_text(short_number(add_text(short_number(to, minutes), seconds < 10 ? ":0" : ":"), seconds), " MIN");
    return add_text(short_number(to, seconds), " SEC");
}

void show_result(void)
{
    char text[24];
    lasted = clock() - started;
    take_place();
    empty_keyboard();
    view_over();
    fade_out();
    open_page(rank == 1 ? PAGE_RECORD : PAGE_RESULT);
    write_centred(3, "YOU LASTED");
    write_time(text);
    write_centred(4, text);
    write_centred(6, "AND SCORED");
    add_text(short_number(text, game.score), " POINTS !");
    write_centred(7, text);
    if (rank == 1) {
        write_centred(10, "AND THAT IS A");
        write_centred(11, "HIGHSCORE !");
        play_song(SONG_BEST);
    } else if (rank) {
        add_text(short_number(add_text(text, "THIS RANKS NO "), rank), "");
        write_centred(10, text);
        write_centred(11, "OVERALL !");
    } else {
        write_centred(10, "SADLY, THAT IS");
        write_centred(11, "NOT ENOUGH FOR");
        write_centred(12, "THE LIST !");
    }
    /* what the original says to those who have had enough */
    if (game.lives) {
        write_centred(14, "SUIT YOURSELF,");
        write_centred(15, "YOU A**HOLE !");
    }
    show_page();
    wait_or_key(rank ? 4 : 5);
    empty_keyboard();
    if (!rank) return;
    open_list();
    show_page();
    enter_name();
    wait_or_key(4);
    empty_keyboard();
}

/* --- What is there to choose: the music, as in the games of 1989 --- */

#define MUSIC_ROW(i) (3 + ((i) << 1))

static void write_choice(uint8_t chosen, bool on)
{
    static const char *const NAMES[TYPES] = {"A-TYPE", "B-TYPE", "C-TYPE", "OFF"};
    for (uint8_t i = 0; i < TYPES; i++) {
        write_text(7, MUSIC_ROW(i), NAMES[i]);
        poke(PLACE(5, MUSIC_ROW(i)), i == chosen && on ? '>' : ' ');
    }
}

static void choose_music(void)
{
    fade_out();
    open_page(PAGE_MUSIC);
    write_centred(1, "MUSIC TYPE");
    write_choice(music_type, true);
    for (uint8_t column = 1; column < COLUMNS - 1; column++) {
        poke(PLACE(column, 10), PAGE_LINE);
        poke(PLACE(column, 15), PAGE_LINE);
    }
    write_centred(11, "TOP 3");
    for (uint8_t i = 0; i < 3; i++) write_place(i, 12 + i, NO_CURSOR);
    write_centred(16, "START: PLAY");
    show_page();
    empty_keyboard();
    play_song(SONG_GAME);
    uint8_t before = music_type;
    for (;;) {
        uint8_t key = next_key();
        if (key == KEY_PAUSE) break;
        uint8_t chosen = music_type;
        if (key == KEY_UP && chosen > 0) chosen--;
        if (key == KEY_DOWN && chosen < TYPES - 1) chosen++;
        if (chosen != music_type) {
            music_type = chosen;
            play_song(SONG_GAME);
            play_sound(SOUND_MOVE);
        }
        write_choice(chosen, frames & 16);
        next_frame();
    }
    write_choice(music_type, true);
    if (music_type != before) save_scores();
}

/* --- What the Game Boy does while nobody plays --- */

/* A game that was played on the original. The rules are the same, so the same keys lead to the same end. */
static uint8_t show_demo(void)
{
    fade_out();
    game.seed = DEMO_SEED;
    start_demo(demo_keys);
    view_open();
    start_clock();
    play(DEMO_MAZE);
    demo = false;
    return next_key();
}

void wait_for_start(void)
{
    rank = 0;
    play_song(SONG_TITLE);
    empty_keyboard();
    for (;;) {
        if (show_title() == KEY_PAUSE) break;
        if (show_story() == KEY_PAUSE) break;
        if (show_buttons() == KEY_PAUSE) break;
        if (show_demo() == KEY_PAUSE) break;
        if (show_list() == KEY_PAUSE) break;
    }
    play_sound(SOUND_START);
    choose_music();
    play_song(SONG_NONE);
    play_sound(SOUND_START);
    fade_out();
}
