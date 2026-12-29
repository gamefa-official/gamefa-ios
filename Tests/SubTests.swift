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

    func testRunningSubscription() {
        let now = 1_800_000_000.0, until = now + 180 * 86400
        let l = Sub.mine(["mine": ["plan": "۶ ماهه", "price": 500_000, "paid_at": now - 7200, "start": now]], until, now) { String(Int($0)) }
        XCTAssertEqual(l.map { $0.0 }, ["مدت", "مبلغ", "تاریخ واریز", "شروع اشتراک", "پایان اشتراک", "باقی‌مانده"])
        XCTAssertEqual(l.map { $0.1 }, ["۶ ماهه", "۵۰۰٬۰۰۰ تومان", String(Int(now - 7200)), String(Int(now)), String(Int(until)), "۱۸۰ روز"])
        // (given by the owner, or the server not reached: only the end)
        XCTAssertEqual(Sub.mine(["number": 219_872], now + 60, now) { _ in "" }.last?.1, "219872")
        XCTAssertEqual(Sub.mine([:], now + 60, now) { _ in "" }.map { $0.0 }, ["پایان اشتراک", "باقی‌مانده"])
    }

    /** F219: "log in first" beside the plan: the login had ended, another phone had taken its place */
    func testLoginThatEnded() {
        XCTAssertEqual(Sub.gone(403, ["error": "e", "gone": ["kind": "phone", "moved": true, "text": "روی یک موبایل دیگر"]]), "روی یک موبایل دیگر")
        // a server from before gtr 0.74.0
        XCTAssertTrue(Sub.gone(403, ["ok": false])!.contains("دوباره"))
        // the CDN's or the network's own page, and every other answer: no word on the login
        XCTAssertNil(Sub.gone(403, [:])); XCTAssertNil(Sub.gone(402, ["error": "e"])); XCTAssertNil(Sub.gone(200, ["ok": true])); XCTAssertNil(Sub.gone(0, [:]))
    }

    func testNumbers() {
        XCTAssertEqual(Sub.money(500_000), "۵۰۰٬۰۰۰")
        XCTAssertEqual(Sub.money(5_000_000), "۵٬۰۰۰٬۰۰۰")
        XCTAssertEqual(Sub.money(90), "۹۰")
        XCTAssertEqual(Sub.fours("6037991234567893"), "6037 9912 3456 7893")
    }
}
