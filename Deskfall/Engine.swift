import Foundation

struct Cell: Hashable {
    var x: Int
    var y: Int
}

enum Piece: Int, CaseIterable {
    case i, o, t, s, z, j, l

    /// Cells around the rotation centre in spawn orientation, y pointing up.
    var cells: [Cell] {
        let c: [(Int, Int)]
        switch self {
        case .i: c = [(-1, 0), (0, 0), (1, 0), (2, 0)]
        case .o: c = [(0, 0), (1, 0), (0, 1), (1, 1)]
        case .t: c = [(-1, 0), (0, 0), (1, 0), (0, 1)]
        case .s: c = [(-1, 0), (0, 0), (0, 1), (1, 1)]
        case .z: c = [(-1, 1), (0, 1), (0, 0), (1, 0)]
        case .j: c = [(-1, 1), (-1, 0), (0, 0), (1, 0)]
        case .l: c = [(1, 1), (-1, 0), (0, 0), (1, 0)]
        }
        return c.map { Cell(x: $0.0, y: $0.1) }
    }

    /// Super Rotation System offsets, indexed by orientation. The wall kicks for
    /// a turn are offsets[from] - offsets[to], tried in order.
    var offsets: [[(Int, Int)]] {
        if self == .i {
            return [
                [(0, 0), (-1, 0), (2, 0), (-1, 0), (2, 0)],
                [(-1, 0), (0, 0), (0, 0), (0, 1), (0, -2)],
                [(-1, 1), (1, 1), (-2, 1), (1, 0), (-2, 0)],
                [(0, 1), (0, 1), (0, 1), (0, -1), (0, 2)],
            ]
        }
        let none = Array(repeating: (0, 0), count: 5)
        return [
            none,
            [(0, 0), (1, 0), (1, -1), (0, 2), (1, 2)],
            none,
            [(0, 0), (-1, 0), (-1, -1), (0, 2), (-1, 2)],
        ]
    }
}

struct ActivePiece: Equatable {
    var piece: Piece
    var x: Int
    var y: Int
    var rotation = 0

    var cells: [Cell] {
        piece.cells.map { c in
            var c = c
            for _ in 0..<rotation { c = Cell(x: c.y, y: -c.x) }
            return Cell(x: c.x + x, y: c.y + y)
        }
    }

    func moved(_ dx: Int, _ dy: Int) -> ActivePiece {
        var p = self
        p.x += dx
        p.y += dy
        return p
    }
}

/// Small seedable generator, so tests can replay a game.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// The rules of the game. Knows nothing about windows, keys or drawing.
struct Engine {
    static let columns = 10
    static let visibleRows = 20
    static let totalRows = 24  // hidden rows above the well, where pieces spawn
    static let lockDelay = 0.5
    static let maxLockResets = 15
    static let previewCount = 3

    /// grid[y][x], row 0 at the bottom.
    var grid = [[Piece?]](
        repeating: Array(repeating: nil, count: columns), count: totalRows)
    private(set) var active: ActivePiece
    private(set) var queue: [Piece] = []
    private(set) var held: Piece?
    private(set) var canHold = true
    private(set) var score = 0
    private(set) var lines = 0
    private(set) var isOver = false
    /// Row indices removed by the latest lock, as they were before removal.
    private(set) var lastCleared: [Int] = []
    /// Goes up by one for each locked piece.
    private(set) var locks = 0
    var softDropping = false {
        // Time already waited at the slow speed is worth many rows at the fast
        // one. Without this cap, pressing down would drop the piece in one jump.
        didSet { fallTimer = min(fallTimer, fallInterval) }
    }

    private var rng: SplitMix64
    private var fallTimer = 0.0
    private var lockTimer = 0.0
    private var lockResets = 0
    private var lowestY = 0
    private var combo = -1
    private var backToBack = false

    var level: Int { lines / 10 + 1 }

    /// Seconds per row: the standard curve, 1 s at level 1 and speeding up.
    var fallInterval: Double {
        let l = Double(min(level, 20) - 1)
        let normal = pow(0.8 - l * 0.007, l)
        return softDropping ? min(normal, max(normal / 20, 0.005)) : normal
    }

    init(seed: UInt64 = .random(in: .min ... .max)) {
        rng = SplitMix64(state: seed)
        active = ActivePiece(piece: .t, x: 4, y: 20)
        spawn(nextFromQueue())
    }

