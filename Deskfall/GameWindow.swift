import AppKit

/// A see-through window that either floats above other windows or lives on the
/// desktop, just above the wallpaper and icons. Whatever is behind it is the real
/// thing, so nothing has to be captured or copied.
final class GameWindow: NSWindow {
    init(contentView view: NSView) {
        super.init(
            contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        title = "Deskfall"
        contentView = view
    }

    var onTop = false {
        didSet {
            if onTop {
                level = .floating
                collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            } else {
                level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
                collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            }
        }
    }

    // Borderless windows refuse keyboard focus unless told otherwise.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
