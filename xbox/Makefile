# Snake-Byte for the Xbox, built with XODK (https://github.com/kooscode/xodk). Say where it is:
#
#   make iso XODK=/path/to/xodk          the disc, build/Snake-Byte/Snake-Byte.iso
#   make test-iso XODK=/path/to/xodk     the same with recordings of the original on it, which it plays at the start.
#                                        PLAY="1 12" plays these mazes again as a game, and PLAY="only 12" nothing else

XODK_TITLE := Snake-Byte
XODK_TITLE_ID := SB-001
XODK_SOURCES := src/main.cpp src/machine.cpp src/view.cpp src/render.cpp src/mazes3d.cpp src/pictures.cpp src/sound.cpp src/scores.cpp \
	../megadrive/src/rules.c ../megadrive/src/mazes.c

XODK_DISC_FILES := sounds

# The sounds are made when there are none yet, or old ones.
SOUND_TOOLS := $(wildcard tools/*.js) ../megadrive/tools/score.js
SOUNDS := $(shell for tool in $(SOUND_TOOLS); do [ sounds/effects.pcm -nt $$tool ] || { node tools/sounds.js sounds >&2 || echo failed; break; }; done)
ifneq ($(SOUNDS),)
$(error The sounds could not be made, and the game would be silent without them. That needs Node.js)
endif

-include local.mk
include $(XODK)/xodk.mk

# The recordings take the place of the title until all of them are played.
.PHONY: test-iso
test-iso:
	node test/disc.js $(PLAY)
	$(MAKE) iso XODK=$(XODK) BUILD=$(CURDIR)/build/test XODK_DISC_FILES="sounds test/recordings"
