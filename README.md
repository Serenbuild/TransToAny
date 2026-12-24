# TransToAny

[![macOS build](https://github.com/Serenbuild/TransToAny/actions/workflows/macos.yml/badge.svg?branch=main)](https://github.com/Serenbuild/TransToAny/actions/workflows/macos.yml)
[![Preview v0.2.2](https://img.shields.io/badge/preview-v0.2.2-d1244f)](https://github.com/Serenbuild/TransToAny/releases/download/v0.2.2/TransToAny-0.2.2-arm64.dmg)
[![macOS 15+ · Apple Silicon](https://img.shields.io/badge/macOS%2015%2B-Apple%20Silicon-555555?logo=apple)](#first-transfer-in-default-mode)
[![Swift + Rust](https://img.shields.io/badge/Swift%20%2B%20Rust-native-F05138)](#build-and-test)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

**USB file transfers between Mac and Android.** Browse your phone, send a folder from Finder or save a batch to your Mac. See the current file, transfer speed, time remaining and estimated finish time in one window.

[简体中文](README.zh-CN.md) · [Download 0.2.2 · Apple Silicon](https://github.com/Serenbuild/TransToAny/releases/download/v0.2.2/TransToAny-0.2.2-arm64.dmg) · [All releases](https://github.com/Serenbuild/TransToAny/releases) · [Build history](https://github.com/Serenbuild/TransToAny/actions/workflows/macos.yml) · [Report an issue](https://github.com/Serenbuild/TransToAny/issues)

![TransToAny showing a simulated transfer](docs/transtoany-en.png)

## First transfer in Default mode

1. On **Apple Silicon running macOS 15 or later**, download the DMG from the link above or from [Releases](https://github.com/Serenbuild/TransToAny/releases). To verify it, download `SHA256SUMS.txt` into the same directory and run `shasum -a 256 -c SHA256SUMS.txt --ignore-missing`. Open the DMG and drag TransToAny to Applications. The preview is ad hoc signed and has no Apple notarization. Build from source if you prefer.

   **First launch.** macOS blocks the app because it is not notarized. To allow it once:

   - Open TransToAny from Applications. When the warning appears, click **Done** (not **Move to Trash**).
   - Open **System Settings → Privacy & Security**, scroll to **Security** and click **Open Anyway** next to TransToAny. The button stays for about an hour after you try to open the app.
   - Confirm with **Open Anyway** and your password or Touch ID. Later launches open normally.

2. Quit other phone transfer clients, connect one unlocked phone with a USB data cable and select **File transfer** in Android’s USB notification. Allow access. Choose **EN** in the upper right and click **Reconnect** if needed. No USB debugging, companion app or account is needed to transfer files.
3. Pick storage on the left. Double-click a folder to open it. Click the folder name above the list to jump to a parent. At the storage root, the name is a simple label.
4. Drag files or folders in from Finder to upload. To download, select phone items and click **Save to Mac** or double-click a file. Check the save location in the sidebar. Eject when idle.

| Action | Shortcut |
| --- | --- |
| Send to phone / save to Mac | ⌘U / ⌘D |
| Search this folder | ⌘K |
| Go up / refresh | ⌘↑ / ⌘R |
| Create a folder | ⇧⌘N |

Right-click for rename or permanent file deletion. Deletion skips the Trash. Folder navigation, file actions and dialogs follow the selected theme. File and destination pickers use macOS panels.

<details>
<summary>Preview folder navigation, file actions and dialogs across three themes (Chinese UI)</summary>

<img src="docs/transtoany-trail-parasol.png" width="49%" alt="Folder menu">
<img src="docs/transtoany-actions.png" width="49%" alt="File actions">
<img src="docs/transtoany-rename-monochrome.png" width="49%" alt="Rename">
<img src="docs/transtoany-delete-rose.png" width="49%" alt="Confirm deletion">

</details>

## Geek mode · Two-pane transfers

Choose **Geek** at the top to browse your Mac on the left and Android on the right. TransToAny starts in Default mode on first launch and remembers the last mode and each pane’s view.

![Geek mode with a Mac list and Android icons using a simulated device](docs/transtoany-dual-en.png)

1. Click the path on the left to choose a Mac folder. Double-click a folder on either side to enter it. Use the up arrow to go back. Browsing on the left keeps your Default download location unchanged.
2. Switch between list and icon views independently. Use ⌘-click for multiple items or Shift-click for a range. Changing views preserves selection. Editing a search clears selection in that pane.
3. Select items on the left and click **Send →** or press ⌘U to copy them to the current phone folder. Select items on the right and click **← Receive** or press ⌘D to copy them to the current Mac folder. Originals stay in place. You can cancel a transfer and switch modes once idle.

Double-click a Mac file to reveal it in Finder or a phone file to download it. Both panes support creating folders and renaming items. The Mac pane skips hidden entries, symlinks and special files. Copying a whole folder can include hidden files inside it. Symlinks and special files stop the batch.

## Before moving important files

Try a copy first. This preview processes one batch at a time. A name collision stops the batch. Downloads use a temporary file, a length check and an exclusive rename. Uploads check phone metadata. These checks do not compare content hashes. Cancellation can leave incomplete files on Android, and transfers cannot resume. Compatibility across devices and transfers over 4 GB still need hardware testing. History holds up to 100 records in memory until quit.

## Build and test

With Xcode Command Line Tools and Homebrew installed, run `bash Build.command` in the repository. It offers to install missing Rust and libmtp dependencies, then builds and verifies `dist/TransToAny.dmg`. Run `bash Scripts/test.sh` for Rust and simulated device tests. Add `--probe` to open a session on a connected phone. CI runs the executable from the mounted image and renders the SwiftUI interface with fixture data.

## Acknowledgments

Thank you to **[Ganesh Rathinavel](https://github.com/ganeshrvel)**, creator of **[OpenMTP](https://github.com/ganeshrvel/openmtp)**, and its contributors for making Android transfers on macOS easier. Their work on device sessions, storage discovery and transfer progress informed this project. TransToAny uses an independent SwiftUI interface, a Rust transfer engine and a small C adapter. No OpenMTP source or binaries are bundled.

The three themes and interaction patterns draw on [LaunchAnything](https://github.com/Serenbuild/launchanything).

## License

TransToAny is [MIT licensed](LICENSE) © 2026 Seren. The bundled libmtp and libusb dynamic libraries retain their LGPL-2.1-or-later licenses. See [Notices](Notices/), the app’s `Contents/Resources/Notices` directory and `Library-sources.zip` attached to the same release.
