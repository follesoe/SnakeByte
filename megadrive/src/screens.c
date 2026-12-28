/* Everything around the mazes. See screens.h. The numbers in brackets are the addresses in SNAKE.EXE. */

#include "screens.h"
#include "art.h"
#include "demo.h"
#include "machine.h"
#include "mazes.h"
#include "rules.h"
#include "music.h"
#include "sound.h"
#include "video.h"
#include "view.h"

static uint32_t started; /* the game, in milliseconds */

/* --- Text --- */

/* Writes a number, with spaces in front of it, and returns where it ends. */
static char *number(char *to, uint32_t value, int width)
{
    char digits[10];
    int count = 0;
    do {
        /* the processor divides 32 bits by 16 only if the result fits in 16 */
        uint16_t high = value >> 16, low = value;
        uint16_t high_result = high / 10;
        uint32_t rest = ((uint32_t)(high % 10) << 16) | low;
        uint16_t low_result = rest / 10;
        digits[count++] = '0' + (rest - low_result * 10);
        value = ((uint32_t)high_result << 16) | low_result;
    } while (value);
    for (int i = count; i < width; i++) *to++ = ' ';
    while (count) *to++ = digits[--count];
    *to = 0;
    return to;
}

static char *copy(char *to, const char *from)
{
    while (*from) *to++ = *from++;
    *to = 0;
    return to;
}

static int length_of(const char *text)
{
    int length = 0;
    while (text[length]) length++;
    return length;
}

/* --- Pages: a box in front of the world, which lies in the shade --- */

#define PAGE_LEFT 2
#define PAGE_RIGHT 37
#define PAGE_TOP 1
#define PAGE_BOTTOM 26
#define INSIDE (PAGE_LEFT + 2)
#define PAGE(tile) (LIT | PALETTE(LETTERS) | (TILE_PANEL + (tile)))

static int writer_count; /* the snakes of the title */
static void show_writers(void);

/* The next picture. The heads in the title are sprites, and those are gone if nobody asks for them again. */
static void show_picture(void)
{
    show_writers();
    next_frame();
}

static void fade_out(void)
{
    while (dimmed < 7) {
        dimmed++;
        show_picture();
    }
}

static void fade_in(void)
{
    /* a few pictures in the dark, until the new world has arrived */
    for (int i = 0; i < 4 || !world_is_here(); i++) next_frame();
    while (dimmed > 0) {
        dimmed--;
        next_frame();
    }
}

static void open_page(void)
{
    fade_out();
    writer_count = 0;
    clear_plane();
    show_window(false);
    scroll_x = scroll_y = 0;
    for (int row = 0; row < SCREEN_ROWS; row++) {
        for (int column = 0; column < SCREEN_COLUMNS; column++) put_tile(column, row, 0);
    }
    for (int row = PAGE_TOP; row <= PAGE_BOTTOM; row++) {
        int down = row == PAGE_TOP ? 0 : row == PAGE_BOTTOM ? 2 : 1;
        for (int column = PAGE_LEFT; column <= PAGE_RIGHT; column++) {
            int across = column == PAGE_LEFT ? 0 : column == PAGE_RIGHT ? 2 : 1;
            static const uint8_t EDGES[3][3] = {{8, 6, 9}, {1, 0, 2}, {10, 7, 11}};
            put_tile(column, row, PAGE(EDGES[down][across]));
        }
    }
}

static void print(int row, uint16_t font, const char *text)
{
    write_text(INSIDE, row, font, text);
}

static void print_centred(int row, uint16_t font, const char *text)
{
    write_text((SCREEN_COLUMNS - length_of(text)) >> 1, row, font, text);
}

static void clear_line(int row)
{
    for (int column = PAGE_LEFT + 1; column < PAGE_RIGHT; column++) put_tile(column, row, PAGE(0));
}

