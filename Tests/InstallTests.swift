import XCTest
@testable import VITranslator

/** The install's end read from a provisioning profile (its plist inside the signature's bytes). */
final class InstallTests: XCTestCase {
    private func profile(created: String, expires: String) -> Data {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>AppIDName</key><string>XC com gamefa ios</string>
            <key>CreationDate</key><date>\(created)</date>
            <key>ExpirationDate</key><date>\(expires)</date>
            <key>Name</key><string>iOS Team Provisioning Profile: com.gamefa.ios</string>
        </dict>
        </plist>
        """
        var d = Data([0x30, 0x80, 0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x02, 0xA0, 0x80, 0x00, 0xFF])
        d.append(Data(plist.utf8))
        d.append(Data([0x00, 0x00, 0xA0, 0x82, 0x0B, 0x3C, 0x30, 0x82, 0x04, 0x22, 0x30, 0x82, 0x03, 0x0A]))
        return d
    }

    func testAFreeAppleIdsSevenDays() throws {
        let p = try XCTUnwrap(Install.parse(profile(created: "2026-12-18T08:00:00Z", expires: "2026-12-25T08:00:00Z")))
        XCTAssertTrue(p.free)
        XCTAssertEqual(p.expires.timeIntervalSince1970, 1_798_185_600)
    }

    func testAPaidAccountsYear() throws {
        let p = try XCTUnwrap(Install.parse(profile(created: "2026-12-18T08:00:00Z", expires: "2027-12-18T08:00:00Z")))
        XCTAssertFalse(p.free)
    }

    func testNotAProfile() {
        XCTAssertNil(Install.parse(Data("no plist here".utf8)))
        XCTAssertNil(Install.parse(Data()))
    }

    func testPersianDigitsAndDate() {
        XCTAssertEqual(Install.fa(5), "۵")
        XCTAssertTrue(Install.when(Date(timeIntervalSince1970: 1_798_185_600)).contains("دی"))
    }
}
