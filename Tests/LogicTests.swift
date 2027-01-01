import CoreVideo
import UIKit
import XCTest
@testable import VITranslator

/** The app's own logic, without a console: parsing, the PSN account ID, addresses, the dictionaries. */
final class LogicTests: XCTestCase {
    func testNalUnitsSplitOnBothStartCodes() {
        let b: [UInt8] = [0, 0, 0, 1, 0x67, 1, 2, 0, 0, 1, 0x68, 3, 0, 0, 0, 1, 0x65, 9, 9, 9]
        let units = b.withUnsafeBufferPointer { H264Decoder.nalUnits($0) }
        XCTAssertEqual(units.map { Array($0) }, [[0x67, 1, 2], [0x68, 3], [0x65, 9, 9, 9]])
    }

    func testNalRangesMatchTheUnits() {
        let b: [UInt8] = [0, 0, 0, 1, 0x40, 1, 0, 0, 1, 0x42, 3, 0, 0, 0, 1, 0x44, 7, 0, 0, 1, 0x26, 9, 9]
        b.withUnsafeBufferPointer { p in
            XCTAssertEqual(H264Decoder.nalRanges(p).map { Array(p[$0]) }, H264Decoder.nalUnits(p).map { Array($0) })
            XCTAssertEqual(H264Decoder.nalRanges(p).count, 4)
        }
    }

    /** Nothing set: the Streaming settings are how the app streamed before them. */
    func testStreamOptionsDefaultToTheOldStream() {
        let o = StreamOpts.current(Cfg(core: nil))
        XCTAssertFalse(o.stats)
        XCTAssertFalse(o.threaded)
        XCTAssertEqual(o.readFps, 0)
        XCTAssertTrue(o.hardware)
        XCTAssertFalse(o.h265)
        XCTAssertEqual(o.fps, 30)
        XCTAssertEqual(o.bitrateKbps, 0)
        XCTAssertFalse(o.fastRecovery)
    }

    func testLatestFrameKeepsOnlyTheNewest() {
        var seen = 0
        let done = expectation(description: "drained")
        let gate = DispatchSemaphore(value: 0)
        let slot = LatestFrame(label: "test") { _ in
            if seen == 0 { gate.wait() }
            seen += 1
            if seen == 2 { done.fulfill() }
        }
        var pb: CVPixelBuffer?
        CVPixelBufferCreate(nil, 16, 16, kCVPixelFormatType_32BGRA, nil, &pb)
        guard let b = pb else { return XCTFail("no buffer") }
        slot.put(b)
        // (the worker holds the first: of the next three, only the last is taken)
        Thread.sleep(forTimeInterval: 0.1)
        slot.put(b)
        slot.put(b)
        slot.put(b)
        gate.signal()
        wait(for: [done], timeout: 5)
        XCTAssertEqual(slot.dropped, 2)
    }

    func testAccountIdIsEightBytesLittleEndian() {
        // 0x0102030405060708
        let id = Psn.accountIdOf("72623859790382856")
        XCTAssertEqual(id.flatMap { Data(base64Encoded: $0) }.map { Array($0) }, [8, 7, 6, 5, 4, 3, 2, 1])
        XCTAssertNil(Psn.accountIdOf("not a number"))
        XCTAssertTrue(Ps5.validAccount(id!))
        XCTAssertFalse(Ps5.validAccount("abc"))
    }

    func testSignInCodeFromTheRedirectAddress() {
        XCTAssertEqual(Psn.code(in: "https://remoteplay.dl.playstation.net/remoteplay/redirect?code=v3.AbC%2Bd&cid=x"), "v3.AbC+d")
        XCTAssertNil(Psn.code(in: "https://remoteplay.dl.playstation.net/remoteplay/redirect?error=access_denied"))
    }

