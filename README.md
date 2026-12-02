# Tolle

A native EPUB reader for macOS, built for reading theology and study material.

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-222222)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138)
![License: MIT](https://img.shields.io/badge/License-MIT-blue)

![Reading in Tolle](docs/screenshots/reader.png)

Open an EPUB from Finder. Tolle opens a window for the book and leaves the file where you keep it. There is no library to import into and no account to sign into.

## Features

- **Footnote popups.** Read a note without losing your place. Back and Forward return you after a jump.
- **Scripture popups.** Hover a reference to preview it, click to pin it, switch translations, or copy the passage. KJV and BSB are included.
- **Greek and Hebrew search.** Full-book search ignores case and accent marks.
- **Comfortable reading.** Themes, text size, font choice, and single-page or two-page layouts.
- **Bookmarks and sync.** Bookmarks and reading positions sync between Macs through a folder you choose, such as one in iCloud Drive.
- **Mac-native.** Image zoom, text selection, Look Up, keyboard commands, full screen, and Reduce Motion support.

Tolle reads reflowable EPUB 2 and EPUB 3 books. It declines fixed-layout and DRM-protected EPUBs, and it does not support highlights or annotations.

## Why I created Tolle

I read a lot of theology, commentaries, and study material on my Mac. I wanted a quiet EPUB reader with good typography that lets me read a footnote without losing my place, look up Scripture references, and search Greek and Hebrew text.

I keep my books in Finder. I wanted to open a file and read it, without importing it into another library or signing into an account. Tolle keeps that workflow and adds the tools I use while studying.

## Screenshots

<table>
  <tr>
    <td><img src="docs/screenshots/footnote.png" alt="Footnote popup"></td>
    <td><img src="docs/screenshots/scripture.png" alt="Scripture popup"></td>
  </tr>
  <tr>
    <td align="center">Footnotes</td>
    <td align="center">Scripture</td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/search.png" alt="Search results"></td>
    <td><img src="docs/screenshots/contents.png" alt="Contents sidebar"></td>
  </tr>
  <tr>
    <td align="center">Search</td>
    <td align="center">Contents</td>
  </tr>
</table>

## Build and run

There is no prebuilt download. You build Tolle yourself with Xcode.

You need macOS 26 or later, Xcode with the macOS 26 SDK, and Python 3. The first build needs internet access to fetch one Swift package.

1. Open `Tolle.xcodeproj`.
2. Select the **Tolle** scheme and **My Mac**.
3. Press **Cmd-R**.

No paid developer account is needed. To build from Terminal, install the app, or set Tolle as your default EPUB reader, see [Using Tolle](docs/USING.md).

## Bible translations

Tolle includes KJV and BSB. You can import other translations from a JSON file in **Settings > Import Translation…**. See the [translation format](docs/TRANSLATION_FORMAT.md) and [Bible text notices](docs/BIBLE_TEXTS.md).

## More

- [Using Tolle](docs/USING.md): installing, default reader, sync, and app data
- [Development](docs/DEVELOPMENT.md): tech stack, tests, and the app icon
- [Third-party notices](docs/THIRD_PARTY_NOTICES.md)

## License

Tolle's source code uses the [MIT License](LICENSE). Bible texts and third-party materials keep the terms described in the notices above.
