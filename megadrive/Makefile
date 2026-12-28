# Snake-Byte for the SEGA Mega Drive.
#
#   make        builds SnakeByte.bin (needs node and m68k-elf-gcc: brew install m68k-elf-gcc)
#   make data   takes the mazes out of the original program again, and draws the artwork, writes the music and records
#               the demo
#   make test   plays the rules side by side with the original (needs node and any C compiler)
#   make console CORE=...   plays all mazes on the ROM, in an emulator core for libretro (needs python3)

CROSS ?= m68k-elf-
CC := $(CROSS)gcc
OBJCOPY := $(CROSS)objcopy

ROM := SnakeByte.bin
# Where the variables are, for the tests on the console, and which sources the cartridge is made from
SYMBOLS := SnakeByte.sym
BUILD := build
OBJECTS := $(addprefix $(BUILD)/,boot.o main.o rules.o view.o panel.o screens.o video.o sound.o music.o chip.o tune.o machine.o mazes.o art.o demo.o)
CFLAGS := -m68000 -O2 -std=c11 -ffreestanding -fomit-frame-pointer -Wall -Wextra -Werror -MMD
LDFLAGS := -m68000 -nostdlib -T src/cartridge.ld -Wl,--no-warn-rwx-segments

all: $(ROM) $(SYMBOLS)

$(ROM): $(BUILD)/snake.elf tools/finish-rom.js
	$(OBJCOPY) -O binary $< $(BUILD)/snake.raw
	node tools/finish-rom.js $(BUILD)/snake.raw $@

SUM := cat $(sort $(wildcard src/*.[chs] src/*.ld)) | shasum -a 256 | cut -c 1-16
$(SYMBOLS): $(ROM)
	@{ echo "; sources $$($(SUM))"; $(CROSS)nm $(BUILD)/snake.elf | awk '/^00ff/ { print toupper(substr($$1, 3)) " " $$3 }'; } > $@

$(BUILD)/snake.elf: $(OBJECTS) src/cartridge.ld
	$(CC) $(LDFLAGS) -Wl,-Map=$(BUILD)/snake.map -o $@ $(OBJECTS) -lgcc

$(BUILD)/%.o: src/%.c | $(BUILD)
	$(CC) $(CFLAGS) -c -o $@ $<

$(BUILD)/%.o: src/%.s | $(BUILD)
	$(CC) -m68000 -c -o $@ $<

$(BUILD):
	mkdir -p $@

data:
	node tools/extract.js
	node tools/draw-art.js
	node tools/compose.js
	node tools/record-demo.js src 10

# Four parts at a time, because each of them only uses one processor
PARTS := 1 2 3 4
RULES := $(addprefix rules-,$(PARTS))
test:
	@$(MAKE) --no-print-directory -j4 $(RULES)

$(RULES): rules-%:
	@PART=$*/4 node --test --test-reporter=dot test/rules.test.js

# Tests the cartridge as it is, and needs no compiler. Six consoles at a time. What a core has to say about itself goes to
# build/
MAZES := $(addprefix pal-,$(shell seq 30)) $(addprefix ntsc-,$(shell seq 30))
console: | $(BUILD)
	@test -f "$(CORE)" || { echo "Which emulator? make console CORE=path/to/genesis_plus_gx_libretro.dylib"; exit 1; }
	@grep -q "$$($(SUM))" $(SYMBOLS) || { echo "$(ROM) is older than its sources. Run make first"; exit 1; }
	@$(MAKE) --no-print-directory -k -j6 $(MAZES) screens-pal screens-ntsc

$(MAZES):
	@python3 test/play_in_console.py "$(CORE)" $(subst -, ,$@) 2> $(BUILD)/$@.log || { tail -5 $(BUILD)/$@.log; exit 1; }

screens-pal screens-ntsc: screens-%:
	@python3 test/screens_in_console.py "$(CORE)" $* 2> $(BUILD)/$@.log || { tail -5 $(BUILD)/$@.log; exit 1; }

clean:
	rm -rf $(BUILD)

.PHONY: all data test console screens-pal screens-ntsc clean $(RULES) $(MAZES)
-include $(OBJECTS:.o=.d)
