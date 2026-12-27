import XCTest
@testable import VITranslator

/// F254 on the iPhone: the lines kept, the words of a line, the practice, the server's answers.
final class GameHelpTests: XCTestCase {
    func testEachLineKeptOnceTheFullerOne() {
        var l: [SeenLine] = []
        Story.put(&l, "Lucia: Let's meet at the marina before", "لوسیا: بیا قبل از", 0)
        Story.put(&l, "Lucia: Let's meet at the marina before the storm.", "لوسیا: بیا قبل از طوفان همو ببینیم.", 1)
        Story.put(&l, "Jason: I will bring the car.", "جیسون: من ماشین رو میارم.", 3)
        Story.put(&l, "Jason: I will bring the car.", "جیسون: من ماشین رو میارم.", 5)
        XCTAssertEqual(l.map { $0.en }, ["Lucia: Let's meet at the marina before the storm.", "Jason: I will bring the car."])
        // said again much later: a line of its own
        Story.put(&l, "Jason: I will bring the car.", "جیسون: من ماشین رو میارم.", 100)
        XCTAssertEqual(l.count, 3)
        for i in 0..<500 { Story.put(&l, "Line number \(i) of a long evening \(i * 7)", "جملهٔ \(i)", Double(200 + i * 70)) }
        XCTAssertEqual(l.count, Story.max)
    }

    func testTheWordsOfALine() {
        let p = Words.pieces("Lucia: Don't be late, Jason!")
        XCTAssertEqual(p.filter { $0.word }.map { $0.text }, ["Don't", "be", "late", "Jason"])
        XCTAssertEqual(p.map { $0.text }.joined(), "Lucia: Don't be late, Jason!")
        XCTAssertTrue(Words.pieces("").isEmpty)
    }

    func testTheLeastKnownFirst() {
        let l = (0..<15).map { KeptWord(base: "w\($0)", kind: "", fa: "", en: "", tr: "", known: $0) }
        XCTAssertEqual(Words.lesson(l).map { $0.known }, Array(0..<10))
    }

    func testTheServersOwnWords() {
        XCTAssertEqual(HelpAsk.read(200, ["text": "برو"]).answer?["text"] as? String, "برو")
        XCTAssertEqual(HelpAsk.read(429, ["error": "بعدی از ساعت ۱۸:۰۰"]).why, "بعدی از ساعت ۱۸:۰۰")
        XCTAssertTrue(HelpAsk.read(0, [:]).why.contains("اینترنت"))
        XCTAssertNil(HelpAsk.read(500, ["error": "bad"]).answer)
    }
}
