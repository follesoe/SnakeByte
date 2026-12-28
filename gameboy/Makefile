# Snake-Byte for the Game Boy.
#
#   make        builds SnakeByte.gb (needs SDCC and RGBDS: brew install sdcc rgbds)
#   make data   takes the mazes out of the original program again, and draws the artwork and writes the music (needs node)
#   make test   plays the rules side by side with the original (needs node and any C compiler)
#   make console CORE=...   plays all mazes on the ROM, in an emulator core for libretro (needs node and python3)

ROM := SnakeByte.gb
# Where the variables are, for the tests on the console, and which sources the cartridge is made from
SYMBOLS := SnakeByte.sym
BUILD := build
# video.o is first, because it says in which order the rest is put into memory
OBJECTS := $(addprefix $(BUILD)/,video_s.rel main.rel rules.rel view.rel panel.rel screens.rel video.rel sound.rel tune.rel machine.rel mazes.rel art.rel demo.rel colour.rel rooms.rel notes.rel ending.rel pictures.rel colours.rel super.rel)
# 158 is about sums like 139 + 10, which SDCC believes to be too large for 8 bits
CFLAGS := -msm83 --std-c11 --opt-code-speed --max-allocs-per-node 20000 --Werror --disable-warning 158
LDFLAGS := -msm83 --no-std-crt0 --code-loc 0x150 --data-loc 0xC300 -Wl-b_ROOMS=0x24000 -Wl-b_NOTES=0x34000 -Wl-b_PICTURES=0x44000 -Wl-b_COLOURS=0x54000 -Wl-b_SUPER=0x64000

all: $(ROM) $(SYMBOLS)

$(ROM): $(BUILD)/snake.ihx
	makebin -Z -yo 8 $< $(BUILD)/snake.raw
	rgbfix --validate -Wno-overwrite --pad-value 0xFF --color-compatible --sgb-compatible --old-licensee 0x33 --title SNAKE-BYTE --mbc-type MBC1+RAM+BATTERY --ram-size 2 --non-japanese $(BUILD)/snake.raw
	cp $(BUILD)/snake.raw $@

SUM := cat $(sort $(wildcard src/*.[chs])) | shasum -a 256 | cut -c 1-16
$(SYMBOLS): $(ROM)
	@{ echo "; sources $$($(SUM))"; awk '$$1 ~ /^0000[CD]/ && $$2 ~ /^_[a-z]/ || $$2 ~ /^[ls]__INITIALIZED$$/ { sub(/^_/, "", $$2); print "00:" substr($$1, 5) " " $$2 }' $(BUILD)/snake.map | sort -u; } > $@

$(BUILD)/snake.ihx: $(OBJECTS)
	sdcc $(LDFLAGS) -o $@ $(OBJECTS)

$(BUILD)/video_s.rel: src/video.s | $(BUILD)
	sdasgb -o $@ $<

$(BUILD)/rooms.rel: src/rooms.c src/art.h | $(BUILD)
	sdcc $(CFLAGS) --constseg ROOMS -c -o $@ $<

$(BUILD)/notes.rel: src/notes.c src/tune.h | $(BUILD)
	sdcc $(CFLAGS) --constseg NOTES -c -o $@ $<

$(BUILD)/ending.rel: src/ending.c src/art.h | $(BUILD)
	sdcc $(CFLAGS) --constseg NOTES -c -o $@ $<

$(BUILD)/pictures.rel: src/pictures.c src/art.h | $(BUILD)
	sdcc $(CFLAGS) --constseg PICTURES -c -o $@ $<

$(BUILD)/colours.rel: src/colours.c src/art.h | $(BUILD)
	sdcc $(CFLAGS) --constseg COLOURS -c -o $@ $<

$(BUILD)/super.rel: src/super.c src/art.h | $(BUILD)
	sdcc $(CFLAGS) --constseg SUPER -c -o $@ $<

$(BUILD)/%.rel: src/%.c $(wildcard src/*.h) | $(BUILD)
	sdcc $(CFLAGS) -c -o $@ $<

$(BUILD):
	mkdir -p $@

data:
	node ../megadrive/tools/extract.js src
	node tools/draw-art.js
	node tools/compose.js
	node ../megadrive/tools/record-demo.js src 20

# Four parts at a time, because each of them only uses one processor
PARTS := 1 2 3 4
RULES := $(addprefix rules-,$(PARTS))
test:
	@$(MAKE) --no-print-directory -j4 $(RULES)

$(RULES): rules-%:
	@VERSION=. PART=$*/4 node --test --test-reporter=dot ../megadrive/test/rules.test.js

# Tests the cartridge as it is, and needs no compiler. Six consoles at a time. MODELS=color is only for one of them. What a
# core has to say about itself goes to build/
MODELS := gameboy color super
MAZES := $(foreach model,$(MODELS),$(addprefix maze-$(model)-,$(shell seq 30)))
SCREENS := $(addprefix screens-,$(MODELS))
console: | $(BUILD)
	@test -f "$(CORE)" || { echo "Which emulator? make console CORE=path/to/sameboy_libretro.dylib"; exit 1; }
	@grep -q "$$($(SUM))" $(SYMBOLS) || { echo "$(ROM) is older than its sources. Run make first"; exit 1; }
	@$(MAKE) --no-print-directory -k -j6 $(MAZES) $(SCREENS)

$(MAZES): maze-%:
	@python3 test/play_in_console.py "$(CORE)" $(subst -, ,$*) 2> $(BUILD)/$@.log || { tail -n 5 $(BUILD)/$@.log; false; }

$(SCREENS): screens-%:
	@python3 test/screens_in_console.py "$(CORE)" $* 2> $(BUILD)/$@.log || { tail -n 5 $(BUILD)/$@.log; false; }

clean:
	rm -rf $(BUILD)

.PHONY: all data test console clean $(RULES) $(MAZES) $(SCREENS)
