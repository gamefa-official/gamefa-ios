import XCTest
@testable import VITranslator

/** Who may translate, by the server's word on the subscription. */
final class SubTests: XCTestCase {
    func testWhoMayTranslate() {
        let now = 1_800_000_000.0
        func of(_ c: Int, _ j: [String: Any]) -> Sub.State? { Sub.of(c, j, now) }
        let bought = of(200, ["ok": true, "required": true, "until": now + 180 * 86400, "trial": 0, "offline_days": 14])!
        XCTAssertTrue(bought.active(now) && bought.open && !bought.free)
        XCTAssertFalse(of(200, ["ok": true, "required": true, "until": 0])!.active(now))
        XCTAssertTrue(of(200, ["ok": true, "required": false, "until": 0])!.active(now))
        XCTAssertTrue(of(404, ["ok": false])!.active(now))
        // no answer, or the network's own error: nothing said
        XCTAssertNil(of(0, [:])); XCTAssertNil(of(404, [:])); XCTAssertNil(of(502, [:])); XCTAssertNil(of(403, ["ok": false]))
        // it ends by itself; the last answer holds for some days; the clock put back does not help
        XCTAssertTrue(bought.active(now + 13 * 86400))
        XCTAssertFalse(bought.active(now + 15 * 86400))
        XCTAssertFalse(bought.active(now - 3 * 86400))
        var hours = bought
        hours.until = now + 3600
        XCTAssertTrue(hours.active(now + 3500)); XCTAssertFalse(hours.active(now + 3700))
    }

    func testNumbers() {
        XCTAssertEqual(Sub.money(500_000), "۵۰۰٬۰۰۰")
        XCTAssertEqual(Sub.money(5_000_000), "۵٬۰۰۰٬۰۰۰")
        XCTAssertEqual(Sub.money(90), "۹۰")
        XCTAssertEqual(Sub.fours("6037991234567893"), "6037 9912 3456 7893")
    }
}
