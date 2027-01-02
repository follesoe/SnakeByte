#!/bin/zsh
# Paints the pictures for the App Store with the game itself, into fastlane/screenshots: tools/store/pictures.sh [devices] [languages] [pictures]
# Without anything it paints all of them, which takes about three minutes. Otherwise: tools/store/pictures.sh iphone,mac de-DE tail,gate
# What is on them is in pictures.js, and their words are in words.json.
# For vision it needs the photos of vision.sh in build/photos.
set -e
cd ${0:A:h}/../..
export PHOTOS=${PHOTOS:-build/photos}
jobs=$(mktemp)
node tools/store/pictures.js ${TO:-fastlane/screenshots} ${1:-all} ${2:-all} ${3:-all} > $jobs
tools/store/paint.sh $jobs
