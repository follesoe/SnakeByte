#!/bin/sh
# Lets the game paint the pictures for Game Center: trophies.sh <Snake Summit.app>
#
# The app has to be a debug build for the Mac without a signature, see "Pictures" in the readme. Needs ImageMagick.
set -e
app="$1/Contents/MacOS/Snake Summit" here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)

paint() {
    name=$1 seconds=$2 size=$3
    shift 3
    "$app" -ApplePersistenceIgnoreState YES -silent YES -drawer paint- -bare YES -picture "$work/$name.png" -after "$seconds" -size "$size" "$@" 2>/dev/null
    magick "$work/$name.png" -alpha off -colorspace sRGB -density 72 -units PixelsPerInch -quality 90 "$here/SnakeByte.gamekit/images/$name.jpg"
    rm "$work/$name.png"
    echo "$name"
}
maze() {
    paint "$1" "$2" 512x512 -camera "$3" -recording "$here/SnakeByteKit/Tests/SnakeByteKitTests/Recordings/maze-$4.txt"
}

maze gate 22 close 01
maze part2 12 behind 07
maze part3 6 behind 13
maze part4 14 behind 20
maze part5 16 behind 25
paint roof 13 512x512 -page roof
paint stage2 9 512x512 -page roof
maze stage3 9 close 13
maze stage4 9 close 25
maze best 10 close 19
maze week 9 behind 28
paint climb 13 1920x1080 -page roof
rmdir "$work"
