import AppKit

enum Settings {
    private static let store = UserDefaults.standard

    static func registerDefaults() {
        store.register(defaults: ["shade": 0.15, "hideOtherApps": true, "onTop": true])
    }

    /// How much the wallpaper is darkened inside the play area, 0 to 1.
    static var shade: Double {
        get { store.double(forKey: "shade") }
        set { store.set(newValue, forKey: "shade") }
    }

    /// Float above other windows, or sit on the desktop underneath them.
    static var onTop: Bool {
        get { store.bool(forKey: "onTop") }
        set { store.set(newValue, forKey: "onTop") }
    }

    /// Only matters on the desktop: nothing can cover a floating game.
    static var hideOtherApps: Bool {
        get { store.bool(forKey: "hideOtherApps") }
        set { store.set(newValue, forKey: "hideOtherApps") }
    }

    static var best: Int {
        get { store.integer(forKey: "best") }
        set { store.set(newValue, forKey: "best") }
    }

    /// The saved play area, refitted in case the displays changed.
    static var placement: BoardPlacement? {
        get {
            let cell = store.double(forKey: "boardCell")
            guard cell > 0 else { return nil }
            let origin = CGPoint(
                x: store.double(forKey: "boardX"), y: store.double(forKey: "boardY"))
            let centre = CGPoint(x: origin.x + cell * 5, y: origin.y + cell * 10)
            guard let screen = NSScreen.containing(centre) else { return nil }
            return BoardPlacement(origin: origin, cell: cell, in: screen.visibleFrame)
        }
        set {
            guard let p = newValue else { return }
            store.set(p.origin.x, forKey: "boardX")
            store.set(p.origin.y, forKey: "boardY")
            store.set(p.cell, forKey: "boardCell")
        }
    }
}

extension NSScreen {
    static func containing(_ point: CGPoint) -> NSScreen? {
        screens.first { $0.frame.contains(point) } ?? main ?? screens.first
    }
}
