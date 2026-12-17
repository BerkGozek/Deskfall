import XCTest

final class EngineTests: XCTestCase {
    private func engine(with piece: Piece) -> Engine {
        var e = Engine(seed: 1)
        e.spawn(piece)
        return e
    }

    func testEveryBagHasOneOfEachPiece() {
        var e = Engine(seed: 42)
        var dealt: [Piece] = []
        for _ in 0..<14 {
            dealt.append(e.active.piece)
            e.grid = Engine(seed: 0).grid
            e.hardDrop()
        }
        XCTAssertEqual(Set(dealt[0..<7]).count, 7)
        XCTAssertEqual(Set(dealt[7..<14]).count, 7)
    }

    func testFourTurnsReturnToStart() {
        for piece in Piece.allCases {
            for clockwise in [true, false] {
                var e = engine(with: piece)
                for _ in 0..<60 { e.update(0.1) }  // get clear of the ceiling
                let start = e.active
                for _ in 0..<4 { e.rotate(clockwise: clockwise) }
                XCTAssertEqual(Set(e.active.cells), Set(start.cells), "\(piece)")
            }
        }
    }

    func testVerticalIKicksOffTheWall() {
        var e = engine(with: .i)
        for _ in 0..<50 { e.update(0.1) }
        XCTAssertTrue(e.rotate(clockwise: true))
        while e.move(-1) {}
        XCTAssertEqual(e.active.cells.map(\.x), [0, 0, 0, 0])
        XCTAssertTrue(e.rotate(clockwise: true))
        XCTAssertEqual(e.active.cells.map(\.x).sorted(), [0, 1, 2, 3])
    }

    func testFourLineClear() {
        var e = engine(with: .i)
        for y in 0..<4 { for x in 0..<9 { e.grid[y][x] = .o } }
        e.grid[4][0] = .t  // should fall to the floor
        e.rotate(clockwise: true)
        while e.move(1) {}
        let before = e.score
        let fall = e.active.y - e.ghost.y
        e.hardDrop()
        XCTAssertEqual(e.lines, 4)
        XCTAssertEqual(e.lastCleared, [0, 1, 2, 3])
        XCTAssertEqual(e.score - before, 800 + 2 * fall)
        XCTAssertEqual(e.grid[0][0], .t)
        XCTAssertEqual(e.grid.joined().compactMap { $0 }.count, 1)
        XCTAssertEqual(e.grid.count, Engine.totalRows)
    }

    func testHoldWorksOncePerPiece() {
        var e = engine(with: .s)
        e.hold()
        XCTAssertEqual(e.held, .s)
        let current = e.active.piece
        e.hold()
        XCTAssertEqual(e.active.piece, current)
        e.hardDrop()
        e.hold()
        XCTAssertEqual(e.active.piece, .s)
    }

    func testLockDelay() {
        var e = engine(with: .o)
        let locks = e.locks
        while e.active != e.ghost { e.update(0.05) }
        e.update(0.3)
        XCTAssertEqual(e.locks, locks)
        e.move(1)  // buys a fresh half second
        e.update(0.3)
        XCTAssertEqual(e.locks, locks)
        e.update(0.3)
        XCTAssertEqual(e.locks, locks + 1)
    }

    func testWigglingCannotStallForever() {
        var e = engine(with: .o)
        let locks = e.locks
        while e.active != e.ghost { e.update(0.05) }
        for i in 0..<60 where e.locks == locks {
            e.update(0.2)
            e.move(i % 2 == 0 ? 1 : -1)
        }
        XCTAssertEqual(e.locks, locks + 1)
    }

    func testStackingToTheTopEndsTheGame() {
        var e = Engine(seed: 7)
        for _ in 0..<100 where !e.isOver { e.hardDrop() }
        XCTAssertTrue(e.isOver)
        let score = e.score
        e.hardDrop()
        XCTAssertFalse(e.move(1))
        XCTAssertEqual(e.score, score)
    }

    func testGravityGetsFaster() {
        var e = Engine(seed: 1)
        XCTAssertEqual(e.fallInterval, 1, accuracy: 0.001)
        e.softDropping = true
        XCTAssertEqual(e.fallInterval, 0.05, accuracy: 0.001)
    }

    func testPressingDownDoesNotJump() {
        var e = engine(with: .t)
        e.update(0.95)  // almost a full row's wait at level 1
        let y = e.active.y
        e.softDropping = true
        e.update(0.016)
        XCTAssertEqual(e.active.y, y - 1)
    }

    /// Plays random games and checks nothing ever overlaps or leaves the well.
    func testRandomPlayStaysLegal() {
        var rng = SplitMix64(state: 99)
        for seed in 0..<40 {
            var e = Engine(seed: UInt64(seed))
            for _ in 0..<3000 where !e.isOver {
                switch Int.random(in: 0..<7, using: &rng) {
                case 0: e.move(-1)
                case 1: e.move(1)
                case 2: e.rotate(clockwise: true)
                case 3: e.rotate(clockwise: false)
                case 4: e.hardDrop()
                case 5: e.hold()
                default: e.update(0.3)
                }
                if !e.isOver { XCTAssertTrue(e.fits(e.active)) }
                XCTAssertEqual(e.grid.count, Engine.totalRows)
            }
        }
    }
}

final class BoardPlacementTests: XCTestCase {
    let screen = CGRect(x: 0, y: 60, width: 1512, height: 880)

    func testDragInAnyDirectionFitsOnScreen() {
        let points = [
            CGPoint(x: 5, y: 65), CGPoint(x: 1500, y: 930),
            CGPoint(x: 700, y: 400), CGPoint(x: 1500, y: 70), CGPoint(x: 900, y: 900),
        ]
        for a in points {
            for b in points {
                let p = BoardPlacement(dragFrom: a, to: b, in: screen)
                XCTAssertTrue(screen.contains(p.window), "\(a) -> \(b): \(p.window)")
                XCTAssertTrue(p.window.contains(p.board))
                XCTAssertGreaterThanOrEqual(p.cell, BoardPlacement.minCell)
            }
        }
    }

    func testPanelSwitchesSideNearTheRightEdge() {
        let left = BoardPlacement(origin: CGPoint(x: 100, y: 100), cell: 30, in: screen)
        XCTAssertTrue(left.panelOnRight)
        let right = BoardPlacement(origin: CGPoint(x: 1200, y: 100), cell: 30, in: screen)
        XCTAssertFalse(right.panelOnRight)
        XCTAssertEqual(right.board.origin.x, 1200)
    }

    func testTallNarrowScreen() {
        let portrait = CGRect(x: -1080, y: 0, width: 1080, height: 1900)
        let p = BoardPlacement(origin: .zero, cell: 500, in: portrait)
        XCTAssertTrue(portrait.contains(p.window))
    }
}
