<div align="center">

# Snake Summit

**30 mazes up a mountain of blocks, on iPhone, iPad, Mac, Apple TV and Vision Pro.**

[How to play](#play) · [Two players](#two-players) · [Ten worlds](#ten-worlds) · [iPhone Duo](#on-iphone-duo) · [Build the app](#build-it) · [Game Center and iCloud](#game-center-and-icloud) · [App Store](#for-the-app-store)

</div>

This is one app for all five, written in Swift with RealityKit and SwiftUI. The mazes and the rules are those of [Snake-Byte](../README.md#five-ways-to-play-it) from 1983, only the way leads up a mountain here, and so the game has a name of its own. In the code it is still called SnakeByte, like the rest of the repository.

<img src="../docs/images/apple.jpg" width="100%" alt="Six pictures of the game: the title, with the mountain and the castle on its top, and mazes on a beach with palms, between rows of tulips, between streams of lava, in the snow, and at night with lights in the windows.">

It speaks English, German, French, Spanish, Portuguese as in Brazil, Italian and Norwegian, and follows the language of the device.

It runs on a Mac, an iPhone and an Apple TV, and is tested in the simulators of iPhone, iPhone Duo, iPad, Apple TV and Vision Pro. It has not been on a real Vision Pro yet.

## Play

Eat ten apples, and the gate in the north wall opens: its lamps turn green, and a carpet with arrows leads there. Every apple makes you longer, and if you take too long, three more appear. The way out leads up the stairs to the next maze. You have three lives, and get another one for every maze you finish. After maze 30 there is only the roof, and then it all begins again at the next stage, which is faster. There are four, and the signs only tell the stage from the second one on.

| | Steer | Choose | Pause |
|---|---|---|---|
| **iPhone and iPad** | Swipe. The finger can stay on the glass and go on to the next corner | Tap | The button in the corner |
| **Mac**, or any keyboard | <kbd>↑</kbd> <kbd>←</kbd> <kbd>↓</kbd> <kbd>→</kbd>, <kbd>W</kbd> <kbd>A</kbd> <kbd>S</kbd> <kbd>D</kbd>, or <kbd>I</kbd> <kbd>J</kbd> <kbd>K</kbd> <kbd>M</kbd> as in 1983 | <kbd>Return</kbd> | <kbd>Esc</kbd> or <kbd>P</kbd> |
| **Apple TV** | Press the ring of the remote. On the older remote, which has none, swipe | Click | Play/Pause or Back |
| **Vision Pro** | Pinch, and move the hand | Look and pinch | The button beside the numbers |
| **Game controller**, on all of them | Left stick, pad, shoulder buttons or triggers | A | Menu |

You see the whole maze at once, as from a tower. On a phone that is held upright, the camera looks at it from lower down, and above and below the maze there are gardens with a path, a pond and whatever grows in that world. When the snake climbs, the garden above becomes the next maze, and the maze behind it becomes a garden. On Vision Pro you walk around it yourself.

*How to play* in the main menu explains the game in a few words and pictures. It shows the controls that are in your hands: as soon as a game controller is connected, that is what it shows.

### Tight corners with a controller

On a keyboard three fingers wait on the arrows, but on a controller one thumb has to do it all. So there are more ways to turn, and all of them work at any time:

- **Roll the thumb** over the pad from one side to the next, without lifting it. Every side counts as soon as it is reached.
- **Shoulder buttons.** Left and right turn the snake to its own left and right, like <kbd>1</kbd> and <kbd>3</kbd> in 1983. Twice is all the way around.
- **Triggers** turn it all the way around at once, to the left or to the right.

### A little kinder than in 1983

A turn does not have to come at exactly the right moment, whatever you steer with:

- **Too late.** In front of a wall, or of itself, the snake stops for up to two cells' time. A turn that comes in that moment still counts, and without one it crashes.
- **Too early.** A turn that would lead straight into a wall waits for an opening, for up to three cells. Steer the other way, and it is forgotten.
- **Not quite straight.** On a phone or a tablet, a swipe counts after 8 points. As the snake can only turn to its sides, a slanting one means the turn.

The first three mazes are a little slower, at 75, 85 and 95 percent of the pace of the original, so that one can find the way around. From maze 4 on, and everywhere from the second stage on, the snake is as quick as in 1983.

When the snake is through the gate and on its way up the stairs, it gets a little quicker with every step, up to twice its pace.

The rest is as it was: the mazes, the apples and the points.

### Climbs that wait for you

A climb does not have to be done in one go. The game keeps it at the entrance of every maze, when you pause, and when you leave the app, also in the middle of a maze. The title then says *Continue maze 14*, and the snake stands exactly where you left it, until you steer. Up to three climbs can wait side by side, so a new game costs you nothing.

The eight best scores are kept with the name and the time.

With [iCloud](#game-center-and-icloud), all of this is the same on all your devices: begin on the iPhone and go on at the Mac. With Game Center there are two leaderboards, one for ever and one that begins again every Monday, nine achievements, and challenges among friends, which you start from the high scores on iPhone, iPad and Mac.

<img src="../docs/images/apple-screens.jpg" width="100%" alt="The title on an upright iPhone, a half-open iPhone Duo on a table with the maze on its upper half and the numbers on the lower one, an upright iPad, a green maze as a model of about a metre in a living room on Vision Pro, and an iPhone Duo held like a book.">

## Two players

Green plays against blue, on a Mac and on Apple TV, and on an iPhone or iPad as soon as two game controllers are connected. There are three ways to play it:

<img src="../docs/images/apple-two.jpg" width="100%" alt="Four pictures. A green and a blue snake in the same maze on a beach, with the numbers of both in the corners. A split screen with the same maze twice: the green snake still eats apples, while the gate is open for the blue one. A split screen where green is in a flower garden with 640 points, and blue goes up the stairs from a lake with 1680. And the end of such a game: blue wins, and is on the list of high scores.">

| | Same maze | Side by side | High score |
|---|---|---|---|
| **The maze** | Both snakes are in it, one from below and one from above, and they change places for the next one | Each has the same maze in a half of the screen, with the apples in the same places | Each has a half of the screen and climbs alone from maze 1, at their own pace |
| **To win** | Eat more of the ten apples than the other one. When both have as many, the next apple decides | Eat ten apples, and be the first one out through the gate | Have more points when both are out of lives |
| **A crash** | Into a wall, yourself or the other snake costs you an apple, and you come back through your door | You come back through your door, and that costs you time | Costs one of your three lives. Every maze you finish gives you another one |
| **It is over** | When one has won three mazes | When one has won three mazes | When both are out of lives. Whoever is out first can watch the other one |

*High score* is the game for one, twice at the same time, with the same rules and points. So it counts: whoever is good enough comes on the list of high scores, and can write a name there. It does not count for Game Center, which only knows one of you. On the roof above maze 30 you go on by steering, and the other one does not have to wait.

| | Green | Blue |
|---|---|---|
| **Mac** | Arrow keys | <kbd>W</kbd> <kbd>A</kbd> <kbd>S</kbd> <kbd>D</kbd> |
| **Mac with one controller** | Keyboard | Controller |
| **Apple TV with one controller** | Remote | Controller |
| **Two controllers**, on all but Vision Pro | The first one | The second one |

For the first two you choose the world where you begin, and the mazes go on from there. When a controller is gone, the game waits for it. The snakes are as quick as for one player, so also a little slower in the first three mazes, and turns are forgiven in the same way. A game for two is not kept for another day.

## Ten worlds

The mountain is built of blocks and stands in the sun, with ten worlds of three mazes each. The way up begins in a green meadow and goes past a tropical island, a flower garden, a desert, a lake with water lilies, a forest in autumn, a volcano, the snow and a cave of crystals, to a castle at night. Water and lava move, but only beside the maze: the snake never gets there. The walls stand out clearly from the floor everywhere, so that a maze is easy to read.

The signs with the numbers are built from the walls of the maze you are in, so they change with the mountain, from earth with grass and bamboo with flowers to ice with snow and purple stone at night. The head of the snake counts your lives, the time left for an apple is a ring of blocks around it, and a small mountain shows how far up you are.

Every world has its own music: an old piece that everybody knows, played as chip pop, on the square waves of an old console with the bass and drums of a dance floor. It begins gently, holds its breath, and then dances. On iPhone and iPad your own music goes on instead, if there is any, together with the effects, also when it begins or ends in the middle of a maze. *Music* on the title turns the music of the game off, and leaves the effects.

| Mazes | World | Music |
|---|---|---|
| 1–3 | Meadow | Edvard Grieg, *Morning Mood* |
| 4–6 | Tropical island | Georges Bizet, *Habanera* from *Carmen* |
| 7–9 | Flower garden | Pyotr Tchaikovsky, *Waltz of the Flowers* |
| 10–12 | Desert | Wolfgang Amadeus Mozart, *Rondo alla Turca* |
| 13–15 | Lily lake | Camille Saint-Saëns, *The Swan* |
| 16–18 | Autumn forest | Antonio Vivaldi, *Autumn* |
| 19–21 | Volcano | Edvard Grieg, *In the Hall of the Mountain King* |
| 22–24 | Snow and ice | Pyotr Tchaikovsky, *Dance of the Sugar Plum Fairy* |
| 25–27 | Crystal cave | Camille Saint-Saëns, *Aquarium* |
| 28–30 | Castle at night | Camille Saint-Saëns, *Danse macabre* |

The composers have been dead for more than a hundred years, and there are no recordings in the game: every tone is calculated by [a small program](tools/music), instruments, drums and effects alike. Effects with a pitch are heard in the key of the music.

## On iPhone Duo

The game fills both screens, and goes on where it was when you fold or unfold the phone. It pauses at that moment, so that the snake does not run into a wall while your hands are busy.

- **Open**, it has the large screen to itself, upright or sideways.
- **Half open**, nothing important lies in the fold. Stand it on a table, and the maze is on the upper half, with the numbers and the menus on a board on the lower one. Hold it like a book, and they are on the left and on the right. You can swipe on both halves.
- **Closed**, the numbers and the name keep clear of the camera in the corner.

It is only tested in the simulator so far.

## How it is made

There are two parts. [`SnakeByteKit`](SnakeByteKit) is a package without any graphics, and [`SnakeByte`](SnakeByte) is the app that shows it.

- **The rules** are written anew in Swift, from what the original program does. 43 recorded games of the original run through them in the tests, and every single pause has to come at the same time, with the same apples, points and lives.
- **The way of the snake** is worked out as on the Xbox: a key turns the nose in the very cell that it is in, and the body follows exactly. So a turn is seen as soon as the key is pressed.
- **On the remote of the Apple TV** only the ring steers. A thumb that presses it also slides over the pad, and in a recorded game more than a third of all turns were swipes that nobody meant. A thumb in a hurry goes on to the next side without letting go, and [`Thumb`](SnakeByteKit/Sources/SnakeByteKit/Thumb.swift) counts that as one more turn. Who swipes in a maze and has not pressed the ring yet is told to. In the menus, swipes work as everywhere on Apple TV.
- **The rules for a race** are in [`Arena`](SnakeByteKit/Sources/SnakeByteKit/Arena.swift) and [`Duel`](SnakeByteKit/Sources/SnakeByteKit/Duel.swift), beside those of the original and not in them. In the tests two players made of code play all 30 mazes against each other, both ways. Two who play for the high score have the rules of one player each.
- **No picture and no model in the game comes from a file.** The blocks, the water, the moon and the snake are worked out from numbers when the game starts, the next maze always while you play the one below it.
- **RealityKit** does the light: the moon or the sun with shadows, lamps that move, reflections of the sky, and the glow around everything that shines.
- **On Apple TV** the world is drawn with as many points as there is time for, and made as large as the television, while signs and menus stay as sharp as the screen. An Apple TV 4K of 2021 needs 60 ms to light all points of a 4K picture, and has 20. With 900 lines it is always in time. The Apple TV 4K of the fourth generation draws 1800 lines. All 2160 look possible there at first, but within a minute and a half every second picture came too late. [`Detail`](SnakeByteKit/Sources/SnakeByteKit/Detail.swift) chooses, and goes further down by itself where that is not enough.
- **On Vision Pro** the same maze is a model of about a metre that leans a little towards you, with the numbers above it. There is no camera that could climb there, so the tower comes down instead.

## Words and languages

All words are in one string catalogue, [`Localizable.xcstrings`](SnakeByte/Localizable.xcstrings), which Xcode opens as a table with a column for each language. The English text is the key, so the code reads like the game. Where a word means two things, such as *Open* for the gate and for the shop, it has a name of its own.

To add a language, choose the project in Xcode, then *Info* and the plus below *Localizations*, and fill in the new column. Game Center has its own texts in [`SnakeByte.gamekit`](SnakeByte.gamekit). To see the game in another language than that of the Mac, start it with `-AppleLanguages "(de)"`.

- **The letters** are the game's own, and are built of blocks. They have all that the Latin languages of Europe need: accents are put together with their letters, so nearly all of them are there without being drawn one by one. A text with any other sign, such as a name in Greek or Japanese, is shown in the letters of the system.
- **Long words get smaller letters.** German often needs a third more room than English. A sign takes as much as there is and makes its blocks smaller, if it can by whole pixels, so that they stay sharp.
- **The tests** go through all languages on six screens: every text is translated, the letters know every sign, nothing goes over an edge, and nothing gets too small.

## Build it

You need Xcode 27 and a device with system version 27, or its simulator. The sounds and the icons are in [Git LFS](https://git-lfs.com), so get them first with `git lfs pull`. Then open the project, choose a device and press Run:

```sh
open SnakeByte.xcodeproj
```

For a device of your own, choose your team under *Signing & Capabilities*, and change the bundle identifier to one of yours. Or write the team into a file `Team.xcconfig` beside the project, which Git ignores.

The tests of the rules take a few seconds:

```sh
cd SnakeByteKit
swift test
```

The tests of the menus, the controls, the layout, the purchase and the end of a game run in the app itself, on a simulator:

```sh
xcodebuild test -scheme SnakeByte -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

### Pictures

The debug build for the Mac paints pictures of the game without opening it, at twice the size. Build it without a signature, or the sandbox keeps it from writing them where you want:

```sh
xcodebuild -scheme SnakeByte -configuration Debug -destination platform=macOS -derivedDataPath build CODE_SIGNING_ALLOWED=NO
"build/Build/Products/Debug/Snake Summit.app/Contents/MacOS/Snake Summit" -silent YES -picture maze.png -size 1280x720 -after 8 \
  -recording SnakeByteKit/Tests/SnakeByteKitTests/Recordings/maze-19.txt
```

`-maze 13` starts in that maze, and `-page` shows `help`, with `-hands` and `controller`, `keys`, `finger`, `ring`, `pad` or `hand` for the controls on it, `privacy`, `pause`, `scores`, `result`, `name`, `roof`, `saved`, `climbs`, `goon`, `tower`, `ring`, which is the hint for those who swipe on Apple TV, or `gate`, where the way out is open from the start. `-duel together`, `-duel apart` or `-duel score` lets two players made of code play against each other, and `-page two` shows the menu for it, with `-pads 2` as if there were two controllers. For the high score, `-other 14` is the maze of the blue one, `-steered blue` leaves the green one to itself, and `-page won`, `names` or `list` shows how it ends. `-shop pretend` acts as if the shop were there, and `-bare YES` leaves out all signs. `-free 62,0,34,0` keeps the edges free as on an iPhone: the points at the top, the left, the bottom and the right.

`-posters JOBS.json` paints a whole list of them, with words above the game, and makes films, and `-moments` lets the game stand still in the simulator for a photo. Both are for the [App Store](#pictures-and-films).

### Speed and steering on a real device

Apple TV, iPhone and iPad draw the world with as many points as their chip has the time for, and the signs always with all of them. How fast each chip is, is in [`Drawing.swift`](SnakeByte/Play/Drawing.swift). Two Apple TVs and an iPhone 16 Pro are measured, and all others are an estimate, so the game also goes down by itself when its pictures come too late.

The simulator says nothing about how fast a device is, and its remote has no pad for a thumb. With `-meter YES`, a debug build on a real one plays by itself and says every two seconds how many pictures there were, and how late the worst of them was. Add `SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG` to a release build, so that it is as fast as the finished game. `-speed 2` draws as if the graphics chip were twice as fast as that of 2021:

```sh
xcrun devicectl device process launch --console --device "Living Room" -- no.follesoe.snakesummit -silent YES -meter YES -maze 25
```

Such a build also writes down what the remote says and what the game makes of it, and only there. This fetches it:

```sh
xcrun devicectl device copy from --device "Living Room" --domain-type appDataContainer --domain-identifier no.follesoe.snakesummit \
  --source Library/Caches/diary.txt --destination diary.txt
```

## Game Center and iCloud

The game is complete without them, and as it is here, it is built without them. Apple allows both only for a team with a paid membership. To switch them on, make a file `Team.xcconfig` beside the project:

```
DEVELOPMENT_TEAM = ABCDE12345
SNAKEBYTE_ONLINE = YES
```

- **iCloud** then needs nothing more. The climbs and the high scores go into its key-value storage. When two devices have both been used without a network, nothing is lost: every climb stands for itself, of the same climb the one that went further stays, and two lists of scores become one.
- **Game Center** has to know the leaderboards and achievements first. They are all described in [`SnakeByte.gamekit`](SnakeByte.gamekit), with texts and pictures. Make the app in App Store Connect, and then `bundle exec fastlane gamecenter` sends them, see [The page in the store](#the-page-in-the-store). The names in it begin with `no.follesoe.snakesummit.`, and the game uses the same ones in [`GameCenter.swift`](SnakeByte/Play/GameCenter.swift). A score that can't be sent, on a plane for example, waits on the device until Game Center has it.

[`tools/trophies.sh`](tools/trophies.sh) lets the game paint the pictures for Game Center.

## The purchase

Whoever builds the game from here has all 30 mazes. Only an app for the App Store has a shop, with this line in `Team.xcconfig`:

```
SNAKEBYTE_SHOP = YES
```

Mazes 1 to 6 are free then, and one purchase opens the other 24, for good and on all devices of the player. There are no ads and no subscription. The snake climbs up to maze 7, sees what comes next, and waits there. After the purchase it goes on from where it is, with its score and its lives, and whoever would rather think about it can save the climb for later.

- **To try it**, choose the scheme *SnakeByte with shop* in Xcode and press Run. It uses [`SnakeByte.storekit`](SnakeByteTests/SnakeByte.storekit), a shop that only exists on your Mac: nobody pays, and no account is needed. If no price shows up, choose that file under *Edit Scheme > Run > Options > StoreKit Configuration*. *Debug > StoreKit > Manage Transactions* takes a purchase back.
- **For the App Store**, make a non-consumable purchase in App Store Connect with the product ID `no.follesoe.snakesummit.tower`, and switch on Family Sharing. The price is set there, and the game shows it as the App Store writes it in each country.
- **When Apple has not answered yet**, nothing is closed, and the game only asks at the entrance of a maze. So nobody who has paid is stopped in the middle of one. Money that is given back closes the gate again, and a child can ask a parent.

All of it is in [`Shop.swift`](SnakeByte/Play/Shop.swift), and the tests go through it with real purchases in the test shop.

## Privacy and help

The game collects nothing about anybody. It says so itself, on the page *Privacy* behind *How to play*, and leads from there to [the privacy policy and help with the game](https://follesoe.github.io/SnakeByte/snake-summit/). Those pages are in [`web`](web), and go online together with the [page of the original](../README.md). On Apple TV, which has no browser, there is a code for the camera of a phone.

If you publish a version of your own, write pages of your own, and change the address in [`PrivacyView.swift`](SnakeByte/Views/PrivacyView.swift).

## For the App Store

This builds the app for iPhone and iPad, Apple TV, Mac and Vision Pro, with the shop, Game Center and iCloud:

```sh
tools/archive.sh
```

It needs a team in `Team.xcconfig`, and sends nothing: the archives are in `build/archives`. Every version that is sent needs a higher build number than the one before. It is the number of commits, so it also tells from which one the app was built, and everything has to be committed first. `UNSIGNED=YES tools/archive.sh ios` tries it without a team, and only for iPhone and iPad. Then:

```sh
tools/testflight.sh
```

signs the archives for the App Store and sends them to App Store Connect, where they turn up in TestFlight. Xcode has to be signed in to the team. Nobody gets the game before they are invited there, and nothing goes to the review. `TRY=YES tools/testflight.sh` only signs them, to look at in `build/signed`.

### Pictures and films

The game makes them itself, in eight languages: 464 pictures, a film for each device, and two wide pictures for the top of the page and for the search. They are not in the repository, because they can be made again at any time. This needs [Node](https://nodejs.org) and ffmpeg (`brew install ffmpeg`):

```sh
tools/store/vision.sh pictures   # photos of the simulated Vision Pro
tools/store/pictures.sh          # all pictures, in about three minutes
tools/store/films.sh             # the films for iPhone, iPad, Mac and Apple TV, in about twenty minutes
```

The film for Vision Pro takes much longer, because the simulator is photographed about 800 times for each language: `tools/store/vision.sh films`, and then `tools/store/films.sh vision`.

Only some of them: `tools/store/pictures.sh iphone,mac de-DE tail,gate`. What is on the pictures is in [`pictures.js`](tools/store/pictures.js), what happens in the films is in [`films.js`](tools/store/films.js), and the words on both are in [`words.json`](tools/store/words.json). All of them show one climb to the roof, which a player made of code always plays in the same way. The films have its sounds and the end of the music of the volcano, and change the scene with a bar.

### The page in the store

[fastlane](https://fastlane.tools) sends everything to App Store Connect. To set it up:

```sh
bundle config set --local path vendor/bundle && bundle install
cp fastlane/.env.example fastlane/.env
```

Write into `fastlane/.env` who signs in, and whom Apple may call about the review. That file stays out of the repository. Then:

```sh
bundle exec fastlane check        # looks through everything here, without signing in
bundle exec fastlane look         # shows what App Store Connect has, and changes nothing
bundle exec fastlane texts        # texts, categories, age rating, and what Apple needs for the review
bundle exec fastlane pictures
bundle exec fastlane films
bundle exec fastlane purchase     # the names and descriptions of the purchase
bundle exec fastlane gamecenter   # the leaderboards, the achievements and the challenge
bundle exec fastlane everything   # texts, pictures, films and the purchase, one after the other
```

`platform:ios`, `osx`, `appletvos` or `xros` takes only that one, and `platform:ios,osx` takes two. The version is the one in the project, and `version:1.1` takes another one. Begin with the texts: they make the version in App Store Connect, and the rest goes into it. The pictures are sent anew every time, in place of those in the draft, but a film that is there already is not sent again. No lane sends a version to the review.

| | |
|---|---|
| `fastlane/metadata` | The texts, one folder for each language, and in `default` what is the same in all of them |
| `fastlane/review_notes.txt` | What the people at Apple should know who try the game |
| `fastlane/age_rating.json` | The answers to the questions about the age rating |
| `fastlane/purchase.json` | The names and descriptions of the purchase |
| `fastlane/lib/store.rb` | Looks through everything, and sends the films. fastlane does not know those for Apple TV and Vision Pro yet |
| `fastlane/lib/gamecenter.rb` | Sends what is in `SnakeByte.gamekit` |

Some things are left to do by hand in App Store Connect: making the app, making the purchase with its price and Family Sharing, saying that the game collects nothing and holds nothing that belongs to others, the countries, choosing the build for each version, and the questions about trade in the European Union.

## Files

| | |
|---|---|
| `SnakeByteKit/Sources/SnakeByteKit` | The rules, the way of the snake, the cameras, swipes, high scores and climbs that wait |
| `SnakeByteKit/Sources/SnakeByteArt` | Everything that is drawn or built from numbers |
| `SnakeByteKit/Tests` | The tests, and the recordings of the original program |
| `SnakeByte/Play` | The game from the title to the high scores, controls, music, iCloud, Game Center and the purchase |
| `SnakeByte/Stage` | The mountain, the snake and the light in RealityKit |
| `SnakeByte/Views` | Everything that lies over the picture, in SwiftUI |
| `SnakeByte/Localizable.xcstrings` | All words, in seven languages |
| `SnakeByteTests` | The tests of the purchase, of the end of a game, of the menus, of steering, of where things go on every screen, and of the words in every language, and the shop they use |
| `SnakeByte.gamekit` | The leaderboards, achievements and the challenge, for Xcode and App Store Connect |
| `SnakeByte.xcconfig` | The switches for Game Center and iCloud, and for the purchase |
| `web` | The pages about privacy and help |
| `tools/archive.sh` | Builds the app as it goes to the App Store |
| `tools/testflight.sh` | Signs it, and sends it to TestFlight |
| `tools/store` | Lets the game make the pictures and films for the App Store |
| `fastlane` | The texts of the App Store page, and what sends them, the pictures and the films |
| `tools/mazes.js`, `tools/record.js` | Get the mazes and the recordings from the original program |
| `tools/music` | Plays the music and the effects, and writes them as files: `node tools/music/render.js FOLDER` |
| `tools/icons.sh` | Lets the game paint the icons, and the picture above them on Apple TV |
| `tools/trophies.sh` | Lets the game paint the pictures for Game Center |

© 2026 Jonas Follesø. Apple, iPhone, iPad, Mac, Apple TV and Apple Vision Pro are trademarks of Apple, who have nothing to do with this.
