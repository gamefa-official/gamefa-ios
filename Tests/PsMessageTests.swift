import XCTest
import VitChiaki
@testable import VITranslator

/** F282 (#1845): in 1.0.18 the PS5 was reached and the stream ended at once: ML Kit's nanopb had taken the place of chiaki's in the app. */
final class PsMessageTests: XCTestCase {
    func testAMessageToThePs5IsMadeBesideMlKit() {
        XCTAssertNotNil(MlTranslate.shared, "ML Kit is in this app")
        XCTAssertEqual(vit_ps_messages_ok(), 0)
    }
}
