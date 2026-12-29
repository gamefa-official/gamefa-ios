import Foundation

/// F299 (#1918, #1934, #1938, The Last of Us Part II): the game writes the speaker's name on the first line of a turn and leaves it out on the
/// ones after it. A line without a name is given to whoever spoke last, a few seconds before (Android's WhoSaid.kt).
struct WhoSaid {
    static let games: Set<String> = ["tlou2"]
    static let near: TimeInterval = 12
    private var name = ""
    private var at = Date.distantPast

    mutating func named(_ game: String, _ en: String, _ now: Date) -> String {
        guard WhoSaid.games.contains(game) else { return en }
        let pattern = "^[^A-Z:]{0,6}([A-Z][A-Za-z.'\\-]{1,14}(?: [A-Z][A-Za-z.'\\-]{1,14}){0,2}):\\s"
        if let r = try? NSRegularExpression(pattern: pattern), let m = r.firstMatch(in: en, range: NSRange(en.startIndex..., in: en)),
           let g = Range(m.range(at: 1), in: en) {
            name = String(en[g])
            at = now
            return en
        }
        guard !name.isEmpty, now.timeIntervalSince(at) <= WhoSaid.near, en.filter({ $0.isLetter }).count >= 2 else { return en }
        at = now
        return "\(name): " + en.replacingOccurrences(of: "^[<>«»‹›\\s]+", with: "", options: .regularExpression)
    }
}
