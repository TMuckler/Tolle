# Third-party notices

## ZIPFoundation

ZIPFoundation 0.9.21 is the sole external Swift package. It provides ZIP archive entry access without whole-book extraction. Swift Package Manager resolves it from https://github.com/weichsel/ZIPFoundation. Its MIT license is reproduced in [licenses/ZIPFoundation-LICENSE](licenses/ZIPFoundation-LICENSE). Keep that notice with redistributions.

## Apple frameworks and installed fonts

SwiftUI, AppKit, WebKit, Foundation, and CryptoKit are platform frameworks, not vendored source. The app resolves system fonts and optional installed script fonts by name. It does not redistribute those font files.

## App artwork and catalog

The maintainer supplied the app icon and Bible book-alias catalog. Generated icon sizes derive from `Artwork/Tolle-AppIcon-1024.png`. They are included with the app source; no other book covers or private screenshots are bundled.

## Test material

The EPUBs in `TestBooks/` are original synthetic specimens. Their original fixture text and generator are dedicated to CC0 as documented there. Font obfuscation fixtures contain deterministic dummy bytes, not commercial fonts. Downloaded third-party books and their embedded fonts are omitted from this repository.

## Bible text

KJV and BSB have the separate status described in [BIBLE_TEXTS.md](BIBLE_TEXTS.md). The source-code MIT license does not relicense imported translations.