    func testAddresses() {
        XCTAssertTrue(Ps5.validAddress("192.168.1.20"))
        XCTAssertTrue(Ps5.validAddress(" 10.0.0.1 "))
        XCTAssertFalse(Ps5.validAddress("192.168.1.256"))
        XCTAssertFalse(Ps5.validAddress("192.168.1"))
        XCTAssertFalse(Ps5.validAddress("12345678"))
        XCTAssertFalse(Ps5.validAddress("1234 5678"))
        XCTAssertFalse(Ps5.validAddress("ps5..local"))
        XCTAssertFalse(Ps5.validAddress("-ps5.local"))
        XCTAssertTrue(Ps5.validAddress("ps5.local"))
        XCTAssertTrue(Ps5.validAddress("PS5-123"))
        XCTAssertTrue(Ps5.looksLikePin("1234 5678"))
        XCTAssertFalse(Ps5.looksLikePin("192.168.1.20"))
        XCTAssertEqual(Ps5.digitsOnly("١٢٣٤ ٥٦٧٨"), "12345678")
        XCTAssertEqual(Ps5.digitsOnly("۱۲۳۴-۵۶۷۸"), "12345678")
        XCTAssertEqual(Ps5.asciiDigits("١٩٢.١٦٨.١.٢٠"), "192.168.1.20")
    }

    func testWakeCredentialIsTheRegistKeyInHex() {
        let c = PsConsole(host: "h", nickname: "", mac: Data(count: 6), registKey: Data("0123abcd".utf8) + Data(count: 8), rpKey: Data(count: 16))
        XCTAssertEqual(c.credential, 0x0123abcd)
        XCTAssertEqual(c.name, "PS5")
    }

    func testWordsAndBoxes() {
        let s = "MISSION  PASSED  "
        XCTAssertEqual(VisionRecognizer.wordRanges(s).map { String(s[$0]) }, ["MISSION", "PASSED"])
        // Vision's origin is the bottom left: the top quarter of a 100x100 picture
        let r = VisionRecognizer.pixels(CGRect(x: 0.1, y: 0.75, width: 0.5, height: 0.25), 100, 100)
        XCTAssertEqual(r, CGRect(x: 10, y: 0, width: 50, height: 25))
    }

    func testInterfaceLanguages() {
        I18n.use("en")
        XCTAssertEqual(I18n.langs.count, 33)
        XCTAssertEqual(I18n.fromLocale(Locale(identifier: "zh_TW")), "zh-Hant")
        XCTAssertEqual(I18n.fromLocale(Locale(identifier: "es_ES")), "es-ES")
        XCTAssertEqual(I18n.fromLocale(Locale(identifier: "es_AR")), "es-MX")
        XCTAssertEqual(I18n.fromLocale(Locale(identifier: "pt_PT")), "pt-BR")
        XCTAssertEqual(I18n.fromLocale(Locale(identifier: "ar_SA")), "ar")
        I18n.use("ar")
        XCTAssertTrue(I18n.rtl)
        XCTAssertNotEqual(L("Start translating"), "Start translating")
        XCTAssertEqual(L("Waking {name}…", ("name", "PS5")).contains("PS5"), true)
        I18n.use("en")
        XCTAssertEqual(L("Waking {name}…", ("name", "PS5")), "Waking PS5…")
    }

    func testEveryLanguageHasItsDictionary() {
        I18n.use("en")
        // (the shared core's: the desktop's phrases, the phone apps' and this app's own)
        for l in I18n.langs where l.code != "en" {
            XCTAssertGreaterThan(uiPhrases(lang: l.code, platform: "ios").count, 1000, l.code)
        }
        I18n.use("ar")
        XCTAssertNotEqual(L("Keep every snapshot in Photos"), "Keep every snapshot in Photos")
        I18n.use("en")
    }

