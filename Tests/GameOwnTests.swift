import XCTest
@testable import VITranslator

/// F237 (owner 2026-12-25): GTA VI's options only with GTA VI; every game says what it has itself.
final class GameOwnTests: XCTestCase {
    func testEachGameItsOwnMenu() {
        XCTAssertEqual(Cfg.games.filter { GameOwn.switches($0) }, ["gta6"])
        for g in Cfg.games {
            let rows = GameOwn.rows(g)
            XCTAssertEqual(rows.count, 3, g)
            XCTAssertTrue(rows.allSatisfy { !$0.0.isEmpty && !$0.1.isEmpty }, g)
            if g != "gta6" {
                for w in ["پیامک", "مردم خیابان", "هدف مأموریت", "GTA"] { XCTAssertFalse(rows.contains { $0.1.contains(w) }, g + " " + w) }
            }
            if GameOwn.nameless(g) { XCTAssertFalse(GameOwn.setup(g).contains("Speaker"), g) }
        }
    }
}
