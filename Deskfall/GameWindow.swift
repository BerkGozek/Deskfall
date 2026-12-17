import AppKit

/// A see-through window that lives on the desktop: above the wallpaper and
/// icons, below every normal window. The wallpaper you see through it is the
/// real one, so nothing has to be captured or copied.
final class GameWindow: NSWindow {
    init(contentView view: NSView) {
        super.init(
            contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        title = "Deskfall"
        contentView = view
    }

    // Borderless windows refuse keyboard focus unless told otherwise.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
