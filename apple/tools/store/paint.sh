#!/bin/zsh
# Has the painter in the app (SnakeByte/Play/Poster.swift) do these jobs: tools/store/paint.sh JOBS.json
# pictures.sh and films.sh write them.
set -e
cd ${0:A:h}/../..
jobs=${1:?Which jobs?} build=${BUILD:-build}/painter work=$(mktemp -d)
xcodebuild build -project SnakeByte.xcodeproj -scheme SnakeByte -destination 'platform=macOS,arch=arm64' -derivedDataPath $build \
    CODE_SIGNING_ALLOWED=NO SWIFT_OPTIMIZATION_LEVEL=-O -quiet
# what was there before could be taken for a new one; then three at the same time, each with every third job
node -e '
  const fs = require("fs"), [jobs, folder] = process.argv.slice(1), all = JSON.parse(fs.readFileSync(jobs))
  for (const { file } of all) fs.rmSync(file, { force: true })
  for (const i of [0, 1, 2]) fs.writeFileSync(`${folder}/${i}.json`, JSON.stringify(all.filter((_, at) => at % 3 === i)))' $jobs $work
painters=()
for i in 0 1 2; do
    "$build/Build/Products/Debug/Snake Summit.app/Contents/MacOS/Snake Summit" -ApplePersistenceIgnoreState YES -silent YES -drawer store- \
        -posters $work/$i.json > $work/$i.log 2>&1 &
    painters+=($!)
done
for painter in $painters; do wait $painter || true; done
# one that is missing here would be missing in the store
node -e '
  const fs = require("fs"), all = JSON.parse(fs.readFileSync(process.argv[1])), missing = all.filter(({ file }) => !fs.existsSync(file))
  if (missing.length) { console.error("Not painted:\n" + missing.map(({ file }) => file).join("\n")); process.exit(1) }
  console.log(`${all.length} painted`)' $jobs || { cat $work/*.log | tail -20; exit 1; }
