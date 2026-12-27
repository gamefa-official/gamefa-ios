import XCTest
@testable import VITranslator

/** F284 (support #1847): the answers to choose from and the papers, on the subtitle-only screen too */
final class DocumentTests: XCTestCase {
    func testTheAnswersAndTheSameEverywhere() {
        let j = #"{"help":{"look":"answers","doc":[{"t":["قبول می‌کنم."]},{"t":["نه،","راه خودم را می‌روم."]},{"t":["Not yet here"]}]}}"#
        XCTAssertEqual(LiveFull.document(j), ["• قبول می‌کنم.", "• نه، راه خودم را می‌روم."])
        XCTAssertEqual(LiveFull.document(#"{"help":{"look":"page","doc":[{"t":["گزارش"],"title":true}]}}"#), ["گزارش"])
        for x in ["", "{}", #"{"help":null}"#, #"{"help":{"ar":"x"}}"#] { XCTAssertEqual(LiveFull.document(x), []) }
    }
}
