import AppKit

/// Dims every display and lets you drag out the part of the desktop to play on.
final class AreaPicker {
    private var windows: [NSWindow] = []
    private let done: (BoardPlacement?) -> Void

    /// `done` gets nil if the user cancels.
    init(done: @escaping (BoardPlacement?) -> Void) {
        self.done = done
        for screen in NSScreen.screens {
            let window = PickerWindow(
                contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.level = .floating
            window.isOpaque = false
            window.backgroundColor = .clear
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.canJoinAllSpaces, .stationary]
            let view = PickerView(area: screen.visibleFrame) { [weak self] in self?.finish($0) }
            window.contentView = view
            window.setFrame(screen.frame, display: true)
            window.orderFront(nil)
            window.makeFirstResponder(view)
            windows.append(window)
        }
        let mouse = NSEvent.mouseLocation
        (windows.first { $0.frame.contains(mouse) } ?? windows.first)?.makeKey()
    }

    func cancel() { finish(nil) }

    private func finish(_ placement: BoardPlacement?) {
        guard !windows.isEmpty else { return }
        windows.forEach { $0.orderOut(nil) }
        windows = []
        done(placement)
    }
}

private final class PickerWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

private final class PickerView: NSView {
    private let area: CGRect  // usable part of this screen, in screen coordinates
    private let done: (BoardPlacement?) -> Void
    private var start: CGPoint?
    private var choice: BoardPlacement?

    init(area: CGRect, done: @escaping (BoardPlacement?) -> Void) {
        self.area = area
        self.done = done
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { done(nil) } else { super.keyDown(with: event) }
    }

    override func mouseDown(with event: NSEvent) { start = NSEvent.mouseLocation }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let now = NSEvent.mouseLocation
        // A stray click or twitch shouldn't count as a choice.
        let farEnough = hypot(now.x - start.x, now.y - start.y) > 30
        choice = farEnough ? BoardPlacement(dragFrom: start, to: now, in: area) : nil
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        start = nil
        if let choice { done(choice) }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.4).setFill()
        bounds.fill()

        if let choice, let origin = window?.frame.origin {
            let board = choice.board.offsetBy(dx: -origin.x, dy: -origin.y)
            let whole = choice.window.offsetBy(dx: -origin.x, dy: -origin.y)
            NSColor.black.withAlphaComponent(0.2).setFill()
            whole.fill(using: .copy)
            NSColor.black.withAlphaComponent(0.02).setFill()
            board.fill(using: .copy)

            let grid = NSBezierPath()
            for x in 0...10 {
                let px = board.minX + CGFloat(x) * choice.cell
                grid.move(to: CGPoint(x: px, y: board.minY))
                grid.line(to: CGPoint(x: px, y: board.maxY))
            }
            for y in 0...20 {
                let py = board.minY + CGFloat(y) * choice.cell
                grid.move(to: CGPoint(x: board.minX, y: py))
                grid.line(to: CGPoint(x: board.maxX, y: py))
            }
            NSColor.white.withAlphaComponent(0.5).setStroke()
            grid.lineWidth = 0.5
            grid.stroke()
            NSColor.white.setStroke()
            let edge = NSBezierPath(rect: board)
            edge.lineWidth = 2
            edge.stroke()
        } else {
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            let message = NSMutableAttributedString(
                string: "Drag to choose where to play\n",
                attributes: [.font: NSFont.systemFont(ofSize: 34, weight: .bold)])
            message.append(
                NSAttributedString(
                    string: "The wallpaper you select becomes the board. Esc to cancel.",
                    attributes: [.font: NSFont.systemFont(ofSize: 17)]))
            message.addAttributes(
                [.foregroundColor: NSColor.white, .paragraphStyle: style],
                range: NSRange(location: 0, length: message.length))
            let height = message.size().height
            message.draw(
                in: CGRect(x: 0, y: bounds.midY - height / 2, width: bounds.width, height: height))
        }
    }
}
