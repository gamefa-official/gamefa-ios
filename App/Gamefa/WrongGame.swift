import Foundation

/** The game being played as the server hears it from the player's own lines ([game]), when another one is chosen ([asked]). */
struct WrongGame: Equatable {
    let game: String
    let name: String
    let asked: String
    let text: String
    var id: String { asked + ">" + game }

    /** From the core's JSON; nil when the game fits, or the words are not complete. */
    static func read(_ json: String) -> WrongGame? {
        guard !json.isEmpty, let d = json.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let g = o["game"] as? String, !g.isEmpty, let a = o["asked"] as? String, !a.isEmpty, a != g,
              let t = o["text"] as? String, !t.isEmpty else { return nil }
        return WrongGame(game: g, name: (o["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? g, asked: a, text: t)
    }
}