    // MARK: Queries

    func fits(_ p: ActivePiece) -> Bool {
        p.cells.allSatisfy { c in
            (0..<Self.columns).contains(c.x) && (0..<Self.totalRows).contains(c.y)
                && grid[c.y][c.x] == nil
        }
    }

    var ghost: ActivePiece {
        var p = active
        while fits(p.moved(0, -1)) { p.y -= 1 }
        return p
    }

    // MARK: Moves

    @discardableResult
    mutating func move(_ dx: Int) -> Bool {
        guard !isOver, fits(active.moved(dx, 0)) else { return false }
        active.x += dx
        resetLockDelay()
        return true
    }

    @discardableResult
    mutating func rotate(clockwise: Bool) -> Bool {
        guard !isOver, active.piece != .o else { return false }
        let from = active.rotation
        let to = (from + (clockwise ? 1 : 3)) % 4
        let table = active.piece.offsets
        for (a, b) in zip(table[from], table[to]) {
            var p = active.moved(a.0 - b.0, a.1 - b.1)
            p.rotation = to
            if fits(p) {
                active = p
                resetLockDelay()
                noteLowest()
                return true
            }
        }
        return false
    }

    mutating func hardDrop() {
        guard !isOver else { return }
        let target = ghost
        score += 2 * (active.y - target.y)
        active = target
        lock()
    }

    mutating func hold() {
        guard !isOver, canHold else { return }
        let swapped = held
        held = active.piece
        spawn(swapped ?? nextFromQueue())
        canHold = false
    }

    /// Advances time. Returns true if anything visible changed.
    @discardableResult
    mutating func update(_ dt: Double) -> Bool {
        guard !isOver else { return false }
        var changed = false
        fallTimer += dt
        while fallTimer >= fallInterval, fits(active.moved(0, -1)) {
            fallTimer -= fallInterval
            active.y -= 1
            if softDropping { score += 1 }
            noteLowest()
            changed = true
        }
        if fits(active.moved(0, -1)) {
            lockTimer = 0
        } else {
            fallTimer = 0
            lockTimer += dt
            if lockTimer >= Self.lockDelay {
                lock()
                changed = true
            }
        }
        return changed
    }

    // MARK: Internals

    /// Moving or turning a landed piece buys more time, but only so often:
    /// otherwise you could spin a piece forever.
    private mutating func resetLockDelay() {
        guard lockTimer > 0, lockResets < Self.maxLockResets else { return }
        lockTimer = 0
        lockResets += 1
    }

    private mutating func noteLowest() {
        guard active.y < lowestY else { return }
        lowestY = active.y
        lockTimer = 0
        lockResets = 0
    }

    private mutating func lock() {
        let cells = active.cells
        for c in cells { grid[c.y][c.x] = active.piece }
        locks += 1
        lastCleared = grid.indices.filter { grid[$0].allSatisfy { $0 != nil } }
        if lastCleared.isEmpty {
            combo = -1
            if cells.allSatisfy({ $0.y >= Self.visibleRows }) {
                isOver = true
                return
            }
        } else {
            clearRows()
        }
        canHold = true
        spawn(nextFromQueue())
    }

    private mutating func clearRows() {
        let count = lastCleared.count
        combo += 1
        var points = [0, 100, 300, 500, 800][count] * level
        if count == 4 && backToBack { points = points * 3 / 2 }
        backToBack = count == 4
        score += points + 50 * combo * level
        lines += count

        let gone = Set(lastCleared)
        grid = grid.indices.filter { !gone.contains($0) }.map { grid[$0] }
        while grid.count < Self.totalRows {
            grid.append(Array(repeating: nil, count: Self.columns))
        }
    }

    /// "7-bag": shuffle one of each piece, deal them all, repeat.
    private mutating func nextFromQueue() -> Piece {
        while queue.count <= Self.previewCount {
            queue += Piece.allCases.shuffled(using: &rng)
        }
        return queue.removeFirst()
    }

    mutating func spawn(_ piece: Piece) {
        active = ActivePiece(piece: piece, x: 4, y: Self.visibleRows)
        fallTimer = 0
        lockTimer = 0
        lockResets = 0
        if !fits(active) {
            isOver = true
        } else if fits(active.moved(0, -1)) {
            active.y -= 1  // show up straight away
        }
        lowestY = active.y
    }
}