    func testTheSettingsMenusComeFromTheCore() {
        XCTAssertFalse(Schema.items("timing").isEmpty)
        XCTAssertEqual(Cfg.d(Schema.item("timing", "interval_ms"), "min"), 100)
        XCTAssertEqual(Cfg.s(Schema.item("snapshot", "snap_save"), "label"), "Keep every snapshot in Photos")
        // (the phones' "local" is the free local translator, Apple's on-device translation; "memory" asks nobody)
        XCTAssertEqual(Schema.list("engines").first.map { Cfg.s($0, "name") }, "Local (offline)")
        XCTAssertEqual(Schema.list("engines").dropFirst().first.map { Cfg.s($0, "name") }, "Translation memory only")
        XCTAssertTrue(Schema.holds([["key": "engine", "in": ["claude", "openai"]]] as NSArray) { _ in "claude" })
        XCTAssertFalse(Schema.holds([["key": "fps_badge", "in": [true]]] as NSArray) { _ in NSNumber(value: false) })
        let c = Cfg(core: nil)
        c.set(Cfg.parse(#"{"fx_view":{"subtitles":{"fade_ms":150}}}"#))
        XCTAssertEqual(Cfg.b(c.fxOf("subtitles"), "stack_up"), true)
        XCTAssertEqual(Cfg.b(c.fxOf("help"), "stack_up"), false)
        XCTAssertEqual(Cfg.d(c.fxOf("subtitles"), "fade_ms"), 150)
    }

    func testSettingsJsonKeepsNestedChangesInPlace() {
        let c = Cfg(core: nil)
        c.set(Cfg.parse(#"{"profile":"gta6","builtins":[{"id":"gta6","name":"GTA VI","game":"gta6","areas":[{"id":"a","x":0.1}]}],"areas":[{"id":"a","x":0.1}]}"#))
        XCTAssertTrue(c.locked())
        XCTAssertEqual(c.profileGame(), "gta6")
        // (a built-in profile can't be changed: a copy of it can, and keeps its changes)
        c.copyProfile(c.activeProfile()!)
        XCTAssertFalse(c.locked())
        XCTAssertEqual(c.profiles().count, 1)
        XCTAssertEqual(Cfg.d(c.areaList().first, "x"), 0.1)
        c.areaList().first?["x"] = 0.5
        c.touched("areas")
        XCTAssertEqual(Cfg.d(c.areaList().first, "x"), 0.5)
        let saved = (c.profiles().first?["areas"] as? NSArray)?.firstObject as? NSDictionary
        XCTAssertEqual(Cfg.d(saved, "x"), 0.5)
        // the built-in one is as it was
        XCTAssertEqual(Cfg.d((c.builtins().first?["areas"] as? NSArray)?.firstObject as? NSDictionary, "x"), 0.1)
    }

    func testTheGameIsChosenInPlay() {
        // (owner 2026-12-22: the game chosen in Play itself; a changed copy is used again when the player is back at its game)
        let d = UserDefaults(suiteName: "test-games")!
        d.removePersistentDomain(forName: "test-games")
        let c = Cfg(core: nil)
        c.set(Cfg.parse(#"{"profile":"gta6","builtins":[{"id":"gta6","name":"GTA VI","game":"gta6","areas":[]},{"id":"rdr2","name":"RDR 2","game":"rdr2","areas":[{"id":"s","x":0.2}]}],"areas":[]}"#))
        c.playGame("rdr2", d)
        XCTAssertEqual(c.profileGame(), "rdr2")
        XCTAssertEqual(Cfg.d(c.areaList().first, "x"), 0.2)
        c.playGame("gta6", d)
        c.copyProfile(c.activeProfile()!)
        let mine = c.str("profile")
        XCTAssertNotEqual(mine, "gta6")
        c.playGame("gta6", d) // (the game already played: the copy stays)
        XCTAssertEqual(c.str("profile"), mine)
        c.playGame("rdr2", d)
        c.playGame("gta6", d)
        XCTAssertEqual(c.str("profile"), mine)
        c.playGame("nothing", d)
        XCTAssertEqual(c.str("profile"), mine)
    }

    func testTheServerIsChosen() {
        // (as the Android app's Gtr.pick: the player's choice first, the other one when it does not answer)
        let ir = Gamefa.main, b = Gamefa.backup, tr = Server.turkey
        XCTAssertEqual(Server.pick("ir", now: ir, ms: [ir: 90, tr: 10]), ir)
        XCTAssertEqual(Server.pick("ir", now: ir, ms: [tr: 10]), tr)
        XCTAssertEqual(Server.pick("ir", now: ir, ms: [b: 90, tr: 10]), tr)
        // owner 2026-12-23: app2.gamefa.net when neither of the first two answers, the last app.gamefa.com
        let net = Server.net, info = Server.info
        for c in ["ir", "tr", "auto"] {
            XCTAssertEqual(Server.pick(c, now: ir, ms: [net: 80, b: 20]), net)
            XCTAssertEqual(Server.pick(c, now: ir, ms: [b: 20]), b)
            // (1.0.23, owner 2027-01-01: app.gamefa.info between them)
            XCTAssertEqual(Server.pick(c, now: ir, ms: [info: 80, b: 20]), info)
            XCTAssertEqual(Server.pick(c, now: net, ms: [ir: 90, net: 20]), ir)
            XCTAssertEqual(Server.pick(c, now: net, ms: [:]), net)
        }
        XCTAssertEqual(Server.pick("tr", now: ir, ms: [ir: 10, tr: 90]), tr)
        XCTAssertEqual(Server.pick("tr", now: tr, ms: [ir: 10]), ir)
        XCTAssertEqual(Server.pick("auto", now: ir, ms: [ir: 90, tr: 80]), ir)
        XCTAssertEqual(Server.pick("auto", now: ir, ms: [ir: 90, tr: 40]), tr)
        XCTAssertEqual(Server.pick("auto", now: tr, ms: [ir: 45, tr: 40]), tr)
        XCTAssertEqual(Server.pick("auto", now: tr, ms: [ir: 30, tr: 40]), ir)
        XCTAssertEqual(Server.pick("auto", now: tr, ms: [:]), tr)
        // owner 2026-12-23: app.diginoy.com and app2.diginoy.com, then app2.gamefa.net, the last app.gamefa.com
        XCTAssertEqual(Set(Server.order), Set([ir, tr, net, info, b]))
        XCTAssertEqual(Server.order.count, 5)
        XCTAssertEqual(Server.order.first, Server.now)
        XCTAssertEqual(Server.order.dropFirst().filter { $0 != Server.now }, [ir, tr, net, info, b].filter { $0 != Server.now })
    }

    func testFontsAreBundled() {
        // (the shared core's fonts, registered before the first screen)
        Fonts.register()
        // (Gamefa: Persian letters, in Noto Sans Arabic's place of Tajawal)
        XCTAssertFalse(UIFont.fontNames(forFamilyName: "Noto Sans Arabic").isEmpty)
        XCTAssertFalse(UIFont.fontNames(forFamilyName: "Lalezar").isEmpty)
    }

    func testCropOfAnImageKeepsTheTopRowFirst() {
        // a 4x4 picture: the top half white, the bottom half black
        let w = 4, h = 4
        var px = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0..<2 { for x in 0..<w { for c in 0..<3 { px[(y * w + x) * 4 + c] = 255 } } }
        for i in stride(from: 3, to: px.count, by: 4) { px[i] = 255 }
        let img = Reader.cgImage(Data(px), w, h)!
        let all = Reader.rgba(of: img)!
        XCTAssertEqual(all.0[0], 255)
        XCTAssertEqual(all.0[(3 * w) * 4], 0)
        let bottom = Reader.rgba(of: img, crop: CGRect(x: 0, y: 2, width: 4, height: 2))!
        XCTAssertEqual(bottom.2, 2)
        XCTAssertEqual(bottom.0[0], 0)
    }

    func testBlackPictures() {
        XCTAssertTrue(XboxPlayer.isBlack(Data(count: 64 * 36 * 4), 64, 36))
        var d = Data(count: 64 * 36 * 4)
        d[100 * 4] = 200
        XCTAssertFalse(XboxPlayer.isBlack(d, 64, 36))
    }

    /** each game its own lines and voices: the names of the files, as the server makes them */
    func testAVoiceIsKeptForItsGame() {
        XCTAssertEqual(Dub.key("Leon: Stay behind me."), "396c506fae77c5b87978fc0cde2b4a989fe439e3")
        XCTAssertEqual(Dub.key("Leon: Stay behind me.", "re9"), "0e8494a64cb449e12e2c9a9f7d0064d78fa3691b")
    }

    /// F226 (support #1547): in fast talk a line is left out only when it is really late
    func testFastTalkIsSaid() {
        XCTAssertFalse(Dub.leaveOut(3, 2.5, .story))
        XCTAssertFalse(Dub.leaveOut(5, 5.9, .story))
        XCTAssertTrue(Dub.leaveOut(3, 6.1, .story))
        XCTAssertFalse(Dub.leaveOut(2, 14, .story))
        XCTAssertTrue(Dub.leaveOut(1, 15.1, .story))
        XCTAssertTrue(Dub.leaveOut(7, 0, .story))
    }

    /** F208 (owner 2026-12-23): the dub of everything, only for whoever turns it on; the story first */
    func testMoreDubIsAChoice() {
        XCTAssertEqual(Dub.kind("subtitles", "Jason: Okay.", "gta6"), .story)
        XCTAssertEqual(Dub.kind("subtitles", "Locals: Okay.", "gta6"), .street)
        XCTAssertEqual(Dub.kind("subtitles", "Okay then.", "gta6"), .plain)
        XCTAssertEqual(Dub.kind("subtitles", "Okay then.", "re9"), .story)
        XCTAssertEqual(Dub.kind("phone", "Call me.", "gta6"), .texts)
        XCTAssertNil(Dub.kind("notices", "New message", "gta6"))
        XCTAssertNil(Dub.kind("instructions", "Take out the Pinkertons", "rdr2"))
        for x in [Dub.Kind.street, .plain, .texts] {
            UserDefaults.standard.removeObject(forKey: "gamefa_dub_" + x.rawValue)
            XCTAssertFalse(x.isOn, x.rawValue)
        }
        XCTAssertTrue(Dub.Kind.story.isOn)
        XCTAssertFalse(Dub.Kind.street.joins([.story]))
        XCTAssertTrue(Dub.Kind.story.joins([.street, .street]))
    }

    /** F243 (owner 2026-12-25: "the dialogues must not be repeated twice"): the same cases as the Android app's SaidOnceTest */
    func testEachLineIsSaidOnce() {
        for (a, b) in [
            ("Chase: See ya! Time for scritches!", "Chase: See yal Time for scritehes!"), ("Lucia: Okay if I pet", "Lucia: Okay if I pet em"),
            ("Jason: We should get out of here before", "Jason: We should get out of here before they come."),
            ("Get in the car right now.", "Jason: Get in the car right now."), ("Jason: Get in the car right now.", "Get in the car right now."),
            ("Lucla: Get in the car right now.", "Lucia: Get in the car right now."), ("EESAME Jason: Get in the car right now.", "Jason: Get in the car right now."),
            ("and not to beat on my inmates.", "andnot to beat on my inmates. But here we are.."), // F288
        ] { XCTAssertTrue(SaidOnce.same(a, "", b, ""), a + " / " + b) }
        XCTAssertTrue(SaidOnce.same("Cal: Yeah, alnght buddy boy", "کال: آره، باشه رفیق", "Cal: Yeah alright, bud", "کال: آره باشه رفیق"))
        for (a, b) in [
            ("Jason: Okay.", "Lucia: Okay."), ("Okay.", "Jason: Okay."), ("Jason: Let's get out of here.", "Lucia: Let's get out of here."),
            ("Jason: No.", "Jason: No, wait for me at the car."), ("Jason: Where is the money?", "Jason: Who took the car?"),
            ("Jason: I told you", "Jason: I told you we should have stayed at the marina tonight."),
        ] { XCTAssertFalse(SaidOnce.same(a, "", b, ""), a + " / " + b) }
        XCTAssertFalse(SaidOnce.same("Jason: Come on.", "جیسون: بزن بریم دیگه", "Lucia: Let's go!", "لوسیا: بزن بریم دیگه"))
        // the game paused with a line on the screen: said once; later in the game: said again
        var s = SaidOnce(for: 30)
        let en = "Jason: Get in the car right now.", t0 = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertFalse(s.again(en, "", t0))
        s.add(en, "", t0)
        for t in stride(from: 5.0, through: 180, by: 5) { XCTAssertTrue(s.again(en, "", t0.addingTimeInterval(t))) }
        XCTAssertFalse(s.again(en, "", t0.addingTimeInterval(211)))
        var g = SaidOnce(for: 900, texts: true)
        g.add("Go to the marina.", "", t0)
        XCTAssertTrue(g.again("Go to the marlna.", "", t0))
        XCTAssertFalse(g.again("Go to the marina with Lucia.", "", t0))
    }

    func testStreetVoicesAreNotDubbed() {
        for t in ["Local: Hey!", "Loca: Hey!", "Locak In Spanish: Hey!", "Tourtsts: Easy.", "Driver: Move!", "Vagrants: Hey!"] { XCTAssertTrue(Dub.locals(t), t) }
        for t in ["Lucia: Hey!", "Jason: the locals: no", "Taxi Driver: Hey!", "Cal: Hey!", "Lori: Hey!", "Hey there"] { XCTAssertFalse(Dub.locals(t), t) }
    }

    /** 1.0.3: a newcomer's free hours, and the subscription's own Telegram (only a Telegram link is opened) */
    func testNewcomerAndTelegram() {
        let at: (Double) -> String = { _ in "X" }
        XCTAssertNil(Sub.newcomer(["ok": true], 1000, at))
        XCTAssertNil(Sub.newcomer(["newcomer": ["until": 900, "start": 0]], 1000, at))
        XCTAssertTrue(Sub.newcomer(["newcomer": ["until": 1000 + 43200, "start": 0]], 1000, at)!.hasPrefix("۱۲ ساعت آزمایش رایگان"))
        XCTAssertTrue(Sub.newcomer(["newcomer": ["until": 5000, "start": 900]], 1000, at)!.contains("تا ساعت X باز است"))
        XCTAssertEqual(Sub.telegram(["support": ["url": "https://t.me/some_id"]])?.absoluteString, "https://t.me/some_id")
        XCTAssertNil(Sub.telegram(["support": ["url": "https://example.com/some_id"]]))
        XCTAssertNil(Sub.telegram([:]))
    }

    /** the places to pay to with the owner's titles, every number with its own copy; a server before it: the cards */
    func testPlacesToPayTo() {
        let p = PayTo(["pay": ["how": "a", "ask": "b", "ways": [["id": "number", "name": "x"], ["id": "sheba", "name": "y", "note": "z"]],
                               "places": [["title": "واریز سریع", "who": "w", "logo": "", "numbers": [["label": "شمارهٔ کارت", "number": "6037", "show": "6037"], ["label": "شمارهٔ شبا", "number": "IR58", "show": "IR58"]]],
                                          ["title": "خالی", "numbers": [[String: Any]]()]]] as [String: Any]])
        XCTAssertEqual(p.places.map(\.title), ["واریز سریع"])
        XCTAssertEqual(p.places[0].numbers.map(\.id), ["6037", "IR58"])
        XCTAssertEqual(p.ways.map(\.id), ["number", "sheba"])
        let old = PayTo(["cards": [["number": "6037991234567893", "bank": "ملی", "owner": "الف"]]])
        XCTAssertEqual(old.places[0].title, "بانک ملی")
        XCTAssertEqual(old.places[0].numbers[0].show, "6037 9912 3456 7893")
        XCTAssertTrue(old.ways.isEmpty && PayTo(["cards": [[String: Any]]()]).places.isEmpty)
    }

    /** PayPal (owner 2026-12-27): for the year only, its own money, its kind not asked; the banks as they were */
    func testPayPal() {
        let n: [[String: Any]] = [["label": "x", "number": "1", "show": "1"]]
        let p = PayTo(["pay": ["how": "a", "ways": [["id": "number", "name": "x"], ["id": "sheba", "name": "y"], ["id": "paypal", "name": "PayPal"]],
                               "places": [["title": "بانک", "who": "w", "plan": "", "way": "", "amount": "", "numbers": n],
                                          ["title": "PayPal", "who": "w", "plan": "m12", "way": "paypal", "amount": "۵ دلار", "numbers": [["label": "x", "number": "با پشتیبانی تماس بگیرید", "show": "با پشتیبانی تماس بگیرید", "copy": false]]]]] as [String: Any]])
        XCTAssertEqual(p.waysAt(0).map(\.id), ["number", "sheba"])
        XCTAssertTrue(p.waysAt(1).isEmpty)
        XCTAssertEqual([p.placeFor("m1", 1), p.placeFor("m12", 1), p.placeFor("m1", 0)], [0, 1, 0])
        XCTAssertEqual(p.places[1].amount, "۵ دلار")
        XCTAssertEqual(p.places.map { $0.numbers[0].copy }, [true, false])   // (owner 2026-12-28: no e-mail, "contact the support": nothing to copy)
        // (owner 2026-12-29: a button that opens the support's Telegram, nothing to copy; a number is never opened)
        let tg = PayTo.Number(id: "https://t.me/gamefa_test", label: "تماس بگیرید؛ آیدی", show: "t.me/gamefa_test", note: "")
        XCTAssertEqual(tg.opens?.absoluteString, "https://t.me/gamefa_test")
        XCTAssertEqual(tg.words, "تماس بگیرید")
        for id in ["6037991234567893", "https://t.me.example.com/abcd", "https://example.com/t.me/abcd"] { XCTAssertNil(PayTo.Number(id: id, label: "x", show: id, note: "").opens) }
        XCTAssertEqual(Sub.paid(["price": 0, "amount": "۵ دلار"]), "۵ دلار")
        XCTAssertTrue(Sub.paid(["price": 150000, "amount": ""]).hasSuffix(" تومان"))
    }

    /** the games asked for (owner 2026-12-29): the server's list, and a name that is whole in the address */
    func testWish() throws {
        let w = try XCTUnwrap(Wish(["ok": true, "max": 5, "said": "x", "mine": [["id": "gta5", "name": "Grand Theft Auto V", "have": false]]]))
        XCTAssertEqual([w.mine[0].id, w.mine[0].name, w.said, w.error], ["gta5", "Grand Theft Auto V", "x", ""])
        XCTAssertNil(Wish(["error": "key"]))
        XCTAssertEqual(Wish.path("k", add: "a&b=ج 5+"), "/wish?p=ios&key=k&add=a%26b%3D%D8%AC%205%2B")
        XCTAssertEqual(Wish.path("k", del: "gta5"), "/wish?p=ios&key=k&del=gta5")
        XCTAssertNotNil(URL(string: "https://x" + Wish.path("k", add: "دیز گان ۵")))
    }

    /** F224: a Persian line beginning with a Latin word keeps its order; the read areas' names are Persian */
    func testPersianLinesBeginningInLatin() throws {
        I18n.use("fa")
        XCTAssertEqual(I18n.lined("Xbox خود را انتخاب کنید"), "\u{200F}Xbox خود را انتخاب کنید")
        XCTAssertEqual(I18n.lined(I18n.lined("5 PS5 را")), "\u{200F}5 PS5 را")
        XCTAssertEqual(I18n.lined("کد Xbox"), "کد Xbox")
        XCTAssertEqual(I18n.lined("PlayStation 5"), "PlayStation 5")
        XCTAssertEqual(Cfg.areaName(["id": "instructions", "name": "Instructions (bottom)"] as NSDictionary), "هدف مأموریت")
        XCTAssertEqual(Cfg.areaName(["id": "x1", "name": "Mine"] as NSDictionary), "Mine")
        XCTAssertTrue(L("PlayStation 5 (not linked yet)").hasPrefix("\u{200F}PlayStation"))
    }

    /** 1.0.7: thirteen games to choose from, each with its own profile in the core; the version shown is the app's own */
    func testNineGames() throws {
        XCTAssertEqual(Array(Cfg.games.prefix(13)), ["gta6", "rdr2", "gowr", "re9", "cyberpunk", "witcher3", "ds2", "eldenring", "pbz", "mw4", "bf6", "kcd2", "crimson"]); XCTAssertEqual(Set(Cfg.games).count, Cfg.games.count)
        // (every list of the apps, the cores and the server is held equal by app-review's games-lists-test.py; here: none twice, none lost)
        XCTAssertGreaterThanOrEqual(Cfg.games.count, 69)
        XCTAssertEqual(RootView.versionLabel, Gamefa.version)
    }
}
