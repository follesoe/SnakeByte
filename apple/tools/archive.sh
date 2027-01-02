#!/bin/zsh
# archive.sh [ios] [tvos] [macos] [visionos]: builds the app as it goes to the App Store, with the shop and with Game Center and
# iCloud, and puts the archives into build/archives. Without a name it is all of them. This script sends nothing, tools/testflight.sh does.
#
# Apple wants a higher build number for every version that is sent. It is the number of commits, so it also says which one the
# app was built from, and everything has to be committed first. NUMBER=57 tools/archive.sh takes another one.
#
# The team comes from Team.xcconfig, see the readme. To try it without one: UNSIGNED=YES tools/archive.sh
set -e
cd ${0:A:h:h}
typeset -A places=(ios iOS tvos tvOS macos macOS visionos visionOS)
wanted=($@)
(( $# )) || wanted=(ios tvos macos visionos)
for name in $wanted; do
  [[ -n ${places[$name]} ]] || { echo "There is no $name, only ios, tvos, macos and visionos."; exit 1 }
done
if [[ -z $NUMBER ]]; then
  [[ -z $(git status --porcelain -- .) ]] || { echo "Commit the changes in apple/ first, or the number would not say what is in the app."; exit 1 }
  NUMBER=$(git rev-list --count HEAD)
fi
settings=(CURRENT_PROJECT_VERSION=$NUMBER SNAKEBYTE_SHOP=YES)
if [[ $UNSIGNED == YES ]]; then
  # only a signed app may use Game Center and iCloud
  settings+=(CODE_SIGNING_ALLOWED=NO)
else
  [[ -f Team.xcconfig ]] || { echo "Write the team into Team.xcconfig first, see the readme."; exit 1 }
  # Xcode makes the profiles it needs at Apple, for the identifier and the team
  settings+=(SNAKEBYTE_ONLINE=YES -allowProvisioningUpdates)
fi
mkdir -p build/archives
for name in $wanted; do
  archive="build/archives/Snake Summit $NUMBER ${places[$name]}.xcarchive"
  log=build/archives/$name.log
  xcodebuild archive -project SnakeByte.xcodeproj -scheme SnakeByte -destination "generic/platform=${places[$name]}" -derivedDataPath build/archives/data-$name \
    -archivePath $archive $settings > $log 2>&1 || { grep -E 'error:' $log | sort -u; echo "${places[$name]} did not work, see apple/$log"; exit 1 }
  echo "$archive is ready, build $NUMBER."
done
