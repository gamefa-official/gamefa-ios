import Foundation

/**
 * The settings, as the desktop app keeps them (its config.json, held by the core), with the
 * desktop's rules for game profiles (ui/app.js), as the Android app's Cfg: the profile in use gives
 * `areas`, `style` and `profile_opts`; a built-in profile can't be changed ("Make a copy"); the
 * player's own profiles get every change written back (syncProfile). Changes are saved to the core
 * shortly after they're made, only the keys that changed. Main thread only.
 *
 * The JSON is kept as mutable Foundation containers (NSMutableDictionary / NSMutableArray), so a
 * nested object can be changed in place, as org.json's are on Android.
 */
final class Cfg {
    private(set) var c = NSMutableDictionary()
    private var dirty = Set<String>()
    private let core: CoreHost?
    private let io = DispatchQueue(label: "cfg-save")
    private var pending: DispatchWorkItem?

    /** told after a save (the header's "Saved ✓") */
    var saved: ((Bool) -> Void)?
    /** told after any change (the screens redraw) */
    var changed: (() -> Void)?

    init(core: CoreHost?) {
        self.core = core
    }

    /** Read the settings from the core (blocking: off the main thread). */
    func loadBlocking() -> NSMutableDictionary {
        guard let core else { return NSMutableDictionary() }
        return Cfg.parse(core.configJson())
    }

    func set(_ json: NSMutableDictionary) {
        c = json
        dirty.removeAll()
    }

    // ---- plain settings
    func str(_ k: String, _ def: String = "") -> String { (c[k] as? String) ?? def }

    func bool(_ k: String, _ def: Bool = false) -> Bool {
        if let n = c[k] as? NSNumber { return n.boolValue }
        return def
    }

    func num(_ k: String, _ def: Double = 0) -> Double {
        if let n = c[k] as? NSNumber { return n.doubleValue }
        return def
    }

    /** A setting's value as the settings schema's items take it (nil when it isn't set: the item's default). */
    func value(_ k: String) -> Any? {
        guard let v = c[k], !(v is NSNull) else { return nil }
        return v
    }

    func put(_ k: String, _ v: Any?, now: Bool = false) {
        c[k] = v ?? NSNull()
        dirty.insert(k)
        save(now: now)
        changed?()
    }

    /** Something inside an object or array setting changed (its key is saved whole). */
    func touched(_ keys: String...) {
        dirty.formUnion(keys)
        if keys.contains(where: { ["areas", "style", "profile_opts"].contains($0) }) { syncProfile() }
        save()
        changed?()
    }

