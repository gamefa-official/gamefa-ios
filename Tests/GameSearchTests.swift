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
}
