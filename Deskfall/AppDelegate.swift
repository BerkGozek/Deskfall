import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var window: GameWindow!
    private var view: GameView!
    private var picker: AreaPicker?
    private let revealer = DesktopRevealer()
    private var killSignals: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        Settings.registerDefaults()
        buildMenus()
        quitCleanlyWhenKilled()

        let saved = Settings.placement
        let area = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? CGRect(x: 0, y: 0, width: 1280, height: 720)
        view = GameView(placement: saved ?? .standard(in: area))
        view.onMove = { [weak self] origin in self?.moveBoard(to: origin) }
        view.onPlay = { [weak self] in self?.uncoverBoard() }
        window = GameWindow(contentView: view)
        window.onTop = Settings.onTop
        window.makeFirstResponder(view)

        if saved == nil {
            chooseArea(nil)
        } else {
            show(view.placement)
        }
    }

    // Floating on top, the game never hides anything. On the desktop, starting to play hides whatever covers the
    // board, and switching away pauses and gives you those windows back.

    private func uncoverBoard() {
        if !Settings.onTop, Settings.hideOtherApps { revealer.reveal(view.placement.window) }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if picker == nil { window?.makeKeyAndOrderFront(nil) }
    }

    func applicationDidResignActive(_ notification: Notification) {
        picker?.cancel()
        view?.pause()
        revealer.restore()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if view.engine.score > Settings.best { Settings.best = view.engine.score }
        revealer.restore()
    }

    /// By default `kill` or Ctrl-C ends the app on the spot, which would leave
    /// the other apps hidden. Turn those into a normal quit.
    private func quitCleanlyWhenKilled() {
        for number in [SIGTERM, SIGINT] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            source.resume()
            killSignals.append(source)
        }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        picker?.cancel()
        view.pause()
        moveBoard(to: view.placement.origin)
    }

    // MARK: Board position

    private func show(_ placement: BoardPlacement) {
        view.placement = placement
        Settings.placement = placement
        window.setFrame(placement.window, display: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func moveBoard(to origin: CGPoint) {
        var board = view.placement.board
        board.origin = origin
        let centre = CGPoint(x: board.midX, y: board.midY)
        guard let screen = NSScreen.containing(centre) else { return }
        show(BoardPlacement(origin: origin, cell: view.placement.cell, in: screen.visibleFrame))
    }

    // MARK: Menu actions

    @objc func chooseArea(_ sender: Any?) {
        guard picker == nil else { return }
        view.pause()
        window.orderOut(nil)
        picker = AreaPicker { [weak self] choice in
            guard let self else { return }
            picker = nil
            show(choice ?? view.placement)
        }
    }

    @objc func newGame(_ sender: Any?) { view.newGame() }
    @objc func togglePause(_ sender: Any?) { view.togglePause() }

    @objc func setShade(_ sender: NSMenuItem) {
        Settings.shade = Double(sender.tag) / 100
        view.needsDisplay = true
    }

    @objc func toggleOnTop(_ sender: Any?) {
        Settings.onTop.toggle()
        window.onTop = Settings.onTop
        if Settings.onTop {
            revealer.restore()
        } else if view.phase == .playing {
            uncoverBoard()
        }
        window.makeKeyAndOrderFront(nil)
    }

    @objc func toggleHideOtherApps(_ sender: Any?) {
        Settings.hideOtherApps.toggle()
        if !Settings.hideOtherApps {
            revealer.restore()
        } else if view.phase == .playing {
            uncoverBoard()
        }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(newGame), #selector(chooseArea):
            return picker == nil
        case #selector(togglePause):
            item.title = view.phase == .playing ? "Pause" : "Play"
            return picker == nil
        case #selector(setShade):
            item.state = Int((Settings.shade * 100).rounded()) == item.tag ? .on : .off
        case #selector(toggleOnTop):
            item.state = Settings.onTop ? .on : .off
        case #selector(toggleHideOtherApps):
            item.state = Settings.hideOtherApps ? .on : .off
            return !Settings.onTop
        default: break
        }
        return true
    }

    private func buildMenus() {
        let main = NSMenu()
        func menu(_ title: String, _ items: [NSMenuItem]) {
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            let holder = NSMenuItem()
            holder.submenu = menu
            main.addItem(holder)
        }
        func item(_ title: String, _ action: Selector, _ key: String = "", tag: Int = 0) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.tag = tag
            return item
        }

        menu("Deskfall", [
            item("About Deskfall", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("Hide Deskfall", #selector(NSApplication.hide(_:)), "h"),
            item("Quit Deskfall", #selector(NSApplication.terminate(_:)), "q"),
        ])
        menu("Game", [
            item("New Game", #selector(newGame), "n"),
            item("Pause", #selector(togglePause), "p"),
            .separator(),
            item("Choose Play Area…", #selector(chooseArea), "e"),
        ])
        menu("View", [
            item("Keep on Top of Windows", #selector(toggleOnTop), "t"),
            .separator(),
            .sectionHeader(title: "Background Shade"),
            item("None", #selector(setShade), tag: 0),
            item("Light", #selector(setShade), tag: 15),
            item("Dark", #selector(setShade), tag: 45),
            .separator(),
            item("Hide Apps Covering the Board", #selector(toggleHideOtherApps)),
        ])
        NSApp.mainMenu = main
    }
}
