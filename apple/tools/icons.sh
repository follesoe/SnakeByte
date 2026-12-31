#!/bin/sh
# Paints the icons of the app, and the picture above them on Apple TV, with the game itself. Needs a Mac with Xcode.
# How they look is in SnakeByte/Play/Icons.swift.
set -e
cd "$(dirname "$0")/.."
build="${1:-$(mktemp -d)}"
xcodebuild -project SnakeByte.xcodeproj -scheme SnakeByte -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$build" CODE_SIGNING_ALLOWED=NO -quiet build
"$build/Build/Products/Debug/Snake Summit.app/Contents/MacOS/Snake Summit" -ApplePersistenceIgnoreState YES -silent YES -icons "$PWD/SnakeByte"