/* Waits, but not longer than until a button is pressed, and returns that. */
static int wait_or_key(int milliseconds)
{
    for (uint32_t start = now; now - start < milliseconds * 1000u;) {
        int key = next_key();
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

/* --- The title: every letter is written by snakes [10b6] --- */

#define LOGO_COLUMN 5
#define LOGO_ROW 2
#define WRITERS 24
#define WRITING_TIME 2 /* pictures for each cell */

enum { UP, LEFT, DOWN_, RIGHT };
static const int8_t STEP_X[4] = {0, -1, 0, 1};
static const int8_t STEP_Y[4] = {-1, 0, 1, 0};

static struct {
    int8_t x, y;
    uint8_t direction;
    bool begun, done;
} writers[WRITERS];
static int writing_step; /* from one cell to the next */

static void find_writers(void)
{
    writer_count = 0;
    for (int y = 0; y < LOGO_ROWS; y++) {
        for (int x = 0; x < LOGO_COLUMNS; x++) {
            int picture = logo[y][x];
            if (picture < PICTURE_TAIL || picture >= PICTURE_BODY || writer_count == WRITERS) continue;
            writers[writer_count].x = x;
            writers[writer_count].y = y;
            writers[writer_count].direction = (picture - PICTURE_TAIL) >> 1;
            writers[writer_count].begun = writers[writer_count].done = false;
            writer_count++;
        }
    }
}

/* Each snake goes one cell further along the drawing. */
static bool write_logo(void)
{
    bool busy = false;
    for (int i = 0; i < writer_count; i++) {
        if (writers[i].done) continue;
        busy = true;
        int x = writers[i].x, y = writers[i].y, way = writers[i].direction;
        int picture = logo[y][x];
        uint16_t tile = TILE_TAIL + way;
        if (writers[i].begun) {
            /* the drawing does not say in which direction the snake goes through a cell */
            int from = (way + 2) & 3, a = (picture - PICTURE_BODY) >> 3, b = ((picture - PICTURE_BODY) >> 1) & 3;
            way = a == from ? b : a;
            tile = TILE_BODY + (from << 2) + way;
        }
        put_tile(LOGO_COLUMN + x, LOGO_ROW + y, LIT | PALETTE(SNAKE) | tile);
        writers[i].begun = true;
        writers[i].x += STEP_X[way];
        writers[i].y += STEP_Y[way];
        writers[i].direction = way;
        int next = logo[writers[i].y][writers[i].x];
        writers[i].done = next >= PICTURE_HEAD && next < PICTURE_TAIL;
    }
    return busy;
}

/* A head on its way to a cell of the screen, with that many pixels to go. `phase` is for the tongue and the eyelids. */
static void add_head(int x, int y, int way, int to_go, int phase, uint16_t in_front)
{
    uint16_t place = in_front | PALETTE(SNAKE) | (way == DOWN_ ? FLIP_V : way == RIGHT ? FLIP_H : 0);
    int life = (frames + phase) & 255;
    x -= 4 + STEP_X[way] * to_go;
    y -= 4 + STEP_Y[way] * to_go;
    if (life > 100 && life < 112) add_sprite(x + 4 + STEP_X[way] * 9, y + 4 + STEP_Y[way] * 9, 1, 1, place | (TILE_TONGUE + (way & 1)));
    add_sprite(x, y, 2, 2, place | (TILE_HEAD + (life < 8 ? 2 * 8 : 0) + (way & 1 ? 4 : 0)));
}

static void show_writers(void)
{
    for (int i = 0; i < writer_count; i++) {
        if (!writers[i].begun) continue;
        int to_go = writers[i].done ? 0 : (WRITING_TIME - 1 - writing_step) * 8 / WRITING_TIME;
        add_head((LOGO_COLUMN + writers[i].x) * 8, (LOGO_ROW + writers[i].y) * 8, writers[i].direction, to_go, i * 37, LIT);
    }
}

#define JOURNEY 5200000 /* from the sky down to the castle, in microseconds */
#define TITLE_TIME 14000

/* Returns the button that ends it, or 0. */
static int show_title(bool journey)
{
    fade_out();
    clear_plane();
    show_window(false);
    scroll_x = scroll_y = 0;
    want_colours(LETTERS, letter_colours);
    want_colours(SNAKE, snake_colours);
    find_writers();

    if (journey) {
        /* once, after the console has been turned on: through all of the world */
        sky = 0;
        uint32_t start = now;
        int zone = -1;
        while (now - start < JOURNEY) {
            uint32_t part = (now - start) / (JOURNEY / 256);
            uint32_t gentle = part * part * (768 - 2 * part) >> 8;
            int y = gentle * WORLD_BOTTOM >> 16;
            int here = (WORLD_BOTTOM - y) / (SCREEN_ROWS * 8 / 4 * 5);
            if (here > ZONES - 1) here = ZONES - 1;
            if (here != zone) {
                want_colours(WORLD, world_colours[here]);
                if (zone < 0) take_colours();
                zone = here;
            }
            show_world(y);
            if (dimmed && frames & 1) dimmed--;
            next_frame();
            int key = next_key();
            if (key) {
                if (key == KEY_PAUSE) return key;
                /* down there it is another place, and its tiles have to come first */
                fade_out();
                break;
            }
        }
    }
    sky = title_sky;
    want_colours(WORLD, daylight_colours);
    if (!journey) take_colours();
    show_world(WORLD_BOTTOM);
    if (dimmed) fade_in();

    writing_step = 0;
    bool writing = true;
    for (uint32_t start = now; now - start < TITLE_TIME * 1000u;) {
        if (writing && writing_step == 0) writing = write_logo();
        if (!(frames & 3)) change_tiles(TILE_BODY, body_frames[(frames >> 2) & 7], 16);
        if (!writing) {
            bool on = frames & 32;
            print_centred(20, TILE_FREE, on ? "PRESS START BUTTON" : "                  ");
            print_centred(24, TILE_FREE, "@ 2026 CLAUDE & JONAS FOLLESOE");
        }
        show_picture();
        if (writing && ++writing_step == WRITING_TIME) writing_step = 0;
        int key = next_key();
        if (key) return key;
    }
    return 0;
}

static int show_instructions(void) /* [1322], [156c] */
{
    static const struct {
        uint8_t row;
        uint16_t font;
        const char *text;
    } LINES[] = {
        {5, TILE_WHITE, "YOU ARE A SNAKE, AND YOUR TASK"},
        {6, TILE_WHITE, "IS TO EAT THE APPLES    THAT ARE"},
        {7, TILE_WHITE, "LYING AROUND IN A MAZE. IF YOU"},
        {8, TILE_WHITE, "TAKE TOO LONG YOU GET 3 MORE,"},
        {9, TILE_WHITE, "WHICH HAVE TO BE EATEN AS WELL."},
        {11, TILE_WHITE, "ONCE YOU HAVE EATEN THEM ALL, AN"},
        {12, TILE_WHITE, "EXIT APPEARS AT THE TOP. FOR"},
        {13, TILE_WHITE, "EVERY MAZE YOU GET ANOTHER LIFE."},
        {14, TILE_WHITE, "THERE ARE 30. NOW, HAVE FUN!"},
        {17, TILE_GOLD, "PAD"},
        {17, TILE_WHITE, "          STEER"},
        {18, TILE_GOLD, "A, C"},
        {18, TILE_WHITE, "          TURN LEFT, TURN RIGHT"},
        {19, TILE_GOLD, "START"},
        {19, TILE_WHITE, "          PAUSE"},
        {21, TILE_GOLD, "B + RIGHT"},
        {21, TILE_WHITE, "          NEXT MAZE"},
        {22, TILE_GOLD, "B + UP"},
        {22, TILE_WHITE, "          NEXT STAGE"},
        {23, TILE_GOLD, "B + START"},
        {23, TILE_WHITE, "          END THE GAME"},
    };
    open_page();
    print_centred(3, TILE_GOLD, "HOW TO PLAY SNAKE-BYTE");
    for (unsigned i = 0; i < sizeof LINES / sizeof *LINES; i++) {
        const char *text = LINES[i].text;
        int indent = 0;
        while (text[indent] == ' ') indent++;
        write_text(INSIDE + indent, LINES[i].row, LINES[i].font, text + indent);
    }
    put_tile(INSIDE + 21, 6, LIT | PALETTE(SNAKE) | TILE_ICON_APPLE);
    fade_in();
    return wait_or_key(12000);
}

/* --- The ending: the snake winds its way around the highest tower, up to the moon --- */

#define TOWER_BOTTOM ((ENDING_ROWS - SCREEN_ROWS) * 8) /* where the camera begins */
#define PIXEL_TIME 6250                                /* for the head, in microseconds */
#define LETTER_TIME 70000

/* The tiles of the walls make room for those of the tower, and come back afterwards. */
static void swap_tiles(int first, const Tile *from, int count)
{
    for (int i = 0; i < count; i += 32) change_tiles(first + i, from[i], count - i < 32 ? count - i : 32);
    next_frame();
}

static void add_bats(uint32_t gone)
{
    static const struct {
        int16_t from, y, speed;
    } BATS[] = {{-40, 96, 5}, {360, 70, -4}, {-200, 58, 6}};
    int time = gone >> 16; /* 15 of them make a second */
    for (int i = 0; i < 3; i++) {
        int x = ((BATS[i].from + (int)(gone >> 12) * BATS[i].speed / 16) & 511) - 64;
        int dip = (time + i * 5) & 15;
        int flap = ((time >> 1) + i) & 1;
        add_sprite(x, BATS[i].y - scroll_y + (dip < 8 ? dip : 15 - dip), 2, 1, LIT | PALETTE(WALLS) | (TILE_BAT + 2 * flap));
    }
}

static int drawn; /* cells of the snake */

/* The snake, up to the step that it has reached: tiles in front of the tower, and sprites for what looks out behind it. */
static void show_climb(int step, int pixels)
{
    for (; drawn < step; drawn++) {
        const Step *cell = &climb_steps[drawn];
        if (cell->place == IN_FRONT) put_tile(cell->x, cell->y, LIT | PALETTE(SNAKE) | (TILE_BODY + cell->way));
    }
    const Step *here = &climb_steps[step], *before = step ? here - 1 : here;
    bool behind = here->place != IN_FRONT || before->place != IN_FRONT;
    add_head(here->x * 8, here->y * 8 - scroll_y, before->way & 3, 7 - pixels, 0, behind ? 0 : LIT);
    for (int i = 0; i < step; i++) {
        const Step *cell = &climb_steps[i];
        if (cell->place == HALF_BEHIND) add_sprite(cell->x * 8, cell->y * 8 - scroll_y, 1, 1, PALETTE(SNAKE) | (TILE_BODY + cell->way));
    }
}

void show_ending(void)
{
    uint32_t begin = now_in_milliseconds();
    fade_out();
    clear_plane();
    show_window(false);
    scroll_x = 0;
    swap_tiles(TILE_ENDING, ending_tiles, ENDING_TILES);
    for (int row = 0; row < ENDING_ROWS; row++) {
        for (int column = 0; column < ENDING_COLUMNS; column++) put_tile(ENDING_LEFT + column, row, LIT | PALETTE(WALLS) | ending_map[row][column]);
    }
    want_colours(WALLS, ending_colours);
    want_colours(WORLD, world_colours[ZONES - 1]);
    take_colours();
    play_song(SONG_BEST);
    scroll_y = TOWER_BOTTOM;
    show_world(TOWER_BOTTOM / 2);
    for (int i = 0; i < 4 || !world_is_here(); i++) next_frame();

    static const char *const LINES[] = {"YOU HAVE CLIMBED THE CASTLE", "NEW APPLES HAVE FALLEN AT THE GATE"};
    char stage[16];
    number(copy(stage, "FOR STAGE "), game.stage, 1);
    drawn = 0;
    empty_keyboard();
    uint32_t start = now, arrived = 0;
    for (bool leaving = false; dimmed < 7 || !leaving;) {
        const uint32_t whole = (CLIMB_STEPS - 1) * 8 * PIXEL_TIME;
        uint32_t gone = now - start;
        if (gone >= whole) {
            if (!arrived) arrived = now;
            gone = whole;
        }
        int pixels = gone / PIXEL_TIME;
        /* the camera starts and stops gently */
        uint32_t part = gone / (whole >> 8);
        scroll_y = TOWER_BOTTOM - (int)((part * part * (768 - 2 * part) >> 16) * TOWER_BOTTOM >> 8);
        show_world(scroll_y >> 1);
        show_climb(arrived ? CLIMB_STEPS - 1 : (pixels >> 3) + 1, arrived ? 7 : pixels & 7);
        change_tiles(TILE_BODY, body_frames[arrived ? (frames >> 2) & 7 : pixels & 7], 16);
        add_bats(now - start);
        if (arrived) {
            char letters[16];
            uint32_t since = now - arrived;
            int count = since / LETTER_TIME;
            copy(letters, "CONGRATULATIONS");
            for (int i = count; i < 15; i++) letters[i] = ' ';
            add_big_text(letters, SCREEN_COLUMNS * 4, 10, true);
            if (since > 2500000) print_centred(4, TILE_FREE, LINES[since > 9000000]);
            if (since > 5000000) {
                bool on = frames & 32;
                write_text(1, 24, TILE_FREE, on ? "PRESS START" : "           ");
                write_text(28, 24, TILE_FREE, on ? stage : "           ");
            }
        }
        if (next_key() == KEY_PAUSE) {
            leaving = true;
            play_sound(SOUND_START);
        }
        if (leaving) dimmed++;
        else if (dimmed) dimmed--;
        next_frame();
    }
    clear_plane();
    next_frame();
    swap_tiles(0, tiles, TILE_BODY);
    empty_keyboard();
    /* it is not a part of the game */
    started += now_in_milliseconds() - begin;
}

/* --- High scores: the same table as in the original's SNAKE.TOP --- */

#define PLACES 8
#define NAME_LENGTH 15

typedef struct {
    char name[NAME_LENGTH + 1];
    int32_t score;
    uint16_t hours, minutes, seconds;
} Place;

typedef struct {
    char mark[4];
    Place places[PLACES];
    uint16_t sum;
} Table;

static Table table;
static int rank; /* of the last game, or 0 */
static uint16_t hours, minutes, seconds;

static const char MARK[3] = {'S', 'N', 'K'};

/* The last letter of the mark says which music was chosen. That way the lists of earlier versions are still good. */
static const Song MUSIC[] = {SONG_KING, SONG_FUGUE, SONG_SLITHER, SONG_NONE};
#define KINDS_OF_MUSIC 4
static uint8_t music;

static uint16_t sum_of(const Table *t)
{
    uint16_t sum = 1983;
    const uint8_t *bytes = (const uint8_t *)t;
    for (unsigned i = 0; i < sizeof(Table) - 2; i++) sum = (sum << 1 | sum >> 15) + bytes[i];
    return sum;
}

void load_scores(void) /* [0d57] */
{
    battery_read(&table, sizeof table);
    bool known = table.sum == sum_of(&table);
    for (int i = 0; i < 3; i++) known &= table.mark[i] == MARK[i];
    music = table.mark[3] - '1';
    if (music >= KINDS_OF_MUSIC) music = 0;
    song_of_the_game = MUSIC[music];
    if (known) return;
    for (int i = 0; i < 3; i++) table.mark[i] = MARK[i];
    table.mark[3] = '1';
    music = 0;
    song_of_the_game = MUSIC[music];
    for (int i = 0; i < PLACES; i++) {
        Place *place = &table.places[i];
        for (int j = 0; j < NAME_LENGTH; j++) place->name[j] = ' ';
        place->name[NAME_LENGTH] = 0;
        place->score = place->hours = place->minutes = place->seconds = 0;
    }
}

static void save_scores(void) /* [0dbb] */
{
    table.sum = sum_of(&table);
    battery_write(&table, sizeof table);
}

int32_t best_score(void)
{
    return table.places[0].score;
}

void start_watch(void)
{
    started = now_in_milliseconds();
}

static void read_watch(uint32_t since) /* [01b2] */
{
    uint32_t left = now_in_milliseconds() - since;
    hours = minutes = seconds = 0;
    for (; left >= 3600000; left -= 3600000) hours++;
    for (; left >= 60000; left -= 60000) minutes++;
    for (; left >= 1000; left -= 1000) seconds++;
}

static char *time(char *to, uint16_t h, uint16_t m, uint16_t s) /* [0263] */
{
    if (h) to = copy(number(to, h, 1), " H ");
    if (h || m) return copy(number(copy(number(to, m, 1), s < 10 ? ":0" : ":"), s, 1), " MIN");
    return copy(number(to, s, 1), " SEC");
}

static void take_place(void) /* [0dff] */
{
    int i = PLACES;
    while (i > 0 && game.score >= table.places[i - 1].score) i--;
    rank = i < PLACES ? i + 1 : 0;
    if (!rank) return;
    for (int j = PLACES - 1; j > i; j--) table.places[j] = table.places[j - 1];
    Place *place = &table.places[i];
    for (int j = 0; j < NAME_LENGTH; j++) place->name[j] = ' ';
    place->score = game.score;
    place->hours = hours;
    place->minutes = minutes;
    place->seconds = seconds;
}

void show_result(void) /* [0c2c] */
{
    char text[60];
    read_watch(started);
    take_place();
    empty_keyboard();
    view_over();
    open_page();
    copy(copy(text, "YOU LASTED "), "");
    time(text + length_of(text), hours, minutes, seconds);
    print_centred(6, TILE_WHITE, text);
    print_centred(8, TILE_WHITE, "AND IN THAT TIME SCORED");
    copy(number(text, game.score, 1), " POINTS !");
    print_centred(11, TILE_GOLD, text);
    if (rank == 1) {
        copy(text, "AND THAT IS A HIGHSCORE !");
        play_song(SONG_BEST);
    } else if (rank) copy(number(copy(text, "THIS RANKS NO "), rank, 1), " OVERALL !");
    else copy(text, "SADLY, THAT IS NOT ENOUGH");
    print_centred(15, TILE_WHITE, text);
    if (!rank) print_centred(16, TILE_WHITE, "FOR THE LIST !");
    /* what the original says to those who have had enough */
    if (game.lives) print_centred(20, TILE_WHITE, "SUIT YOURSELF, YOU A**HOLE !");
    fade_in();
    wait_or_key(rank ? 3500 : 5000);
}

/* A line of the list: the place, the name, the points and the time */
static void show_place(int i, int cursor)
{
    char text[60];
    const Place *place = &table.places[i];
    char *to = copy(number(text, i + 1, 1), " ");
    to = copy(copy(to, place->name), " ");
    if (cursor >= 0) text[2 + cursor] = '_';
    to = copy(number(to, place->score, 6), " ");
    number(to, place->hours * 60 + place->minutes, 3);
    to = copy(to + 3, place->seconds < 10 ? ":0" : ":");
    number(to, place->seconds, 1);
    print(7 + 2 * i, i == rank - 1 ? TILE_GOLD : TILE_WHITE, text);
}

/* Up and down go through the letters, left and right through the name, and START is the Enter key. */
static void enter_name(void) /* [0ef8] */
{
    static const char LETTERS_IN_ORDER[] = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-*!?'&";
    const int count = sizeof LETTERS_IN_ORDER - 1;
    Place *place = &table.places[rank - 1];
    int at = 0;
    uint32_t held_since = now;

    empty_keyboard();
    for (int blink = 0;; blink++) {
        int key = next_key();
        if (key == KEY_PAUSE) break;
        int turn = key == KEY_UP ? 1 : key == KEY_DOWN ? -1 : 0;
        if (key || !(pad & (PAD_UP | PAD_DOWN))) held_since = now;
        else if (now - held_since > 400000) {
            held_since += 70000;
            turn = pad & PAD_UP ? 1 : -1;
        }
        if (turn) {
            int letter = 0;
            while (LETTERS_IN_ORDER[letter] != place->name[at]) letter++;
            letter += turn;
            if (letter < 0) letter = count - 1;
            if (letter == count) letter = 0;
            place->name[at] = LETTERS_IN_ORDER[letter];
        }
        if ((key == KEY_RIGHT || key == KEY_TURN_LEFT || key == KEY_TURN_RIGHT) && at < NAME_LENGTH - 1) at++;
        if (key == KEY_BACKSPACE) place->name[at] = ' ';
        if ((key == KEY_LEFT || key == KEY_BACKSPACE) && at > 0) at--;
        if (key || turn) {
            blink = 0;
            play_sound(SOUND_MOVE);
        }
        show_place(rank - 1, blink & 16 ? at : -1);
        next_frame();
    }
    show_place(rank - 1, -1);
    play_sound(SOUND_START);
    save_scores();
}

static int show_list(void)
{
    open_page();
    print_centred(3, TILE_GOLD, "THE BEST APPLE EATERS");
    print_centred(4, TILE_GOLD, "---------------------");
    for (int i = 0; i < PLACES; i++) show_place(i, -1);
    if (!rank) {
        fade_in();
        return wait_or_key(8000);
    }
    print_centred(24, TILE_WHITE, "PAD: LETTERS   START: DONE");
    fade_in();
    enter_name();
    clear_line(24);
    rank = 0;
    return wait_or_key(5000);
}

void show_best(void) /* [0abe] */
{
    if (show_list() == KEY_PAUSE) empty_keyboard();
}

/* --- The music for the game --- */

#define MUSIC_ROW 7

static void show_choice(bool on)
{
    static const char *const NAMES[KINDS_OF_MUSIC][2] = {
        {"MOUNTAIN KING", "EDVARD GRIEG, 1875"},
        {"LITTLE FUGUE", "J. S. BACH, ABOUT 1705"},
        {"SLITHER", "THE TUNE OF THIS VERSION"},
        {"OFF", "ONLY THE APPLES CRUNCH"},
    };
    for (int i = 0; i < KINDS_OF_MUSIC; i++) {
        bool chosen = i == music;
        write_text(INSIDE + 2, MUSIC_ROW + 4 * i, TILE_WHITE, chosen && on ? ">" : " ");
        write_text(INSIDE + 5, MUSIC_ROW + 4 * i, chosen ? TILE_GOLD : TILE_WHITE, NAMES[i][0]);
        write_text(INSIDE + 5, MUSIC_ROW + 4 * i + 1, TILE_WHITE, NAMES[i][1]);
    }
}

static void choose_music(void)
{
    uint8_t before = music;
    open_page();
    print_centred(4, TILE_GOLD, "MUSIC");
    print_centred(24, TILE_WHITE, "PAD: CHOOSE   START: PLAY");
    show_choice(true);
    dress_music(0);
    hurry_music(1, false);
    play_song(song_of_the_game);
    fade_in();
    empty_keyboard();
    for (int blink = 0;; blink++) {
        int key = next_key();
        if (key == KEY_PAUSE) break;
        int chosen = music + (key == KEY_DOWN) - (key == KEY_UP);
        if (chosen != music && chosen >= 0 && chosen < KINDS_OF_MUSIC) {
            music = chosen;
            song_of_the_game = MUSIC[music];
            play_song(song_of_the_game);
            play_sound(SOUND_MOVE);
            blink = 0;
        }
        show_choice(!(blink & 16));
        next_frame();
    }
    if (music == before) return;
    table.mark[3] = '1' + music;
    save_scores();
}

/* --- What the console does while nobody plays --- */

/* A game that was played on the original. The rules are the same, so the same keys lead to the same end. */
static int show_demo(void)
{
    fade_out();
    writer_count = 0;
    sky = 0;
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
    static bool seen;
    rank = 0;
    play_song(SONG_TITLE);
    for (;;) {
        if (show_title(!seen) == KEY_PAUSE) break;
        seen = true;
        if (show_instructions() == KEY_PAUSE) break;
        if (show_demo() == KEY_PAUSE) break;
        if (show_list() == KEY_PAUSE) break;
    }
    seen = true;
    play_song(SONG_NONE);
    play_sound(SOUND_START);
    /* a flash, and into the dark */
    for (dimmed = -3; dimmed < 7; dimmed++) {
        show_picture();
        show_picture();
    }
    writer_count = 0;
    choose_music();
    play_song(SONG_NONE);
    play_sound(SOUND_START);
    fade_out();
    sky = 0;
}
