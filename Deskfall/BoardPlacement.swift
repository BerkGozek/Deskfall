import Foundation

/// Which part of the desktop the game occupies. Pure geometry, in screen points.
struct BoardPlacement: Equatable {
    static let columns: CGFloat = 10
    static let rows: CGFloat = 20
    static let panelColumns: CGFloat = 5  // side panel, gap included
    static let minCell: CGFloat = 16

    var origin: CGPoint
    var cell: CGFloat
    var panelOnRight = true

    var board: CGRect {
        CGRect(x: origin.x, y: origin.y, width: cell * Self.columns, height: cell * Self.rows)
    }

    var window: CGRect {
        let w = cell * Self.panelColumns
        return CGRect(
            x: panelOnRight ? board.minX : board.minX - w, y: board.minY,
            width: board.width + w, height: board.height)
    }

    /// Sizes and nudges the board so that it and its side panel fit in `area`.
    /// The panel goes on the right, or on the left when there's no room there.
    init(origin: CGPoint, cell: CGFloat, in area: CGRect) {
        let largest = min(
            area.width / (Self.columns + Self.panelColumns), area.height / Self.rows)
        self.cell = min(max(cell, Self.minCell), largest).rounded(.down)
        self.origin = CGPoint(x: origin.x.rounded(), y: origin.y.rounded())

        let panel = self.cell * Self.panelColumns
        self.origin.x = min(max(self.origin.x, area.minX), area.maxX - board.width)
        self.origin.y = min(max(self.origin.y, area.minY), area.maxY - board.height)
        if board.maxX + panel <= area.maxX {
            panelOnRight = true
        } else if board.minX - panel >= area.minX {
            panelOnRight = false
        } else {
            panelOnRight = true
            self.origin.x = area.maxX - panel - board.width
        }
    }

    /// The board described by a mouse drag: anchored at the corner where it began.
    init(dragFrom a: CGPoint, to b: CGPoint, in area: CGRect) {
        let largest = min(
            area.width / (Self.columns + Self.panelColumns), area.height / Self.rows)
        let wanted = max(abs(b.x - a.x) / Self.columns, abs(b.y - a.y) / Self.rows)
        let cell = min(max(wanted, Self.minCell), largest).rounded(.down)
        self.init(
            origin: CGPoint(
                x: b.x >= a.x ? a.x : a.x - cell * Self.columns,
                y: b.y >= a.y ? a.y : a.y - cell * Self.rows),
            cell: cell, in: area)
    }

    static func standard(in area: CGRect) -> BoardPlacement {
        let cell = (area.height * 0.75 / rows).rounded(.down)
        return BoardPlacement(
            origin: CGPoint(
                x: area.midX - cell * (columns + panelColumns) / 2,
                y: area.midY - cell * rows / 2),
            cell: cell, in: area)
    }
}
