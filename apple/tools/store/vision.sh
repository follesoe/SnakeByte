#!/bin/zsh
# Photos of the game on the simulated Vision Pro: tools/store/vision.sh pictures|films [language ...]
# The painter cannot do them, because the room around the game belongs to the system. They go into build/photos and build/frames, one
# folder for each language of the game, such as de or pt-BR. After that, pictures.sh vision or films.sh vision puts the words on them.
# For the film it takes every picture on its own, about 800 for each language. That is about seven minutes and one gigabyte.
set -e
cd ${0:A:h}/../..
what=${1:-pictures}; (( $# )) && shift
case $what in
    pictures) folder=${PHOTOS:-build/photos} type=png ;;
    films) folder=${FRAMES:-build/frames} type=jpeg ;;
    *) echo "pictures or films?"; exit 1 ;;
esac
app=no.follesoe.snakesummit build=${BUILD:-build}/vision
mkdir -p $folder
folder=${folder:A}
device=${DEVICE:-$(xcrun simctl list devices available | sed -n 's/.*Apple Vision Pro.*(\([0-9A-F-]*\)) .*/\1/p' | head -1)}
[[ -n $device ]] || { echo "No Vision Pro among the simulators"; exit 1; }

xcodebuild build -project SnakeByte.xcodeproj -scheme SnakeByte -destination 'generic/platform=visionOS Simulator' \
    -derivedDataPath $build CODE_SIGNING_ALLOWED=NO -quiet
# one that was off is off again afterwards
if ! xcrun simctl list devices | grep $device | grep -q Booted; then
    xcrun simctl boot $device
    trap "xcrun simctl shutdown $device" EXIT
fi
xcrun simctl bootstatus $device -b > /dev/null
xcrun simctl install $device "$build/Build/Products/Debug-xrsimulator/Snake Summit.app"
ready=$(xcrun simctl get_app_container $device $app data)/tmp/ready

# The game puts a file there when it stands still, and goes on when that is gone.
photo() {
    for wait in {1..3000}; do [[ -e $ready ]] && break; sleep 0.02; done
    [[ -e $ready ]] || { echo "The game did not get to $1"; exit 1; }
    xcrun simctl io $device screenshot --type=$type $1 > /dev/null 2>&1
    rm $ready
}

moments=$(node tools/store/$what.js moments)
for language in $(node tools/store/pictures.js languages); do
    (( $# == 0 || ${@[(Ie)$language]} )) || continue
    mkdir -p $folder/$language
    rm -f $ready
    xcrun simctl launch --terminate-running-process $device $app -moments $moments -silent YES -AppleLanguages "($language)" > /dev/null
    i=0
    for moment in ${(s:,:)moments}; do
        i=$((i + 1)) parts=(${(s:/:)moment})
        if [[ $what == pictures ]]; then
            photo $folder/$language/$i.png
        else
            mkdir -p $folder/$language/$i
            for j in {1..$parts[4]}; do photo $folder/$language/$i/$j.jpg; done
        fi
    done
    echo $language
done
xcrun simctl terminate $device $app
