import XCTest
@testable import VITranslator

/// F271 (owner 2026-12-27; F246, F251, F255 on Android: the same cases as PhoneTrTest.kt): the phone's own translation.
final class PhoneTrTests: XCTestCase {
    func testWhatPlayersSayIsSaidPlainlyFirst() {
        for (en, plain) in [
            ("Locals: What the fuck are you doing? No!", "Locals: What are you doing? No!"),
            ("l'm gonna get outta here", "I'm going to get out of here"),
            ("He ain't comin' back.", "He is not coming back."),
            ("Lunatic motherfucker!", "Lunatic bastard!"),
            ("Shut the fuck up!", "Shut up!"),
            ("I got to find 'em", "I got to find them"),
            ("You've gotta be fucking kidding me", "You've got to be kidding me"),
            ("WE NEED TO LEAVE NOW", "We need to leave now"),
            ("Jason: Move, move! Andrea: God damn it.", "Jason: Move, move! Andrea: Damn it."),
        ] { XCTAssertEqual(PhoneWords.plain(en), plain) }
        for s in ["Lucia: Open the van.", "Is this the class? It is a glass.", "Let's meet at the marina before the storm.", "Mr. Smith will see you.", "The assassin passed the bass.", "I shall ask."] {
            XCTAssertEqual(PhoneWords.plain(s), s)
        }
    }

    func testSentenceBySentence() {
        XCTAssertEqual(PhoneWords.sentences("One pair. Go to the penthouse"), ["One pair.", "Go to the penthouse"])
        XCTAssertEqual(PhoneWords.sentences("Mr. Smith is here."), ["Mr. Smith is here."])
        XCTAssertEqual(PhoneTr.joined(["بیا", "برو!", "نه"]), "بیا. برو! نه")
    }

    func testItsPersianIsTidiedTheNamesInPersianLetters() {
        XCTAssertEqual(PhoneWords.shown("Lucia: Is he coming?", "Lucia: او مي آيد?", ["Lucia": "لوسیا"]), "لوسیا: او می\u{200c}آید؟")
        XCTAssertEqual(PhoneWords.shown("Houses here", "خانه ها"), "خانه\u{200c}ها")
        XCTAssertEqual(PhoneTr.names["gta6"]?["Lucia"], "لوسیا")
        XCTAssertGreaterThanOrEqual(PhoneTr.names.count, 13)
    }

    func testNoUglyWordNoMadeUpLineNoEnglish() {
        XCTAssertEqual(PhoneWords.shown("Damn!", "فاک"), "لعنتی")
        for bad in ["چه سکس خوبی", "This is English", "Roxy goes home و", "", "بله بله بله بله بله بله"] { XCTAssertNil(PhoneWords.shown("Some line here", bad), bad) }
        XCTAssertNil(PhoneWords.shown("Hi.", String(repeating: "سلام ", count: 30)))
        for good in ["اکنون می\u{200c}رویم", "کسی این\u{200c}جا نیست", "دیکتاتور رفت", "کیرا متز"] { XCTAssertNotNil(PhoneWords.shown("A line of the game", good), good) }
    }

    func testTheModelComesByItselfForWhoeverMayUseTheApp() {
        let t = Date()
        XCTAssertTrue(PhoneTr.fetchNow(on: true, mine: true, here: false, last: nil, now: t))
        XCTAssertFalse(PhoneTr.fetchNow(on: true, mine: true, here: true, last: nil, now: t), "it is here")
        XCTAssertFalse(PhoneTr.fetchNow(on: true, mine: false, here: false, last: nil, now: t), "the app's time is over: nothing of it")
        XCTAssertFalse(PhoneTr.fetchNow(on: false, mine: true, here: false, last: nil, now: t), "the player switched it off")
        XCTAssertFalse(PhoneTr.fetchNow(on: true, mine: true, here: false, last: t.addingTimeInterval(-60), now: t), "just tried")
        XCTAssertTrue(PhoneTr.fetchNow(on: true, mine: true, here: false, last: t.addingTimeInterval(-PhoneTr.fetchAgain), now: t))
    }

