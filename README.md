<div align="center">
  <img src="docs/icon.png" width="128" alt="Deskfall icon">
  <h1>Deskfall</h1>
  <p><strong>Falling blocks, anywhere on your screen.</strong></p>
  <p>
    <img alt="macOS: 14+" src="https://img.shields.io/badge/macOS-14%2B-black">
    <img alt="Swift: AppKit" src="https://img.shields.io/badge/Swift-AppKit-F05138">
    <img alt="dependencies: none" src="https://img.shields.io/badge/dependencies-none-2ea44f">
  </p>
</div>

![Muted, see-through blocks stacked in a board drawn over a desktop wallpaper](docs/screenshot.png)

Drag out a section of your screen, and it becomes the board. Deskfall floats over your windows or sits on your wallpaper, and stays quiet enough to blend into either.

![The same board over a document window](docs/over-windows.png)

## Features

- **Play anywhere.** Pick the spot and size yourself, and move it whenever you like.
- **Modern rules.** Wall kicks, hold, a landing preview, the next three pieces, and fair dealing: every seven pieces include one of each.
- **Bonuses** for combos and back-to-back four-line clears.
- **Floats over your windows.** Play on top of a document, a browser or the bare desktop. Nothing gets hidden, and you can still read what's underneath.
- **Discreet.** Muted, see-through blocks with cut corners, on a faint board.
- **No permissions needed.** The window is simply see-through, so nothing on your screen is recorded.
- **Pauses itself** when you switch to another app.

## Controls

| Key | Action |
|---|---|
| <kbd>←</kbd> <kbd>→</kbd> | Move (hold to repeat) |
| <kbd>↑</kbd> or <kbd>X</kbd> | Rotate right |
| <kbd>Z</kbd> | Rotate left |
| <kbd>↓</kbd> | Fall faster while held |
| <kbd>Space</kbd> | Slam to the bottom, start or resume |
| <kbd>C</kbd> or <kbd>Shift</kbd> | Hold |
| <kbd>Esc</kbd> or <kbd>P</kbd> | Pause |
| <kbd>R</kbd> | New game, when paused or over |
| <kbd>⌘T</kbd> | Keep on top of windows, on or off |
| <kbd>⌘E</kbd> | Choose a different play area |

While paused, click the board to resume, or drag it to move it.

## Good to know

- **Coming back to a paused game:** click its Dock icon, then press <kbd>Space</kbd>.
- **Putting it away:** <kbd>⌘H</kbd> hides the game completely.
- **Clicks on the board** don't reach the window underneath, so drag it aside if it's in the way. Everywhere else works as normal.
- **Playing on the desktop instead:** turn off **View › Keep on Top of Windows**. The game then sits just above your wallpaper, and the apps covering the board hide while you play. They come back when you switch away or quit.
- **More contrast:** **View › Background Shade** darkens what's behind the game.

## Install

You need macOS 14 or later, Xcode, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`). No Apple developer account is needed, because the app is signed to run locally.

```sh
git clone https://github.com/BerkGozek/Deskfall.git
cd Deskfall
xcodegen generate
xcodebuild -scheme Deskfall -configuration Release -derivedDataPath build/dd build
open build/dd/Build/Products/Release/Deskfall.app
```

Or open `Deskfall.xcodeproj` in Xcode and press <kbd>⌘R</kbd>.

## How it works

| File | Role |
|---|---|
| `Engine.swift` | The rules, with no UI code |
| `BoardPlacement.swift` | Fits the board and side panel on the screen |
| `AreaPicker.swift` | Dragging out the play area |
| `GameView.swift` | Game loop, keyboard and drawing |
| `GameWindow.swift` | The transparent window, floating or on the desktop |
| `DesktopRevealer.swift` | Hides the apps in the way and brings back only those |

A landed piece locks after half a second. Moving it buys more time, up to a limit. Four-line clears in a row and combos earn bonuses; T-spins work but earn none.

## Tests

```sh
xcodebuild -scheme Deskfall -destination 'platform=macOS' test
```

The tests cover the rules and the board placement. They never open the game itself.
