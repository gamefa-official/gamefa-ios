import XCTest
@testable import VITranslator

/** 1.0.19: forty-six games in one list, found by a piece of the name; and the core has a profile for every one of them. */
final class GameSearchTests: XCTestCase {
    func testAGameIsFoundByAPieceOfItsName() {
        let names = ["Grand Theft Auto VI", "God of War Ragnarök", "God of War (2018)", "Resident Evil 4", "Red Dead Redemption 2"]
        func f(_ q: String) -> [String] { PickSheet.found(names, q).map { names[$0] } }
        XCTAssertEqual(f(" "), names)
        XCTAssertEqual(f("god war"), ["God of War Ragnarök", "God of War (2018)"])
        XCTAssertEqual(f("RAGNAROK"), ["God of War Ragnarök"])
        XCTAssertEqual(f("evil ۴"), ["Resident Evil 4"])
        XCTAssertEqual(f("rdr"), ["Red Dead Redemption 2"])
        XCTAssertEqual(f("minecraft"), [])
    }

    /** 1.0.23: the games played last at the head of the list, each once; nothing changes for who plays one game */
    func testTheGamesPlayedLastComeFirst() {
        let list = [("gta6", "GTA VI"), ("rdr2", "RDR 2"), ("tlou2", "TLOU 2"), ("re9", "RE 9")]
        func f(_ last: [String]) -> ([String], Int) { let m = Cfg.lastFirst(list, last); return (m.list.map(\.0), m.top) }
        XCTAssertEqual(f(["gta6"]).0, list.map(\.0))
        XCTAssertEqual(f(["gta6", "gone", "other"]).1, 0)
        XCTAssertEqual(f(["re9", "gta6", "re9", "gone"]).0, ["re9", "gta6", "rdr2", "tlou2"])
        XCTAssertEqual(f(["re9", "gta6", "re9", "gone"]).1, 2)
        let d = UserDefaults(suiteName: "last-games-test")!
        d.removePersistentDomain(forName: "last-games-test")
        d.set("rdr2", forKey: "prof_rdr2")
        XCTAssertTrue(Cfg.lastGames(d).contains("rdr2"))
        d.set("re9,gta6", forKey: "games_last")
        XCTAssertEqual(Cfg.lastGames(d), ["re9", "gta6"])
    }
}
