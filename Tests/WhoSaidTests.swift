import XCTest
@testable import VITranslator

/// F299 (#1918, #1934, #1938): the name stands on the first line of a turn only
final class WhoSaidTests: XCTestCase {
    func testALineWithoutANameIsTheLastSpeakers() {
        var w = WhoSaid()
        let t = Date()
        XCTAssertEqual(w.named("tlou2", "Ellie: Exactly.", t), "Ellie: Exactly.")
        XCTAssertEqual(w.named("tlou2", "> These guys were just killed.", t.addingTimeInterval(1)), "Ellie: These guys were just killed.")
        XCTAssertEqual(w.named("tlou2", "Options", t.addingTimeInterval(60)), "Options")
        _ = w.named("gta6", "Lucia: Go.", t)
        XCTAssertEqual(w.named("gta6", "Now.", t), "Now.")
    }
}