    func save(now: Bool = false) {
        pending?.cancel()
        if now {
            flush()
            return
        }
        let w = DispatchWorkItem { [weak self] in self?.flush() }
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: w)
    }

    func flush() {
        pending?.cancel()
        pending = nil
        guard !dirty.isEmpty, let core else { return }
        let patch = NSMutableDictionary()
        for k in dirty { patch[k] = c[k] ?? NSNull() }
        dirty.removeAll()
        let s = Cfg.string(patch)
        io.async { [weak self] in
            var ok = true
            do {
                try core.updateConfig(s)
            } catch {
                NSLog("Cfg: save failed: \(error)")
                ok = false
            }
            DispatchQueue.main.async { self?.saved?(ok) }
        }
    }

    // ---- game profiles (the desktop's activeProfile, isBuiltin, locked...)
    func builtins() -> [NSMutableDictionary] { list("builtins") }
    func profiles() -> [NSMutableDictionary] { list("profiles") }
    func allProfiles() -> [NSMutableDictionary] { builtins() + profiles() }

    func activeProfile() -> NSMutableDictionary? {
        allProfiles().first { Cfg.s($0, "id") == str("profile") } ?? builtins().first
    }

    func isBuiltin(_ p: NSDictionary?) -> Bool {
        guard let p else { return false }
        return builtins().contains { Cfg.s($0, "id") == Cfg.s(p, "id") }
    }

    func locked() -> Bool { isBuiltin(activeProfile()) }

    func profileGame() -> String {
        let g = activeProfile().map { Cfg.s($0, "game") } ?? ""
        return g.isEmpty ? "gta6" : g
    }

    func gameName(_ g: String) -> String {
        builtins().first { Cfg.s($0, "id") == g }.map { Cfg.s($0, "name") } ?? g
    }

    func areas() -> NSMutableArray { child("areas", NSMutableArray()) }
    func style() -> NSMutableDictionary { child("style", NSMutableDictionary()) }
    func profileOpts() -> NSMutableDictionary { child("profile_opts", NSMutableDictionary()) }

    static let cover = "translation_cover"

    /** The look "Over the game's text" (a built-in profile's choice in Game profile; the desktop's AS.coverLook). */
    func coverLook() -> Bool { Cfg.b(profileOpts()["more"] as? NSDictionary, Cfg.cover) }

    func setCoverLook(_ on: Bool) {
        let o = profileOpts()
        let more = (o["more"] as? NSMutableDictionary) ?? { let d = NSMutableDictionary(); o["more"] = d; return d }()
        more[Cfg.cover] = on
        setShown(kind: "page", id: Cfg.cover, on: on)
        touched("profile_opts")
    }

    static let follow = "translation_follow"

    /** Under "Above the game's text": the translation follows the game's lines up and down, each keeping its
     *  place (the core's follow_look; on unless set). Off: the area's own fixed place. Saved like the look. */
    func followLook() -> Bool { ((profileOpts()["more"] as? NSDictionary)?[Cfg.follow] as? Bool) ?? true }

    func setFollowLook(_ on: Bool) {
        let o = profileOpts()
        let more = (o["more"] as? NSMutableDictionary) ?? { let d = NSMutableDictionary(); o["more"] = d; return d }()
        more[Cfg.follow] = on
        setShown(kind: "page", id: Cfg.follow, on: on)
        touched("profile_opts")
    }

    /** How an area's translation comes on screen (the core's AreaFx; the desktop's AS.fxOf), kept by area id
     *  for every profile, built-in ones too. */
    func fxOf(_ id: String) -> NSMutableDictionary {
        // the defaults (the core's settings schema: some on for the game's own areas), then as they apply — the
        // core's fx_view: the player's own, else the game's default from the server — then the player's own,
        // changed here since
        let f = NSMutableDictionary()
        for i in Schema.items("fx") {
            let on = ((i["default_on"] as? NSArray) ?? []).contains { ($0 as? String) == id }
            f[Cfg.s(i, "key")] = on ? true : (i["default"] ?? NSNull())
        }
        for key in ["fx_view", "area_fx"] {
            if let o = (c[key] as? NSDictionary)?[id] as? [AnyHashable: Any] {
                for (k, v) in o where !(v is NSNull) { f[k] = v }
            }
        }
        f["fade_ms"] = min(max(Int(Cfg.d(f, "fade_ms")), 0), 2000)
        return f
    }

    func setFx(_ id: String, _ key: String, _ v: Any) {
        // (only what the player changed is theirs: the fade-in they never touched follows the game's default)
        let all = child("area_fx", NSMutableDictionary())
        let f = ((all[id] as? NSDictionary)?.mutableCopy() as? NSMutableDictionary) ?? NSMutableDictionary()
        f[key] = v
        all[id] = f
        touched("area_fx")
    }

    func areaList() -> [NSMutableDictionary] { areas().compactMap { $0 as? NSMutableDictionary } }

    /** The read areas the player places and edits: not the game's parts the app reads by itself (GTA VI's help box,
     *  `unlisted`, switched in Game pages). */
    func editableAreas() -> [NSMutableDictionary] { areaList().filter { !Cfg.b($0, "unlisted", false) } }

    private func child<V: AnyObject>(_ k: String, _ make: @autoclosure () -> V) -> V {
        if let v = c[k] as? V { return v }
        let v = make()
        c[k] = v
        return v
    }

    /** One of the player's profiles is in use: keep it equal to what is being edited. */
    private func syncProfile() {
        guard let arr = c["profiles"] as? NSMutableArray else { return }
        for case let p as NSMutableDictionary in arr where Cfg.s(p, "id") == str("profile") {
            p["areas"] = Cfg.clone(areas())
            p["style"] = Cfg.clone(style())
            p["pages"] = Cfg.clone(profileOpts())
            dirty.insert("profiles")
        }
    }

    /// gamefa's own games (owner 2026-12-22: "four games allowed")
    /** a read area's name in Persian, the words of Android's areas page (AREA_FA); the player's own area keeps its name */
    static func areaName(_ a: NSDictionary?) -> String { areaFa[s(a, "id")] ?? L(s(a, "name")) }
    private static let areaFa = ["subtitles": "زیرنویس بازی", "help": "کادر راهنمای بازی (بالا چپ)", "instructions": "هدف مأموریت",
                                 "mission_card": "کارت مأموریت (نقشه و دوربین)", "phone": "پیام‌های گوشی (پیامک)",
                                 "notices": "خبر پیام‌ها (پایین راست)", "car_card": "کارت ماشین (پایین راست)"]

    static let games = ["gta6", "rdr2", "gowr", "re9", "cyberpunk", "witcher3", "ds2", "eldenring", "pbz", "mw4", "bf6", "kcd2", "crimson", "plague1", "plague2", "alanwake2", "alanwakean", "aragami", "ac2", "acodyssey", "acvalhalla", "deadofnight", "arkhamcity", "arkhamorigins", "bayonetta", "beyondgoodevil", "bioshock", "bioshock2", "borderlands3", "codcw", "callisto", "clairobscur", "condemned2", "contradiction", "control", "crash4", "crisol", "darksouls", "darksouls2", "thedarkness", "darksiders", "deadspace", "deadspace2", "deadtake", "ds1", "deusexmd", "dmc5", "dispatch", "dmcdmc", "doomda", "evilwithin2", "ff7r", "fnafsb", "tsushima", "yotei", "gow2018", "gow3", "gowascension", "haloinfinite", "hellblade1", "hitman3", "hfw", "hzd", "infamous", "invisiblehours", "kanelynch", "tlou2", "mafia2", "mafia1", "mafiaold", "medievil", "mgr", "mgsgz", "mgsv", "metro2033", "metroexodus", "shadowofmordor", "shadowofwar", "mk1", "mk11", "myst", "narutostorm4", "ng3", "ngsigma", "ngsigma2", "nioh", "observation", "order1886", "persona4", "pragmata", "popsands", "rdrevolver", "remothered2", "remotheredred", "remothered1", "re2", "re3", "re4", "re5", "re6", "re7", "re1", "rerev", "re8", "returnal", "risetr", "saros", "hellblade2", "shadowwarrior2", "silenthillf", "townfall", "soma", "soulcalibur6", "southmidnight", "southpark", "spiderman", "miles", "wakesdeep", "tombraider", "uncharted3", "uncharted4", "unchartedll", "spacemarine", "witcher1", "yakuza0", "yakuza3", "yakuza4", "yakuza5", "yakuzakiwami", "yakuzakiwami2"]

    /// 1.0.23 (130 games in the list): the games played last, newest first; before they were kept, the ones left once (each keeps its profile)
    static func lastGames(_ d: UserDefaults = .standard) -> [String] {
        if let s = d.string(forKey: "games_last") { return s.split(separator: ",").map(String.init) }
        return d.dictionaryRepresentation().keys.filter { $0.hasPrefix("prof_") }.map { String($0.dropFirst(5)) }.sorted()
    }

    static func once(_ ids: [String], _ most: Int) -> [String] {
        var seen = Set<String>()
        return Array(ids.filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(most))
    }

    /// the list with the games played last at its head, and how many they are; as it was for who has played one game only
    static func lastFirst(_ list: [(String, String)], _ last: [String]) -> (list: [(String, String)], top: Int) {
        let top = once(last, 99).compactMap { id in list.first { $0.0 == id } }.prefix(5)
        if top.count < 2 { return (list, 0) }
        return (Array(top) + list.filter { g in !top.contains { $0.0 == g.0 } }, top.count)
    }

    /// The game chosen in Play: the player's own profile last used for it, or the built-in one.
    func playGame(_ game: String, _ d: UserDefaults = .standard) {
        let p = activeProfile()
        let now = p.map { Cfg.s($0, "game") } ?? ""
        if now == game { return }
        let before = Cfg.lastGames(d)
        if let p = p { d.set(Cfg.s(p, "id"), forKey: "prof_" + now) }
        d.set(Cfg.once([game, now] + before, 6).joined(separator: ","), forKey: "games_last")
        let last = d.string(forKey: "prof_" + game) ?? ""
        let own = profiles().contains { Cfg.s($0, "id") == last && Cfg.s($0, "game") == game }
        if let id = own ? last : builtins().first(where: { Cfg.s($0, "game") == game }).map({ Cfg.s($0, "id") }) { useProfile(id) }
    }

    /** Use another profile: its areas, style and pages become the ones in use. */
    func useProfile(_ id: String) {
        syncProfile()
        guard let p = allProfiles().first(where: { Cfg.s($0, "id") == id }) else { return }
        c["profile"] = id
        c["areas"] = Cfg.clone(p["areas"] as? NSArray ?? NSArray())
        c["style"] = Cfg.clone(p["style"] as? NSDictionary ?? NSDictionary())
        c["profile_opts"] = Cfg.clone(p["pages"] as? NSDictionary ?? NSDictionary())
        dirty.formUnion(["profile", "areas", "style", "profile_opts"])
        save()
        changed?()
    }

    /** A copy of a profile (built-in or not) that the player can change; it is put in use. */
    func copyProfile(_ from: NSDictionary) {
        syncProfile()
        let id = "custom-" + String(Int64(Date().timeIntervalSince1970 * 1000), radix: 36)
        let arr = child("profiles", NSMutableArray())
        let p = NSMutableDictionary()
        p["id"] = id
        p["name"] = L("{name} (copy)", ("name", Cfg.s(from, "name")))
        p["game"] = Cfg.s(from, "game")
        p["areas"] = Cfg.clone(from["areas"] as? NSArray ?? NSArray())
        p["style"] = Cfg.clone(from["style"] as? NSDictionary ?? NSDictionary())
        p["pages"] = Cfg.clone(from["pages"] as? NSDictionary ?? NSDictionary())
        p["timing"] = Cfg.clone(from["timing"] as? NSDictionary ?? NSDictionary())
        arr.add(p)
        dirty.insert("profiles")
        useProfile(id)
    }

    func deleteProfile(_ p: NSDictionary) {
        guard let arr = c["profiles"] as? NSMutableArray else { return }
        let keep = NSMutableArray()
        for case let x as NSDictionary in arr where Cfg.s(x, "id") != Cfg.s(p, "id") { keep.add(x) }
        c["profiles"] = keep
        dirty.insert("profiles")
        let game = Cfg.s(p, "game")
        useProfile(builtins().contains { Cfg.s($0, "id") == game } ? game : "gta6")
    }

    func renameProfile(_ name: String) {
        guard let arr = c["profiles"] as? NSMutableArray else { return }
        for case let p as NSMutableDictionary in arr where Cfg.s(p, "id") == str("profile") { p["name"] = name }
        dirty.insert("profiles")
        save()
        changed?()
    }

    /** Show or hide a read area or a game page of the profile in use: the player's own choice, kept apart from the profile. */
    func setShown(kind: String, id: String, on: Bool) {
        let shown = child("shown", NSMutableDictionary())
        let prof = str("profile")
        let s = (shown[prof] as? NSMutableDictionary) ?? { let d = NSMutableDictionary(); shown[prof] = d; return d }()
        let key = kind == "area" ? "areas" : "pages"
        let part = (s[key] as? NSMutableDictionary) ?? { let d = NSMutableDictionary(); s[key] = d; return d }()
        part[id] = on
        dirty.insert("shown")
    }

    private func list(_ k: String) -> [NSMutableDictionary] {
        (c[k] as? NSArray)?.compactMap { $0 as? NSMutableDictionary } ?? []
    }

    // ---- JSON helpers (org.json's optString / optDouble / optBoolean)
    static func s(_ o: NSDictionary?, _ k: String, _ def: String = "") -> String {
        if let v = o?[k] as? String { return v }
        if let v = o?[k] as? NSNumber { return v.stringValue }
        return def
    }

    static func d(_ o: NSDictionary?, _ k: String, _ def: Double = 0) -> Double {
        if let v = o?[k] as? NSNumber { return v.doubleValue }
        if let v = o?[k] as? String, let x = Double(v) { return x }
        return def
    }

    static func b(_ o: NSDictionary?, _ k: String, _ def: Bool = false) -> Bool {
        if let v = o?[k] as? NSNumber { return v.boolValue }
        return def
    }

    static func has(_ o: NSDictionary?, _ k: String) -> Bool {
        guard let v = o?[k] else { return false }
        return !(v is NSNull)
    }

    static func parse(_ s: String) -> NSMutableDictionary {
        guard let data = s.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: data, options: [.mutableContainers]) as? NSMutableDictionary else {
            return NSMutableDictionary()
        }
        return o
    }

    static func string(_ o: Any) -> String {
        guard JSONSerialization.isValidJSONObject(o),
              let data = try? JSONSerialization.data(withJSONObject: o, options: [.fragmentsAllowed]) else { return "{}" }
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    static func clone(_ o: NSDictionary) -> NSMutableDictionary {
        parse(string(o))
    }

    static func clone(_ a: NSArray) -> NSMutableArray {
        guard let data = try? JSONSerialization.data(withJSONObject: a),
              let r = try? JSONSerialization.jsonObject(with: data, options: [.mutableContainers]) as? NSMutableArray else {
            return NSMutableArray()
        }
        return r
    }

    /** the style an area uses: its own, or the profile's */
    static func styleOf(_ a: NSDictionary, _ profileStyle: NSMutableDictionary) -> NSMutableDictionary {
        (a["style"] as? NSMutableDictionary) ?? profileStyle
    }
}
