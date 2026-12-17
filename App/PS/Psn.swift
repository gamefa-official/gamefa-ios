import Foundation
import SwiftUI
import WebKit

/**
 * The PSN account ID, which registering with a PS5 needs (as the Android app's Psn): the user signs
 * in on Sony's own page (Remote Play's sign-in, as chiaki-ng does it), which sends back a code; the
 * code gives a token, and the token's details give the account's number (8 bytes, little-endian,
 * in base64). The app keeps only the account ID: no password, and the token is dropped. The
 * sign-in's addresses and requests are the shared core's (as the desktop's and the Android app's).
 */
enum Psn {
    static var loginUrl: String { psnLoginUrl() }

    /** Is this where Sony's page sends back to (never loaded: the code is taken from it)? */
    static func isRedirect(_ address: String) -> Bool { psnIsRedirect(address: address) }

    /** The sign-in code in the address Sony's page ended on, or nil. */
    static func code(in address: String) -> String? { psnCodeIn(address: address) }

    /** The account ID (base64) for the code Sony's page redirected with. */
    static func accountId(code: String) async throws -> String {
        do {
            return try await offThread { try psnAccount(code: code) }.accountId
        } catch let e as CoreError {
            throw CoreFailure(e.reason)
        }
    }

    /** The account's number (decimal) as Remote Play's account ID: 8 bytes little-endian, base64. */
    static func accountIdOf(_ userId: String) -> String? { psnAccountIdOf(userId: userId) }
}
