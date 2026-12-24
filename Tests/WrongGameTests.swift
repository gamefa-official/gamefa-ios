import XCTest
@testable import VITranslator

/// 1.0.6 (owner 2026-12-24): the server says which game is really played.
final class WrongGameTests: XCTestCase {
    func testRead() {
        let w = WrongGame.read(#"{"game":"rdr2","name":"Red Dead Redemption 2","asked":"gta6","text":"به نظر می‌رسد …"}"#)
        XCTAssertEqual(w?.game, "rdr2"); XCTAssertEqual(w?.asked, "gta6"); XCTAssertEqual(w?.id, "gta6>rdr2")
        // the game fits, or half an answer: nothing shown
        for s in ["", "{}", "null", #"{"game":"gta6","asked":"gta6","text":"x"}"#, #"{"game":"rdr2","asked":"gta6"}"#] { XCTAssertNil(WrongGame.read(s)) }
    }

    func testPersianCount() {
        XCTAssertEqual(PickSheet.fa(11), "۱۱"); XCTAssertEqual(PickSheet.fa(8), "۸")
    }
}
