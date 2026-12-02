# Using Tolle

## Build from Terminal

Run these commands from the repository directory:

```sh
xcodebuild -project Tolle.xcodeproj -scheme Tolle \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath build CODE_SIGN_IDENTITY='-' build
open build/Build/Products/Release/Tolle.app
```

Copy `build/Build/Products/Release/Tolle.app` to `/Applications` to install it.

The project defaults to ad-hoc signing. You can also select a free Personal Team in Signing & Capabilities. Local builds do not require a paid developer account, CloudKit entitlements, or notarization. These instructions cover local use, not App Store submission. This project has been built with Xcode 27.2.

## Copy to another Mac

Package the app bundle:

```sh
ditto -c -k --sequesterRsrc --keepParent \
  build/Build/Products/Release/Tolle.app Tolle.zip
```

Transfer the ZIP, unzip it, and move the app to `/Applications` on the other Mac. That Mac must run macOS 26 or later. To build for both Apple Silicon and Intel, add `ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO` to the `xcodebuild` command.

The app is not notarized, so macOS blocks it the first time you open it on the other Mac. Try to open it once, then go to **System Settings > Privacy & Security** and click **Open Anyway**.

## Make Tolle the default EPUB reader

In Finder, select an EPUB and choose **Get Info**. Under **Open with:** choose Tolle, then click **Change All…**. If needed, choose **Other…** and select `/Applications/Tolle.app`.

Tolle declares the EPUB document type so you can choose it in Open With. You control the default file association.

## Set up folder sync

In **Tolle > Settings > Sync**, choose a folder in iCloud Drive. Choose the same folder on your other Mac. Tolle saves reading positions, bookmarks, and deletion tombstones there as small per-book JSON files.

A newer remote position appears as a Continue prompt while you read. Tolle keeps saving on your Mac if the folder becomes unavailable. On Quit, it saves on your Mac first and waits up to three seconds for coordinated folder writes. iCloud delivery may take longer.

Folder sync covers reading state, not EPUBs or translation files.

## Import translations

Choose **Settings > Import Translation…** to import a JSON file that follows the [translation format](TRANSLATION_FORMAT.md). You can obtain or create compatible files yourself. You are responsible for having the right to use any translation you import.

Tolle checks the file before installing it. If validation fails, the error identifies the field that caused it. After import, you can choose the translation in Settings or a Scripture popup. Tolle stores imports in its user-data directory, outside the repository, and does not upload or sync them.

## App data and reset

The app uses the bundle identifier `com.tmuckler.Tolle`. With App Sandbox enabled, it stores data under:

```text
~/Library/Containers/com.tmuckler.Tolle/Data/Library/Application Support/com.tmuckler.Tolle/
```

Reading-state JSON files go in that directory; imported translations go in its `Translations/` subdirectory. Preferences hold appearance settings and security-scoped access bookmarks. Your EPUBs stay in their original locations.

To reset local reading data, disconnect sync in Settings, quit, and back up or remove the reading-state JSON files. To reset imports, quit and back up or remove `Translations/`. Removing the sandbox container also resets preferences and access grants. Reconnecting a sync folder can restore its saved reading state.

The running app makes no automatic network requests.
