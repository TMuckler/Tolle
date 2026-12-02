# Development

## Tech stack

- Swift 6 and SwiftUI for the app and native controls.
- AppKit for document windows, popovers, keyboard handling, and image interaction.
- WebKit for chapter rendering and CSS-column pagination.
- Foundation XML parsing and JSON persistence.
- CryptoKit for book keys and font de-obfuscation.
- ZIPFoundation for reading EPUB archive entries without extracting the whole book.

ZIPFoundation is the sole external Swift package. See [third-party notices](THIRD_PARTY_NOTICES.md) for its pinned version and license. Developers who edit `project.yml` can use XcodeGen to regenerate the project; the checked-in Xcode project builds without it.

Python 3 generates the build-time verse index. The script uses the standard library.

## Validation and tests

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

Tests cover parsing, path safety, pagination, passage restoration, footnotes, Scripture matching, translation import, search, bookmarks, and sync merge rules. See [TestBooks/README.md](../TestBooks/README.md) for fixture sources and manual checks.

Some publisher layouts may need compatibility fixes.

## Screenshots

See [screenshot sources and capture instructions](screenshots/README.md).

## App icon

Replace `Artwork/Tolle-AppIcon-1024.png`, then run:

```sh
python3 Scripts/generate-app-icon.py
```

The script uses Python's standard library and macOS `sips` to generate the macOS AppIcon sizes. Rebuild the app to compile the updated catalog.