    func testALineThatStandsStillKeepsItsWords() {
        var t = Date()
        let s = PhoneTr.Shown { t }
        XCTAssertEqual(s.put("other", "I always wanted to meet a witcher!", "الف"), "الف")
        t += 0.4
        XCTAssertEqual(s.of("other", "lalways wanted to meeta witcher!"), "الف", "read with its spaces lost")
        XCTAssertEqual(s.put("other", "I always wanted to meet a witcher!", "ب"), "الف")
        XCTAssertEqual(s.of("other", "I always wantod to meet a witcher!"), "الف", "a letter read otherwise")
        XCTAssertNil(s.of("rdr2", "I always wanted to meet a witcher!"), "another game")
        _ = s.put("other", "He can do it tomorrow", "ج")
        for en in ["She can do it tomorrow", "He can't do it tomorrow", "He can do it tomorrow?", "He can do it"] { XCTAssertNil(s.of("other", en), en) }
        _ = s.put("other", "Give me 20 dollars now", "د")
        XCTAssertNil(s.of("other", "Give me 50 dollars now"))
        t += PhoneTr.Shown.up
        XCTAssertNil(s.of("other", "I always wantod to meet a witcher!"), "no longer up: only the same line itself")
        XCTAssertEqual(s.of("other", "I always wanted to meet a witcher!"), "الف")
        t += PhoneTr.Shown.keep
        XCTAssertNil(s.of("other", "I always wanted to meet a witcher!"))
    }

    func testItsLinesHaveNoVoice() {
        let p = PhoneTr()
        XCTAssertFalse(p.made("لوسیا: بیا بریم."))
        p.remember("لوشیا: بیا بریم.")
        XCTAssertTrue(p.made("لوسیا: بیا بریم") && p.made("بیا بریم.") && p.made("یک خط دیگر\nلوسیا: بیا بریم"))
        XCTAssertFalse(p.made("لوسیا: نه، بمون."))
        XCTAssertFalse(GameOwn.rows(PhoneTr.other).contains { $0.0 == "دوبله" })
        XCTAssertEqual(GameOwn.rows(PhoneTr.other).count, 2)
    }

    func testThePlayerIsToldThatGamefasOwnIsBetter() {
        XCTAssertTrue(PhoneTrPanel.quality.contains("پایین‌تر") && PhoneTrPanel.quality.contains("هوش مصنوعی"))
    }

    /// Google's own model, fetched and used for real (skipped where it cannot be had: no internet on the build machine).
    func testTheModelItself() throws {
        let came = expectation(description: "the model")
        var ok = false
        MlTranslate.shared.look()
        if MlTranslate.shared.state == .ready { ok = true; came.fulfill() } else {
            MlTranslate.shared.download { good in
                ok = good
                came.fulfill()
            }
        }
        wait(for: [came], timeout: 240)
        try XCTSkipUnless(ok, "PHONETR model not here: " + MlTranslate.shared.failure)
        let done = expectation(description: "lines")
        var out: [String] = []
        DispatchQueue.global().async {
            for en in ["Lucia: Come on, we gotta get out of here before the cops show up.", "Open the door. He is waiting for you.", "Press [1] to open the map."] {
                let t0 = Date()
                let fa = PhoneTr.shared.line(en: en, game: "gta6", why: "test") ?? "-"
                out.append(fa)
                NSLog("PHONETR %@ -> %@ (%.0f ms)", en, fa, -t0.timeIntervalSinceNow * 1000)
                print("PHONETR", en, "->", fa, Int(-t0.timeIntervalSinceNow * 1000), "ms")
            }
            done.fulfill()
        }
        wait(for: [done], timeout: 60)
        XCTAssertTrue(out[0].hasPrefix("لوسیا"), out[0])
        XCTAssertTrue(out[1].unicodeScalars.contains(where: PhoneWords.persian), out[1])
    }

    /** a half-space right after "$1" (a word's ending) does not keep it from being filled */
    func testTheWordIsPutBeforeAHalfSpace() {
        XCTAssertEqual(RX.filled("$1\u{200C}آید", "می"), "می\u{200C}آید")
        XCTAssertEqual(RX.filled("a $1 $2 $", "b"), "a b $2 $")
    }
}
