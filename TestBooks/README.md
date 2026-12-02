# Test books

All EPUBs here are original synthetic specimens. Fixture text and the Python generator are dedicated to CC0. No private books, downloaded third-party books, or complete extra Bible translations are included.

- `MixedScripts.epub`: polytonic Greek, pointed Hebrew, nested contents, cross-reference, image, and footnote.
- `LegacyNotes.epub`: a numbered notes filename and reciprocal backlink, for popup extraction and return navigation.
- `EPUB2.epub`: EPUB 2 with NCX navigation.
- `PortraitCover.epub`: an SVG image wrapper that deliberately disables aspect preservation in the publisher markup.
- `Scripture.epub`: reference-only examples containing no Bible verse text.
- `MissingTOC.epub`, `FixedLayout.epub`, and `Broken.epub`: fallback or rejection cases.
- `IDPFFont.epub` and `AdobeFont.epub`: font obfuscation applied to deterministic dummy bytes, not renderable fonts.
- `Protected.epub`, `Rights.epub`, and `EncryptedChapter.epub`: protected-content rejection cases.

Run `python3 Scripts/make-fixtures.py` to regenerate these specimens. Some publisher-quirk tests also build an original EPUB in memory. Import tests use invented sentences and temporary data directories.

## Manual checks

- Open through Finder, Open Recent, Open With, and the Dock; open multiple document windows.
- Change font, text size, and page layout without losing the passage. Resize across the Auto threshold.
- Follow a note, read a long popup, dismiss it, and confirm the source page stays put. Try Go to Note, Back, and Forward.
- Search English, Greek, and Hebrew; navigate results and clear highlights.
- Copy and Look Up text using the context menu and keyboard.
- Open an image, zoom, pan, and close it. Check aspect ratios and linked-image behavior.
- Import a valid JSON and verify the popup translation, restart persistence, and unchanged source file. Reject a missing field, duplicate verse, invalid number, and duplicate identifier with a useful error.
- Verify bookmark additions and deletions across two Macs, simultaneous changes, offline use, and a newer remote-position prompt.
- Quit immediately after moving or bookmarking; reopen and verify the local state. Test an unavailable sync folder.
- Check every theme, full screen, physical trackpad input, VoiceOver, Increase Contrast, and Reduce Motion.

Automated coordinated-folder tests do not establish iCloud transport behavior. The runtime font fallback should also be inspected with real permitted Greek and Hebrew material on each Mac.
