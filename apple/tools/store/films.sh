#!/bin/zsh
# Makes the films for the App Store with the game itself, into fastlane/previews: tools/store/films.sh [devices] [languages]
# Without anything it makes all of them but those for vision, which takes about fifteen minutes. Otherwise: tools/store/films.sh iphone,mac de-DE
# What is in them is in films.js, and their words are in words.json. It needs ffmpeg.
# For vision it needs the pictures of vision.sh in build/frames, so that has to be asked for.
set -e
cd ${0:A:h}/../..
export FRAMES=${FRAMES:-build/frames}
jobs=$(mktemp)
node tools/store/films.js ${TO:-fastlane/previews} ${1:-iphone,ipad,mac,tv} ${2:-all} > $jobs
tools/store/paint.sh $jobs
