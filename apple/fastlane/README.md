fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

### check

```sh
[bundle exec] fastlane check
```

Looks through all texts, pictures and films here. It does not sign in.

### look

```sh
[bundle exec] fastlane look
```

Shows what App Store Connect has for this version, and changes nothing

### texts

```sh
[bundle exec] fastlane texts
```

Sends the texts, the categories and the answers about the age rating (platform:ios version:1.0)

### pictures

```sh
[bundle exec] fastlane pictures
```

Sends the pictures, and those for the top of the page and for the search (platform:ios version:1.0)

### films

```sh
[bundle exec] fastlane films
```

Sends the films that are not there yet, and waits until Apple has worked through them (platform:ios version:1.0)

### purchase

```sh
[bundle exec] fastlane purchase
```

Sends the names and descriptions of the purchase, which has to be there already

### everything

```sh
[bundle exec] fastlane everything
```

Texts, pictures, films and the purchase, one after the other (platform:ios version:1.0)

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
