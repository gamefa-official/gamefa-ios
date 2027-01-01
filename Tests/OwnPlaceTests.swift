import XCTest
@testable import VITranslator

/// F310: only a place that misses the game's subtitles is told.
final class OwnPlaceTests: XCTestCase {
    private func at(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ on: Bool = true) -> NSArray {
        [["id": "subtitles", "x": x, "y": y, "w": w, "h": h, "enabled": on] as NSDictionary] as NSArray
    }

    func testLost() {
        let rdr = at(0.12, 0.765, 0.76, 0.145)
        XCTAssertFalse(OwnPlace.lost(rdr, rdr))
        XCTAssertFalse(OwnPlace.lost(at(0.2, 0.79, 0.6, 0.12), rdr))
        XCTAssertFalse(OwnPlace.lost(at(0, 0, 1, 1), rdr))
        XCTAssertTrue(OwnPlace.lost(at(0.12, 0.32, 0.76, 0.145), rdr))
        XCTAssertTrue(OwnPlace.lost(at(0, 0.765, 0.3, 0.145), rdr))
        XCTAssertTrue(OwnPlace.lost(at(0.12, 0.765, 0.76, 0.145, false), rdr))
        XCTAssertTrue(OwnPlace.lost([] as NSArray, rdr))
        XCTAssertFalse(OwnPlace.lost(rdr, [] as NSArray))
    }
}
