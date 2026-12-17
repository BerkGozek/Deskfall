# Deskfall (macOS)

A falling-block puzzle game played directly on your desktop. You drag out a section of your wallpaper, and that section becomes the board.

It isn't called Tetris because that name is a trademark. That doesn't matter for a personal app, but it would for a public release.

## Run it

```sh
xcodegen generate
xcodebuild -scheme Deskfall -configuration Release -derivedDataPath build/dd build
open build/dd/Build/Products/Release/Deskfall.app
```

Or open `Deskfall.xcodeproj` in Xcode and press ⌘R. It's signed to run locally, so it needs no developer account. Requires macOS 14 or later.

## Controls

| Key | Action |
|---|---|
| ← → | Move (hold to repeat) |
| ↓ | Fall faster while held |
| Space | Slam to the bottom |
| ↑ or X / Z | Rotate right / left |
| C or Shift | Hold |
| P or Esc | Pause |
| R | New game (when paused or over) |
| ⌘E | Choose a different play area |

While paused, click the board to resume or drag it to move it. **View** sets how much the wallpaper is darkened.

## How it works

- **The wallpaper is the real one.** `GameWindow` is a transparent window placed one level above the desktop icons, under all normal windows. Nothing is captured, so there's no Screen Recording permission, and dynamic wallpapers keep moving behind the board. The trade-off is that desktop icons inside the area show through too.
- **Opening the game hides nothing.** When you start playing, `DesktopRevealer` hides only the apps with a window over the board, and unhides those when you switch away or quit. macOS hides whole apps, not single windows. If a window covers the board when you open the game, press Space to start and uncover it. Turn this off with View › Hide Apps Covering the Board.
- **Switching apps pauses the game.** Clicking the bare wallpaper counts, since that activates Finder.
- **Rules** are in `Engine.swift`, with no UI code: standard rotation with wall kicks, 7-bag dealing, ghost piece, hold, a half-second lock delay with a limit on stalling, and back-to-back and combo bonuses. T-spins work but earn no bonus.

`DeskfallTests` covers the rules and the board placement. It compiles those files directly and never launches the app:

```sh
xcodebuild -scheme Deskfall -destination 'platform=macOS' test
```

The icon is drawn by `tools/make-icon.swift`.
