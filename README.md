# Tack

Keep text, to-dos and images together in the same macOS menu bar sticky, and pin it to the desktop when you need it in view.

![Tack: ticking items, adding one, and pinning a sticky to the desktop](docs/menu-demo.gif)

([MP4 version](docs/menu-demo.mp4))

The demo may show an older version of Tack’s interface.

## Why

Tack is for small lists and scraps of text, like a packing list, today's errands or a note from a call. Apple's Stickies lives only on the desktop, and a full notes app is too heavy for a three-item list. Tack is one click away in the menu bar, and when a note needs to stay in view, you tack it to the desktop.

## Features

- **Compact cards menu**. The menu bar popover shows stickies in a two-column grid of compact cards, with short text and to-do previews and completion counts. Search across titles, note text and to-dos, or click a card to open it.
- **Mixed text and to-dos**. Text and checkboxes share one editor. Use **Add text** or **Add todo** to insert below the focused block, or right-click a block to insert directly below it. In a to-do, Return adds another item, Backspace at the start of a line removes it, and **Clear done** removes checked items.
- **Text size**: press ⌘+ or ⌘− to make a sticky's text bigger or smaller, and ⌘0 to reset it. The same controls are in the note's ⋯ menu. Each sticky keeps its own size.
- **Images**: paste with ⌘V (screenshots, copied images, image files from Finder) or drag them in. Click a thumbnail to open it full size.
- **Copy as Markdown** includes the title, note text, to-dos as `- [ ]` or `- [x]` items, and any image links.
- **Pin to desktop**. Use the larger pin button on a card or in the popover editor to pin or unpin a sticky. The pin icon fills in when the sticky is pinned. A pinned sticky opens in its own window. Drag it by its top bar (or ⌘-drag from anywhere on it) across any of your displays, resize it, and change its colour. Use the **Always on top** button in the header to switch between two modes:
  - *Normal*: an ordinary window that shows on every Space; other apps can cover it.
  - *Always on top*: floats above everything.
  Closing a pinned window only unpins the sticky. Nothing is deleted.
- **History**: archive a sticky to keep it. The History tab lets you browse, search, restore, or permanently delete old ones. Right-click a sticky and choose **Duplicate** to reuse it as a template, with all items unchecked.
- **Persistence**: data is saved as JSON in `~/Library/Application Support/Tack/notes.json`, and images are saved in `images/` next to it. Pinned stickies reopen where you left them. Set `TACK_DATA_DIR` to use a different folder, for example for testing.

## Download

Get `Tack.zip` from the [latest release](https://github.com/boyanangelov/tack/releases/latest), unzip it and move `Tack.app` to your Applications folder.

The app is not signed with an Apple Developer ID, so macOS blocks it the first time. To allow it, open System Settings → Privacy & Security and click **Open Anyway**, or run:

```sh
xattr -dr com.apple.quarantine /Applications/Tack.app
```

## Requirements

- An Apple Silicon Mac (M1 or later) running macOS 14 (Sonoma) or later
- To build from source: the Xcode Command Line Tools (`xcode-select --install`). Xcode itself is not needed.

## Build & run

```sh
./install.sh            # build, copy to ~/Applications and start it
./build.sh              # or just build -> build/Tack.app
open build/Tack.app
```

## Tests

From the repository root, run the model tests using the Xcode Command Line Tools.

```sh
./build.sh --test
```

## Start at login

Tick **Launch at login** at the bottom of the popover. Run Tack from `~/Applications` (`./install.sh` puts it there), so the login item points at a copy that stays put. If macOS asks for approval, click **Approve…** to open System Settings → Login Items.

## License

[MIT](LICENSE)
