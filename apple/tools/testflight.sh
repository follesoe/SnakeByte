#!/bin/zsh
# testflight.sh [ios] [tvos] [macos] [visionos]: signs the archives of tools/archive.sh for the App Store and sends them to App Store
# Connect, where they turn up in TestFlight. Without a name it is all of them. Nothing goes to the review, and nobody gets the game
# before they are invited there.
#
# It takes the archives with the number of commits. NUMBER=57 tools/testflight.sh takes others. TRY=YES only signs them, and leaves
# them in build/signed.
#
# Xcode has to be signed in to the team (Settings > Apple Accounts). The certificate is one that Apple keeps, so none is needed here.
set -e
cd ${0:A:h:h}
typeset -A places=(ios iOS tvos tvOS macos macOS visionos visionOS)
wanted=($@)
(( $# )) || wanted=(ios tvos macos visionos)
: ${NUMBER:=$(git rev-list --count HEAD)}
team=$(sed -nE 's/^ *DEVELOPMENT_TEAM *= *([A-Z0-9]+).*/\1/p' Team.xcconfig 2> /dev/null) || true
[[ -n $team ]] || { echo "Write the team into Team.xcconfig first, see the readme."; exit 1 }
for name in $wanted; do
  [[ -n ${places[$name]} ]] || { echo "There is no $name, only ios, tvos, macos and visionos."; exit 1 }
  [[ -d "build/archives/Snake Summit $NUMBER ${places[$name]}.xcarchive" ]] || { echo "There is no build $NUMBER for ${places[$name]}. Run tools/archive.sh $name first."; exit 1 }
done
[[ $TRY == YES ]] && where=export || where=upload
mkdir -p build/signed
cat > build/signed/options.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$where</string>
  <key>teamID</key><string>$team</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
</dict></plist>
PLIST
for name in $wanted; do
  log=build/signed/$name.log
  xcodebuild -exportArchive -archivePath "build/archives/Snake Summit $NUMBER ${places[$name]}.xcarchive" -exportOptionsPlist build/signed/options.plist \
    -exportPath build/signed/$name -allowProvisioningUpdates > $log 2>&1 || { grep -E 'error:' $log | sort -u; echo "${places[$name]} did not work, see apple/$log"; exit 1 }
  [[ $where == upload ]] && echo "${places[$name]} $NUMBER is at App Store Connect." || echo "${places[$name]} $NUMBER is in build/signed/$name."
done
