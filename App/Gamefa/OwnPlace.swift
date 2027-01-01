import Foundation

/**
 F310 (support #2024, #2025; the phone's OwnPlace.kt): a player's own copy of a game's profile whose place leaves out half of where
 this game writes its subtitles, or does not read them: told under the game's menu, and one touch gives the game's own place back.
 Their copy stays among the profiles.
 */
enum OwnPlace {
    private static func subtitles(_ a: NSArray) -> NSDictionary? {
        for case let x as NSDictionary in a where Cfg.s(x, "id") == "subtitles" { return x }
        return nil
    }

    private static func held(_ from: Double, _ size: Double, _ other: Double, _ otherSize: Double) -> Double {
        size <= 0 ? 1 : (min(from + size, other + otherSize) - max(from, other)) / size
    }

    static func lost(_ mine: NSArray, _ game: NSArray) -> Bool {
        guard let g = subtitles(game) else { return false }
        guard let m = subtitles(mine), Cfg.b(m, "enabled", true) else { return true }
        return held(Cfg.d(g, "y"), Cfg.d(g, "h"), Cfg.d(m, "y"), Cfg.d(m, "h")) < 0.5
            || held(Cfg.d(g, "x"), Cfg.d(g, "w"), Cfg.d(m, "x"), Cfg.d(m, "w")) < 0.5
    }

    private static func own(_ cfg: Cfg) -> NSDictionary? {
        cfg.builtins().first { Cfg.s($0, "game", Cfg.s($0, "id")) == cfg.profileGame() }
    }

    private static func meantKey(_ cfg: Cfg) -> String { "place_meant_" + cfg.str("profile") }

    static func told(_ cfg: Cfg) -> Bool {
        guard !cfg.locked(), !UserDefaults.standard.bool(forKey: meantKey(cfg)), let areas = own(cfg)?["areas"] as? NSArray else { return false }
        return lost(cfg.areas(), areas)
    }

    static func meant(_ cfg: Cfg) { UserDefaults.standard.set(true, forKey: meantKey(cfg)) }

    static func back(_ cfg: Cfg) {
        if let p = own(cfg) { cfg.useProfile(Cfg.s(p, "id")) }
    }
}
