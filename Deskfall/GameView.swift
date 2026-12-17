import AppKit

/// Runs the game loop, turns keys into moves, and draws everything.
final class GameView: NSView {
    enum Phase { case ready, playing, paused, over }

    private(set) var engine = Engine()
    private(set) var phase = Phase.ready
    var placement: BoardPlacement { didSet { needsDisplay = true } }
    /// Called when the board has been dragged somewhere else.
    var onMove: ((CGPoint) -> Void)?
    /// Called when play starts or resumes.
    var onPlay: (() -> Void)?

    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval = 0

    // Held keys. The repeat timing is ours, because the system's key repeat is
    // slow to start, differs between Macs and stops when another key goes down.
    private var leftHeld = false
    private var rightHeld = false
    private var direction = 0
    private var repeatIn = 0.0
    private static let firstRepeat = 0.17
    private static let nextRepeat = 0.04

    private var flashRows: [Int] = []
    private var flash = 0.0  // 1 fading to 0

    private var grabPoint: CGPoint?  // in screen coordinates
    private var grabOrigin = CGPoint.zero
    private var didDrag = false

    init(placement: BoardPlacement) {
        self.placement = placement
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Game flow

    func newGame() {
        engine = Engine()
        flash = 0
        phase = .ready
        play()
    }

    func play() {
        if phase == .over { return newGame() }
        guard phase != .playing else { return }
        phase = .playing
        releaseKeys()
        lastTime = 0
        let link = displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
        onPlay?()
        needsDisplay = true
    }

    func pause() {
        guard phase == .playing else { return }
        phase = .paused
        stopLoop()
    }

    func togglePause() {
        if phase == .playing { pause() } else { play() }
    }

    private func stopLoop() {
        link?.invalidate()
        link = nil
        releaseKeys()
        flash = 0
        needsDisplay = true
    }

    private func releaseKeys() {
        leftHeld = false
        rightHeld = false
        direction = 0
        engine.softDropping = false
    }

    @objc private func tick(_ link: CADisplayLink) {
        defer { lastTime = link.timestamp }
        guard lastTime > 0 else { return }
        // Cap the step so a stall (display asleep, say) can't skip the game ahead.
        let dt = min(link.timestamp - lastTime, 0.1)
        let locks = engine.locks

        if direction != 0 {
            repeatIn -= dt
            while repeatIn <= 0 {
                repeatIn += Self.nextRepeat
                if engine.move(direction) { needsDisplay = true }
            }
        }
        if engine.update(dt) { needsDisplay = true }
        if flash > 0 {
            flash = max(0, flash - dt / 0.3)
            needsDisplay = true
        }
        afterMove(locksBefore: locks)
    }

    private func afterMove(locksBefore: Int) {
        if engine.locks != locksBefore, !engine.lastCleared.isEmpty {
            flashRows = engine.lastCleared
            flash = 1
        }
        if engine.isOver, phase == .playing {
            Settings.best = max(Settings.best, engine.score)
            phase = .over
            stopLoop()
        }
    }

    // MARK: Keyboard

    private enum Key {
        static let space: UInt16 = 49, escape: UInt16 = 53, enter: UInt16 = 36
        static let left: UInt16 = 123, right: UInt16 = 124, down: UInt16 = 125, up: UInt16 = 126
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) { return super.keyDown(with: event) }
        guard !event.isARepeat else { return }
        let letter = event.charactersIgnoringModifiers?.lowercased()

        guard phase == .playing else {
            if [Key.space, Key.enter, Key.escape].contains(event.keyCode) || letter == "p" {
                play()
            } else if letter == "r" {
                newGame()
            }
            return
        }

        let locks = engine.locks
        switch event.keyCode {
        case Key.left: leftHeld = true; shift(-1)
        case Key.right: rightHeld = true; shift(1)
        case Key.down: engine.softDropping = true
        case Key.up: engine.rotate(clockwise: true)
        case Key.space: engine.hardDrop()
        case Key.escape: pause()
        default:
            switch letter {
            case "x": engine.rotate(clockwise: true)
            case "z": engine.rotate(clockwise: false)
            case "c": engine.hold()
            case "p": pause()
            default: break
            }
        }
        afterMove(locksBefore: locks)
        needsDisplay = true
    }

