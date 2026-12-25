import XCTest
@testable import VITranslator

/** Which version may still be used, by the server's min.json. */
final class ForceTests: XCTestCase {
    func testOlder() {
        XCTAssertTrue(Force.older("1.0.9", than: "1.0.15"))
        XCTAssertFalse(Force.older("1.0.15", than: "1.0.15"))
        XCTAssertFalse(Force.older("1.1", than: "1.0.15"))
    }

    func testLeast() {
        let min: [String: Any] = ["android": "0.6.61", "ios": "1.0.16"]
        XCTAssertEqual(Force.least(min, newest: "1.0.16"), "1.0.16")
        // never above what there is to install
        XCTAssertEqual(Force.least(min, newest: "1.0.15"), "1.0.15")
        XCTAssertEqual(Force.least(["android": "0.6.61"], newest: "1.0.16"), "0.0.0")
        // no answer: the last one stands
        XCTAssertNil(Force.least(min, newest: nil))
        XCTAssertNil(Force.least(["ok": false], newest: "1.0.16"))
    }

    func testLocked() {
        XCTAssertTrue(Force.locked("1.0.15", "1.0.16"))
        XCTAssertFalse(Force.locked("1.0.16", "1.0.16"))
        XCTAssertFalse(Force.locked("1.0.16", "0.0.0"))
    }
}
