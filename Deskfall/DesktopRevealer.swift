import AppKit

/// Hides the apps whose windows cover the board, then brings back exactly the
/// ones it hid. Everything else is left alone.
final class DesktopRevealer {
    private var hiddenByUs: [NSRunningApplication] = []

    func reveal(_ board: CGRect) {
        let covering = Self.processesCovering(board)
        for app in NSWorkspace.shared.runningApplications
        where covering.contains(app.processIdentifier) && app.activationPolicy == .regular
            && !app.isHidden && app != .current
        {
            // hide() and unhide() return false on macOS 26 even when they work,
            // so the result can't decide what gets restored later.
            app.hide()
            if !hiddenByUs.contains(app) { hiddenByUs.append(app) }
        }
    }

    func restore() {
        for app in hiddenByUs where !app.isTerminated { app.unhide() }
        hiddenByUs = []
    }

    /// Apps with an ordinary window over `rect`, given in AppKit screen points.
    /// Window positions are available without Screen Recording permission.
    static func processesCovering(_ rect: CGRect) -> Set<pid_t> {
        guard let primary = NSScreen.screens.first,
            let windows = CGWindowListCopyWindowInfo(
                [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[CFString: Any]]
        else { return [] }
        // The window list measures y down from the top of the primary display.
        let target = CGRect(
            x: rect.minX, y: primary.frame.maxY - rect.maxY,
            width: rect.width, height: rect.height)
        var result: Set<pid_t> = []
        for window in windows {
            guard window[kCGWindowLayer] as? Int == 0,
                let pid = window[kCGWindowOwnerPID] as? pid_t,
                let bounds = window[kCGWindowBounds] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds),
                frame.intersects(target)
            else { continue }
            result.insert(pid)
        }
        return result
    }
}