    override func keyUp(with event: NSEvent) {
        switch event.keyCode {
        case Key.left:
            leftHeld = false
            if direction == -1 { rightHeld ? shift(1) : (direction = 0) }
        case Key.right:
            rightHeld = false
            if direction == 1 { leftHeld ? shift(-1) : (direction = 0) }
        case Key.down: engine.softDropping = false
        default: break
        }
    }

    override func flagsChanged(with event: NSEvent) {
        guard phase == .playing, [56, 60].contains(event.keyCode),
            event.modifierFlags.contains(.shift)
        else { return }
        engine.hold()
        afterMove(locksBefore: engine.locks)
        needsDisplay = true
    }

    private func shift(_ dx: Int) {
        direction = dx
        repeatIn = Self.firstRepeat
        engine.move(dx)
        needsDisplay = true
    }

    // MARK: Mouse: click to play, drag to move the board

    override func mouseDown(with event: NSEvent) {
        guard phase != .playing else { return }
        grabPoint = NSEvent.mouseLocation
        grabOrigin = window?.frame.origin ?? .zero
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = grabPoint else { return }
        let now = NSEvent.mouseLocation
        let dx = now.x - start.x, dy = now.y - start.y
        if !didDrag && hypot(dx, dy) < 4 { return }
        didDrag = true
        window?.setFrameOrigin(CGPoint(x: grabOrigin.x + dx, y: grabOrigin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        guard grabPoint != nil else { return }
        grabPoint = nil
        if didDrag, let frame = window?.frame {
            onMove?(CGPoint(x: frame.minX + boardRect.minX, y: frame.minY))
        } else {
            play()
        }
    }

    // MARK: Drawing

    private var cell: CGFloat { placement.cell }

    private var boardRect: CGRect {
        placement.board.offsetBy(dx: -placement.window.minX, dy: -placement.window.minY)
    }

    // Dark and muted: easy to tell apart up close, quiet from a distance.
    private static let colors: [Piece: NSColor] = [
        .i: NSColor(srgbRed: 0.23, green: 0.48, blue: 0.53, alpha: 1),
        .o: NSColor(srgbRed: 0.58, green: 0.50, blue: 0.23, alpha: 1),
        .t: NSColor(srgbRed: 0.40, green: 0.31, blue: 0.54, alpha: 1),
        .s: NSColor(srgbRed: 0.27, green: 0.48, blue: 0.31, alpha: 1),
        .z: NSColor(srgbRed: 0.54, green: 0.27, blue: 0.27, alpha: 1),
        .j: NSColor(srgbRed: 0.24, green: 0.32, blue: 0.53, alpha: 1),
        .l: NSColor(srgbRed: 0.59, green: 0.38, blue: 0.23, alpha: 1),
    ]

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let b = boardRect
        // The board is faint enough to blend in. The side panel is more solid,
        // because its text has to be readable over other text.
        context.saveGState()
        context.setAlpha(0.6)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        drawWell(b)

        for y in 0..<Engine.visibleRows {
            for x in 0..<Engine.columns {
                if let piece = engine.grid[y][x] { drawBlock(piece, in: cellRect(x, y)) }
            }
        }
        if !engine.isOver && phase != .ready {
            for c in engine.ghost.cells where c.y < Engine.visibleRows {
                drawGhost(engine.active.piece, in: cellRect(c.x, c.y))
            }
            for c in engine.active.cells where c.y < Engine.visibleRows {
                drawBlock(engine.active.piece, in: cellRect(c.x, c.y))
            }
        }
        if flash > 0 {
            NSColor.white.withAlphaComponent(0.3 * flash).setFill()
            for y in flashRows where y < Engine.visibleRows {
                CGRect(x: b.minX, y: CGFloat(y) * cell, width: b.width, height: cell)
                    .fill(using: .sourceOver)
            }
        }
        context.endTransparencyLayer()
        context.restoreGState()
        drawPanel()
        drawMessage(in: b)
    }

    private func cellRect(_ x: Int, _ y: Int) -> CGRect {
        CGRect(
            x: boardRect.minX + CGFloat(x) * cell, y: CGFloat(y) * cell,
            width: cell, height: cell)
    }

    private func drawWell(_ b: CGRect) {
        // Never fully transparent: macOS passes clicks straight through pixels
        // that are, and then the board couldn't be clicked or dragged.
        NSColor.black.withAlphaComponent(max(Settings.shade, 0.02)).setFill()
        b.fill(using: .sourceOver)

        let grid = NSBezierPath()
        for x in 1..<Engine.columns {
            grid.move(to: CGPoint(x: b.minX + CGFloat(x) * cell, y: b.minY))
            grid.line(to: CGPoint(x: b.minX + CGFloat(x) * cell, y: b.maxY))
        }
        for y in 1..<Engine.visibleRows {
            grid.move(to: CGPoint(x: b.minX, y: CGFloat(y) * cell))
            grid.line(to: CGPoint(x: b.maxX, y: CGFloat(y) * cell))
        }
        grid.lineWidth = 0.5
        NSColor.white.withAlphaComponent(0.07).setStroke()
        grid.stroke()

        // Dark line inside a light one, so the edge shows on any wallpaper.
        NSColor.white.withAlphaComponent(0.3).setStroke()
        let edge = NSBezierPath(rect: b.insetBy(dx: 0.75, dy: 0.75))
        edge.lineWidth = 1
        edge.stroke()
        NSColor.black.withAlphaComponent(0.35).setStroke()
        NSBezierPath(rect: b.insetBy(dx: 2, dy: 2)).stroke()
    }

    /// An octagon: a square with its corners cut off.
    private func cutCorners(_ r: CGRect) -> NSBezierPath {
        let c = r.width * 0.18
        let path = NSBezierPath()
        path.move(to: CGPoint(x: r.minX + c, y: r.minY))
        path.line(to: CGPoint(x: r.maxX - c, y: r.minY))
        path.line(to: CGPoint(x: r.maxX, y: r.minY + c))
        path.line(to: CGPoint(x: r.maxX, y: r.maxY - c))
        path.line(to: CGPoint(x: r.maxX - c, y: r.maxY))
        path.line(to: CGPoint(x: r.minX + c, y: r.maxY))
        path.line(to: CGPoint(x: r.minX, y: r.maxY - c))
        path.line(to: CGPoint(x: r.minX, y: r.minY + c))
        path.close()
        return path
    }

    /// Flat, with a thin light edge to separate neighbours.
    private func drawBlock(_ piece: Piece, in rect: CGRect) {
        let path = cutCorners(rect.insetBy(dx: 1, dy: 1))
        Self.colors[piece]!.setFill()
        path.fill()
        path.lineWidth = 1
        NSColor.white.withAlphaComponent(0.4).setStroke()
        path.stroke()
    }

    private func drawGhost(_ piece: Piece, in rect: CGRect) {
        let path = cutCorners(rect.insetBy(dx: 2, dy: 2))
        NSColor.black.withAlphaComponent(0.2).setFill()
        path.fill()
        path.lineWidth = 1
        NSColor.white.withAlphaComponent(0.6).setStroke()
        path.stroke()
    }

    private func drawPanel() {
        let gap = cell * 0.4
        let width = cell * BoardPlacement.panelColumns - gap
        let x = placement.panelOnRight ? boardRect.maxX + gap : 0
        func box(top: CGFloat, height: CGFloat) -> CGRect {
            CGRect(x: x, y: bounds.maxY - (top + height) * cell, width: width, height: height * cell)
        }

        let next = box(top: 0, height: 9.2)
        drawBox(next, label: "NEXT")
        for (i, piece) in engine.queue.prefix(Engine.previewCount).enumerated() {
            let y = next.maxY - cell * (2.5 + CGFloat(i) * 2.6)
            drawIcon(piece, centre: CGPoint(x: next.midX, y: y), alpha: 0.8)
        }

        let hold = box(top: 9.6, height: 3.8)
        drawBox(hold, label: "HOLD")
        if let piece = engine.held {
            drawIcon(
                piece, centre: CGPoint(x: hold.midX, y: hold.maxY - cell * 2.3),
                alpha: engine.canHold ? 0.8 : 0.35)
        }

        let stats = box(top: 13.8, height: 6.2)
        drawBox(stats, label: nil)
        let best = max(Settings.best, engine.score)
        let rows = [
            ("SCORE", engine.score), ("BEST", best), ("LEVEL", engine.level), ("LINES", engine.lines),
        ]
        for (i, row) in rows.enumerated() {
            let y = stats.maxY - cell * (1.45 * CGFloat(i) + 0.4)
            text(row.0, size: 0.42, alpha: 0.75, x: stats.minX + cell * 0.35, top: y)
            text("\(row.1)", size: 0.6, weight: .semibold, x: stats.minX + cell * 0.35, top: y - cell * 0.45)
        }
    }

    private func drawBox(_ rect: CGRect, label: String?) {
        // Mid grey: solid enough to read over text, softer than black on a white page.
        NSColor(white: 0.38, alpha: 0.78).setFill()
        NSBezierPath(roundedRect: rect, xRadius: cell * 0.3, yRadius: cell * 0.3).fill()
        if let label {
            text(label, size: 0.45, alpha: 0.75, x: rect.minX + cell * 0.35, top: rect.maxY - cell * 0.35)
        }
    }

    private func drawIcon(_ piece: Piece, centre: CGPoint, alpha: CGFloat) {
        let size = cell * 0.8
        let cells = piece.cells
        let xs = cells.map(\.x), ys = cells.map(\.y)
        let midX = CGFloat(xs.min()! + xs.max()! + 1) / 2
        let midY = CGFloat(ys.min()! + ys.max()! + 1) / 2
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.setAlpha(alpha)
        for c in cells {
            drawBlock(
                piece,
                in: CGRect(
                    x: centre.x + (CGFloat(c.x) - midX) * size,
                    y: centre.y + (CGFloat(c.y) - midY) * size, width: size, height: size))
        }
        context.restoreGState()
    }

    private func drawMessage(in b: CGRect) {
        let title: String, hint: String
        switch phase {
        case .playing: return
        case .ready: (title, hint) = ("Deskfall", "Click or press Space to play")
        case .paused: (title, hint) = ("Paused", "Click or press Space to resume")
        case .over: (title, hint) = ("Game Over", "Click or press Space to replay")
        }
        let band = CGRect(x: b.minX, y: b.midY - cell * 2, width: b.width, height: cell * 4)
        NSColor.black.withAlphaComponent(0.65).setFill()
        band.fill(using: .sourceOver)
        text(title, size: 0.9, weight: .semibold, centre: band.midX, top: band.maxY - cell * 0.5)
        text(hint, size: 0.5, centre: band.midX, top: band.maxY - cell * 2.05)
        text("Drag to move the board", size: 0.45, alpha: 0.7, centre: band.midX, top: band.maxY - cell * 2.85)
    }

    /// Sizes are in cells, so everything scales with the board.
    private func text(
        _ string: String, size: CGFloat, weight: NSFont.Weight = .medium, alpha: CGFloat = 1,
        x: CGFloat = 0, centre: CGFloat? = nil, top: CGFloat
    ) {
        let base = NSFont.systemFont(ofSize: size * cell, weight: weight)
        let font = base.fontDescriptor.withDesign(.rounded)
            .flatMap { NSFont(descriptor: $0, size: 0) } ?? base
        let line = NSAttributedString(
            string: string,
            attributes: [.font: font, .foregroundColor: NSColor.white.withAlphaComponent(alpha)])
        let s = line.size()
        line.draw(at: CGPoint(x: centre.map { $0 - s.width / 2 } ?? x, y: top - s.height))
    }
}
