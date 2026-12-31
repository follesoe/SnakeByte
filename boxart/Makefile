# The boxes and the labels: "make" paints and lays out everything, "make layout" only lays it out,
# and "make xbox" only what is for the Xbox.
#
# Needs a C compiler, rsvg-convert, ghostscript, and python3 with pillow, numpy, segno and uharfbuzz. The letters come from fonts
# that every Mac has. Painting takes about ten minutes.

PAINTINGS = build/tower.ppm build/tower-wide.ppm build/maze.ppm build/maze-wide.ppm build/roof.ppm build/coil.ppm

all: layout

layout: $(PAINTINGS)
	python3 tools/layout.py build .
	python3 tools/together.py . ../docs/images

xbox: build/roof.ppm build/coil.ppm
	python3 tools/layout.py build . xbox
	python3 tools/together.py . ../docs/images

build/paint: tools/paint.c
	@mkdir -p build
	$(CC) -O3 -ffast-math -Wall -Wextra -o $@ $< -lm -lpthread

build/tower.ppm: build/paint
	build/paint tower 1598 1969 2 $@
build/tower-wide.ppm: build/paint
	build/paint tower-wide 1128 1000 2 $@
build/maze.ppm: build/paint
	build/paint maze 1677 1921 2 $@ build/maze.pgm
build/maze-wide.ppm: build/paint
	build/paint maze-wide 1430 960 2 $@ build/maze-wide.pgm
build/roof.ppm: build/paint
	build/paint roof 1600 2024 2 $@
build/coil.ppm: build/paint
	build/paint coil 1500 1500 2 $@ build/coil.pgm

.PHONY: all layout xbox
