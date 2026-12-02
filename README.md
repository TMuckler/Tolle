# Tolle

A native EPUB reader for macOS.

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-222222)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138)
![License: MIT](https://img.shields.io/badge/License-MIT-blue)

Open an EPUB from Finder. Tolle opens a window for the book and leaves the file where you keep it. Use **File > Open Recent** to return to a book.

## Features

- Reflowable EPUB 2 and EPUB 3, with nested contents and fallback navigation.
- Single-page, two-page, and automatic layouts for wider windows.
- Themes, text size, and font selection, with installed Greek and Hebrew font fallbacks.
- Bookmarks and reading positions that survive layout changes.
- Footnote popovers with support for common publisher markup. Back and Forward return you to earlier passages after a navigation jump.
- Full-book search that ignores case and diacritics without transliterating scripts.
- Scripture reference popups: hover to preview, click to pin, switch translations, or copy a passage.
- Image zoom, text selection, plain-text copy, and macOS Look Up.
- Reading-position and bookmark sync through a folder you choose, including iCloud Drive.
- Keyboard commands, full screen, and Reduce Motion support.

Tolle declines fixed-layout and DRM-protected EPUBs. It supports bookmarks, but not highlights or annotations. Some publisher layouts may need compatibility fixes. Folder sync covers reading state, not EPUBs or translation files.

## Why I created Tolle

I read a lot of theology, commentaries, and study material on my Mac. I wanted a quiet EPUB reader with good typography that lets me read a footnote without losing my place, look up Scripture references, and search Greek and Hebrew text.

I keep my books in Finder. I wanted to open a file and read it, without importing it into another library or signing into an account. Tolle keeps that workflow and adds the tools I use while studying.

## Screenshots

These app captures show public-domain book passages and original test specimens. See [screenshot sources and capture instructions](docs/screenshots/README.md).

### Reading

![Reader in Tolle](docs/screenshots/reader.png)

### Contents and bookmarks

![Contents in Tolle](docs/screenshots/contents.png)

![Bookmarks in Tolle](docs/screenshots/bookmarks.png)

### Footnotes and Scripture

![Footnote in Tolle](docs/screenshots/footnote.png)

![Scripture in Tolle](docs/screenshots/scripture.png)

### Search and images

![Search in Tolle](docs/screenshots/search.png)

![Image zoom in Tolle](docs/screenshots/image-zoom.png)

## Included translations

Tolle bundles **KJV (King James Version)** and **BSB (Berean Standard Bible)**. Both work after you clone and build the app. You do not need to download or import Bible text to use Scripture popups.

BSB's publisher dedicated its text to the public domain. KJV is public domain in the United States; UK publication rights have separate conditions. See [Bible text notices](docs/BIBLE_TEXTS.md). The repository excludes other translations for copyright reasons.

## Adding your own translations

Choose **Settings > Import Translation…** to import a JSON file that follows the [translation format](docs/TRANSLATION_FORMAT.md). You can obtain or create compatible files yourself. You are responsible for having the right to use any translation you import.

Tolle checks the file before installing it. If validation fails, the error identifies the field that caused it. After import, you can choose the translation in Settings or a Scripture popup. Tolle stores imports in its user-data directory, outside the repository, and does not upload or sync them.

## Compile and run

Tolle runs on **macOS 26 or later**.

You need:

- Xcode with a macOS 26+ SDK and Swift 6 support. This project has been built with Xcode 27.2.
- Python 3 for the build-time verse index. The script uses the standard library.
- Internet access for Swift Package Manager to fetch ZIPFoundation on the first build. The running app makes no automatic network requests.

### Build in Xcode

1. Open `Tolle.xcodeproj`.
2. Select the **Tolle** scheme and **My Mac** as the destination.
3. Choose **Product > Run**, or press **Cmd-R**.

The project defaults to ad-hoc signing. You can also select a free Personal Team in Signing & Capabilities. Local builds do not require a paid developer account, CloudKit entitlements, or notarization. These instructions cover local use, not App Store submission.

### Build from Terminal

Run these commands from the repository directory:

```sh
xcodebuild -project Tolle.xcodeproj -scheme Tolle \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath build CODE_SIGN_IDENTITY='-' build
open build/Build/Products/Release/Tolle.app
```

Copy `build/Build/Products/Release/Tolle.app` to `/Applications` to install it.

### Copy to another Mac

Package the app bundle:

```sh
ditto -c -k --sequesterRsrc --keepParent \
  build/Build/Products/Release/Tolle.app Tolle.zip
```

Transfer the ZIP, unzip it, and move the app to `/Applications` on the other Mac. That Mac must run macOS 26 or later. To build for both Apple Silicon and Intel, add `ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO` to the `xcodebuild` command.

### Make Tolle the default EPUB reader

In Finder, select an EPUB and choose **Get Info**. Under **Open with:** choose Tolle, then click **Change All…**. If needed, choose **Other…** and select `/Applications/Tolle.app`.

Tolle declares the EPUB document type so you can choose it in Open With. You control the default file association.

### Set up folder sync

In **Tolle > Settings > Sync**, choose a folder in iCloud Drive. Choose the same folder on your other Mac. Tolle saves reading positions, bookmarks, and deletion tombstones there as small per-book JSON files.

A newer remote position appears as a Continue prompt while you read. Tolle keeps saving on your Mac if the folder becomes unavailable. On Quit, it saves on your Mac first and waits up to three seconds for coordinated folder writes. iCloud delivery may take longer.

### App data and reset

The app uses the bundle identifier `com.tmuckler.Tolle`. With App Sandbox enabled, it stores data under:

```text
~/Library/Containers/com.tmuckler.Tolle/Data/Library/Application Support/com.tmuckler.Tolle/
```

Reading-state JSON files go in that directory; imported translations go in its `Translations/` subdirectory. Preferences hold appearance settings and security-scoped access bookmarks. Your EPUBs stay in their original locations.

To reset local reading data, disconnect sync in Settings, quit, and back up or remove the reading-state JSON files. To reset imports, quit and back up or remove `Translations/`. Removing the sandbox container also resets preferences and access grants. Reconnecting a sync folder can restore its saved reading state.

## Tech stack

- Swift 6 and SwiftUI for the app and native controls.
- AppKit for document windows, popovers, keyboard handling, and image interaction.
- WebKit for chapter rendering and CSS-column pagination.
- Foundation XML parsing and JSON persistence.
- CryptoKit for book keys and font de-obfuscation.
- ZIPFoundation for reading EPUB archive entries without extracting the whole book.

ZIPFoundation is the sole external Swift package. See [third-party notices](docs/THIRD_PARTY_NOTICES.md) for its pinned version and license. Developers who edit `project.yml` can use XcodeGen to regenerate the project; the checked-in Xcode project builds without it.

## Development and validation

Check the repository contents and run the tests:

```sh
python3 Scripts/verify-repository.py
xcodebuild -project Tolle.xcodeproj -scheme Tolle \
  -destination 'platform=macOS' -derivedDataPath build test
```

Enable the local pre-commit check:

```sh
git config core.hooksPath .githooks
```

The check rejects translation JSON outside the allowlist, sensitive file types, and common credential patterns. Git ignores new JSON files unless they have an explicit exception, along with build products, imported translations, and private books. Do not force-add private data.

Tests cover parsing, path safety, pagination, passage restoration, footnotes, Scripture matching, translation import, search, bookmarks, and sync merge rules. See [TestBooks/README.md](TestBooks/README.md) for fixture sources and manual checks.

## App icon

Replace `Artwork/Tolle-AppIcon-1024.png`, then run:

```sh
python3 Scripts/generate-app-icon.py
```

The script uses Python's standard library and macOS `sips` to generate the macOS AppIcon sizes. Rebuild the app to compile the updated catalog.

## License

Tolle's source code uses the [MIT License](LICENSE), copyright 2026 TMuckler. Bible texts and third-party materials retain the separate terms described in the notices above.
