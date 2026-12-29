import AVFoundation
import CryptoKit
import Foundation

/**
 * The Persian dub, played on the phone while the game plays on the TV (the Android app's run/Dub.kt): each line with
 * its speaker's name has one voice file on gamefa's server, named by the line's key; a voice the server lacks is made
 * there at once. They play one after another, faster while behind the subtitles. Main thread.
 */
final class Dub: NSObject, AVAudioPlayerDelegate {
    static let shared = Dub()

    static var on: Bool {
        get { UserDefaults.standard.object(forKey: "gamefa_dub") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "gamefa_dub")
            if !newValue { shared.stop() }
        }
    }

    // ---- (owner 2026-12-23) what is said besides the story's characters, each under its own switch, all off until the
    // player turns them on (the Android app's DubMore); the story comes first: these wait for it

    enum Kind: String, CaseIterable {
        case story, street, plain, texts
        var isOn: Bool {
            get { self == .story || UserDefaults.standard.bool(forKey: "gamefa_dub_" + rawValue) }
            nonmutating set { UserDefaults.standard.set(newValue, forKey: "gamefa_dub_" + rawValue) }
        }
        /** how long after its line a voice is still said, seconds */
        var late: TimeInterval { self == .story ? 15 : self == .texts ? 20 : 8 }
        /** may it join the queue? the story's always; the others not while a line of the story waits */
        func joins(_ waiting: [Kind]) -> Bool {
            self == .story || (self == .texts ? waiting.isEmpty : waiting.count < 2 && !waiting.contains(.story))
        }
    }

    static let textAreas: Set<String> = ["phone", "instructions", "mission_card", "help"]

    /** What a line is, or nil: never said (a card, a notice). */
    static func kind(_ area: String, _ en: String, _ game: String) -> Kind? {
        if textAreas.contains(area) { return game == "gta6" ? .texts : nil } // (F265: only GTA VI has the switch)
        if area != "subtitles" { return nil }
        if locals(en) { return .street }
        return game == "gta6" && (!named(en) || languageTag(en)) ? .plain : .story
    }

    private final class Pending {
        let key: String
        let at: Date
        let kind: Kind
        var file: URL?
        var failed = false
        init(_ k: String, _ a: Date, _ t: Kind) { key = k; at = a; kind = t }
    }

    private var queue: [Pending] = []
    private var said = SaidOnce(for: 30)
    /** (a goal stays on the screen for minutes; two goals or messages may share most of their words) */
    private var saidTexts = SaidOnce(for: 900, texts: true)
    private var playingKind = Kind.story
    private var whoSaid = WhoSaid()
    private(set) var extra = 0
    private var lastId: UInt64?
    private var player: AVAudioPlayer?
    private var playingAt = Date()
    private(set) var asked = 0
    private(set) var played = 0
    private(set) var lastError = ""
    private var named = 0
    private var plain = 0
    /** the game being played: each has its own lines and voices on the server */
    var game = "gta6"

    /** the game's lines come without their speakers' names (its Speaker Names is off): no voice can be chosen */
    var noNames: Bool { game == "gta6" && plain >= 15 && named * 10 < plain }

    var status: String { "on=\(Dub.on) named=\(named) plain=\(plain) asked=\(asked) played=\(played) extra=\(extra) waiting=\(queue.count) err=\(lastError)" }

    private let folder: URL = {
        let f = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("voices", isDirectory: true)
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }()

    func stop() {
        queue.removeAll()
        player?.stop()
        player = nil
        lastId = nil
    }

    /** The core's latest lines, oldest first, while translating. */
    func lines(_ all: [RecentLine]) {
        // (F271: another game than gamefa's own has no voices, and nothing of it is asked of the server)
        guard Dub.on, game != PhoneTr.other, let newest = all.map({ $0.id }).max() else { return }
        guard let last = lastId, newest >= last else {
            lastId = newest
            return
        }
        // (a translation arrives on its line a moment later: such a line is looked at again)
        for l in all.sorted(by: { $0.id < $1.id }) where l.id > last {
            if l.text.isEmpty || l.text == "…" {
                if Date().timeIntervalSince1970 * 1000 - Double(l.atMs) < 12_000 { break }
                lastId = l.id
                continue
            }
            lastId = l.id
            if l.area == "subtitles" || (Dub.textAreas.contains(l.area) && Kind.texts.isOn) { each(l) }
        }
    }

    private func each(_ l: RecentLine) {
        let en = l.en.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let fa = l.text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if en.count > 1 && en.count == fa.count {
            for i in en.indices { add(en[i], fa[i], l.area) }
        } else {
            add(l.en, l.text, l.area)
        }
    }

    private func add(_ en: String, _ fa: String, _ area: String) {
        // (F271: what the phone translated itself is given no voice: gamefa's own words come for it next time)
        guard let kind = Dub.kind(area, en, game), !PhoneTr.shared.made(fa) else { return }
        if kind == .texts {
            say(en, fa, kind)
            return
        }
        let has = Dub.named(en) && !Dub.languageTag(en)
        // (the other games' lines without a speaker's name are said too, in one steady voice: gtr 0.56.0)
        let other = game != "gta6"
        if has { named += 1 } else if !other, en.split(separator: " ").count >= 3 { plain += 1 }
        // (another game's language tag alone is no line)
        guard kind != .story || has || (other && !Dub.languageTag(en)), kind.isOn else { return }
        say(en, fa, kind)
    }

    private func say(_ en: String, _ fa: String, _ kind: Kind) {
        let now = Date()
        if kind == .texts ? saidTexts.again(en, fa, now) : said.again(en, fa, now) { return }
        guard kind.joins(queue.map { $0.kind }) else { return }
        if kind == .texts { saidTexts.add(en, fa, now) } else { said.add(en, fa, now) }
        if kind == .story {
            // (the street's and the texts still waiting give way, a text being read stops)
            queue.removeAll { $0.kind != .story }
            if playingKind == .texts, player != nil {
                player?.stop()
                player = nil
            }
        } else { extra += 1 }
        let g = game
        let by = kind == .story ? whoSaid.named(g, en, now) : en
        let p = Pending(Dub.key(by, g), now, kind)
        queue.append(p)
        asked += 1
        Task { @MainActor in
            let f = await self.fetch(p.key, by, fa, g, kind != .story)
            p.file = f
            p.failed = f == nil
            self.next()
        }
    }

    /// Far behind, the oldest line waiting is not said; only when it is really late, not because more came while a long one was
    /// playing (F226, support #1547; Android's DubMore.leaveOut). [waiting]: the lines in the queue, this one too.
    nonisolated static func leaveOut(_ waiting: Int, _ behind: TimeInterval, _ kind: Kind) -> Bool {
        behind > kind.late || (waiting > 2 && behind > 6) || waiting > 6
    }

    private func next() {
        while player == nil, let p = queue.first {
            if p.failed || Dub.leaveOut(queue.count, Date().timeIntervalSince(p.at), p.kind) {
                queue.removeFirst()
                continue
            }
            guard let f = p.file else { return }
            queue.removeFirst()
            do {
                let s = AVAudioSession.sharedInstance()
                if s.category != .playback { try s.setCategory(.playback, mode: .default, options: [.mixWithOthers]) }
                try s.setActive(true)
                let a = try AVAudioPlayer(contentsOf: f)
                a.delegate = self
                a.enableRate = true
                let behind = Date().timeIntervalSince(p.at)
                a.rate = p.kind == .texts ? 1 : Float(min(1.7, max(1 + 0.15 * Double(queue.count), behind > 8 ? 1.7 : behind > 5 ? 1.5 : behind > 3 ? 1.3 : 1)))
                a.volume = 1
                guard a.play() else { lastError = "play"; continue }
                player = a
                playingKind = p.kind
                played += 1
            } catch {
                lastError = "\(error)".prefix(80).description
                try? FileManager.default.removeItem(at: f)
            }
        }
    }

    func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async {
            if self.player === p { self.player = nil }
            self.next()
        }
    }

    // ---- the voices: kept on the phone (the oldest go past 60 MB)

    private func fetch(_ k: String, _ en: String, _ fa: String, _ game: String, _ all: Bool) async -> URL? {
        let f = folder.appendingPathComponent(k + ".m4a")
        if FileManager.default.fileExists(atPath: f.path) { return f }
        // (1.0.4: a new line of the other games is on no address yet: the server has it or makes it, and sends it in its answer)
        if game == "gta6", await download(k, f) { return f }
        var body: [String: Any] = ["key": Gamefa.token, "en": en, "tr": fa, "game": game, "inline": 1]
        // (the street's people and the lines without a name have a voice only when asked for: gtr 0.63.0)
        if all { body["all"] = 1 }
        let (code, j) = await Gamefa.server("/dub", body, timeout: 60)
        guard code == 200, j["ok"] as? Bool == true else {
            lastError = "dub \(code)"
            return nil
        }
        if let a = j["a"] as? String, let d = Data(base64Encoded: a), d.count > 500, (try? d.write(to: f, options: .atomic)) != nil {
            trim()
            return f
        }
        return await download(j["k"] as? String ?? k, f) ? f : nil
    }

    private func download(_ k: String, _ to: URL) async -> Bool {
        for base in Server.order {
            guard let u = URL(string: "\(base)/audio/\(k).m4a") else { return false }
            guard let (d, r) = try? await URLSession.shared.data(for: URLRequest(url: u, timeoutInterval: 20)) else { continue }
            let code = (r as? HTTPURLResponse)?.statusCode ?? 0
            if code == 200, d.count > 500 {
                do {
                    try d.write(to: to, options: .atomic)
                    trim()
                    return true
                } catch { return false }
            }
            if code == 404 { return false }
        }
        return false
    }

    private func trim() {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        guard let all = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys)) else { return }
        var list = all.compactMap { u -> (URL, Int, Date)? in
            guard let v = try? u.resourceValues(forKeys: keys) else { return nil }
            return (u, v.fileSize ?? 0, v.contentModificationDate ?? .distantPast)
        }
        var total = list.reduce(0) { $0 + $1.1 }
        guard total > 60_000_000 else { return }
        list.sort { $0.2 < $1.2 }
        for (u, n, _) in list where total > 45_000_000 {
            try? FileManager.default.removeItem(at: u)
            total -= n
        }
    }

    // ---- a line's key and its speaker, as the server and the Android app have them

    static func norm(_ s: String) -> String {
        let quotes: [Character: Character] = ["‘": "'", "’": "'", "“": "\"", "”": "\"", "–": "-", "—": "-", "\u{00a0}": " "]
        var t = String(s.map { quotes[$0] ?? $0 })
        t = t.replacingOccurrences(of: "[\\s\\u000B\\u001C-\\u001F\\u0085\\u00A0\\u1680\\u2000-\\u200A\\u2028\\u2029\\u202F\\u205F\\u3000]+", with: " ", options: .regularExpression)
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        t = t.replacingOccurrences(of: "\\.+$", with: "", options: .regularExpression)
        return t.lowercased()
    }

    static func key(_ en: String, _ game: String = "gta6") -> String {
        Insecure.SHA1.hash(data: Data("\(game)|fa|\(norm(en))".utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func named(_ en: String) -> Bool { en.range(of: "^.{1,46}?[A-Za-z]:\\s", options: .regularExpression) != nil }

    private static let languages: Set<String> = ["SPANISH", "ITALIAN", "FRENCH", "GERMAN", "PORTUGUESE", "RUSSIAN", "CHINESE", "MANDARIN", "CANTONESE", "JAPANESE",
        "KOREAN", "ARABIC", "HAITIAN", "CREOLE", "ENGLISH", "VIETNAMESE", "HINDI", "PERSIAN", "FARSI", "TURKISH", "HEBREW", "GREEK", "POLISH", "UKRAINIAN", "YIDDISH"]

    private static func words(_ en: String) -> [String] {
        guard let c = en.prefix(48).firstIndex(of: ":") else { return [] }
        return en[..<c].uppercased().components(separatedBy: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZ").inverted).filter { !$0.isEmpty }
    }

    /** "Spanish: …", "(Speaking Spanish): …": the game's language tag alone, no speaker's name */
    static func languageTag(_ en: String) -> Bool {
        let w = words(en).filter { $0.count > 2 && $0 != "SPEAKING" }
        return !w.isEmpty && w.allSatisfy { languages.contains($0) }
    }

    /** the locals, the tourists, the vagrants and the drivers are never dubbed, their names read a letter or two off too
        ("Loca:", "Tourtsts:"); "Taxi Driver" and the like keep a voice */
    static func locals(_ en: String) -> Bool {
        guard let c = en.prefix(48).firstIndex(of: ":") else { return false }
        var ws = en[..<c].uppercased().split(whereSeparator: \.isWhitespace).map(String.init)
        if let i = ws.firstIndex(of: "IN"), i > 0 { ws = Array(ws[..<i]) }
        return ws.contains { oneOf($0, ["LOCAL", "LOCALS", "TOURIST", "TOURISTS", "VAGRANT", "VAGRANTS"]) } || (ws.count == 1 && oneOf(ws[0], ["DRIVER", "DRIVERS"]))
    }

    private static func oneOf(_ word: String, _ list: [String]) -> Bool {
        let w = word.replacingOccurrences(of: "0", with: "O").replacingOccurrences(of: "1", with: "L").filter { $0 >= "A" && $0 <= "Z" }
        if w.count < 4 || ["RIVER", "RIVERS", "DIVER", "DIVERS"].contains(w) { return false }
        return list.contains { abs(w.count - $0.count) <= 2 && lettersOff(Array(w), Array($0)) <= ($0.count >= 7 && w.count >= 6 ? 2 : 1) }
    }

    static func lettersOff(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        for i in a.indices {
            var cur = [i + 1]
            for j in b.indices { cur.append(min(row[j + 1] + 1, cur[j] + 1, row[j] + (a[i] == b[j] ? 0 : 1))) }
            row = cur
        }
        return row[b.count]
    }

    /** the same line read again, perhaps a letter or two different */
    static func similar(_ a: String, _ b: String) -> Bool {
        let x = Array(norm(a)), y = Array(norm(b))
        if x == y { return true }
        let n = max(x.count, y.count)
        if n == 0 || abs(x.count - y.count) > n / 6 || x.isEmpty || y.isEmpty { return false }
        var prev = Array(0...y.count)
        for i in 1...x.count {
            var cur = [Int](repeating: 0, count: y.count + 1)
            cur[0] = i
            for j in 1...y.count { cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1)) }
            prev = cur
        }
        return prev[y.count] <= n / 6
    }
}

/// Each line of the game is said once (F243, owner 2026-12-25: "the dialogues must not be repeated twice"; support #1655): the
/// game shows a line for seconds and it is read again and again: a letter off, some of its words missed the first time
/// ("Lucia: Okay if I pet", then "... pet 'em"), its speaker's name read late, or the game paused with the line on the screen.
/// The Android app's SaidOnce, with the same cases in its tests.
struct SaidOnce {
    private let forSeconds: TimeInterval
    private let texts: Bool
    private var said: [(en: String, fa: String, at: Date)] = []

    init(for s: TimeInterval, texts t: Bool = false) {
        forSeconds = s
        texts = t
    }

    /// Is this a line said a moment ago? Read again it stays said: counted from the last time it was seen, not the first.
    mutating func again(_ en: String, _ fa: String, _ now: Date) -> Bool {
        let long = forSeconds, texts = self.texts
        said.removeAll { now.timeIntervalSince($0.at) > long }
        guard let i = said.lastIndex(where: { texts ? Dub.similar($0.en, en) : SaidOnce.same($0.en, $0.fa, en, fa) }) else { return false }
        said[i].at = now
        return true
    }

    mutating func add(_ en: String, _ fa: String, _ now: Date) {
        said.append((en: en, fa: fa, at: now))
    }

    static func same(_ en1: String, _ fa1: String, _ en2: String, _ fa2: String) -> Bool {
        if Dub.similar(en1, en2) { return true }
        let a = nameOf(en1), b = nameOf(en2)
        if let a = a, let b = b, !oneName(a, b) { return false }
        let x = bodyOf(en1), y = bodyOf(en2)
        // (a short "Okay." may be anyone's)
        if (a == nil) != (b == nil), min(letters(x), letters(y)) >= 10, Dub.similar(x, y) { return true }
        let f = faOf(fa1)
        return partOf(x, y) || (f.count >= 8 && f == faOf(fa2))
    }

    private static func letters(_ s: String) -> Int { s.filter { $0.isLetter }.count }

    /// where the name's colon is, when there is one near the start
    private static func colon(_ s: String) -> String.Index? { s.prefix(48).range(of: ": ")?.lowerBound }

    private static func bodyOf(_ s: String) -> String {
        guard let c = colon(s) else { return s }
        return String(s[s.index(after: c)...]).trimmingCharacters(in: .whitespaces)
    }

    /// the speaker's name as read; nil: none, or the game's language tag alone
    private static func nameOf(_ en: String) -> String? {
        guard let c = colon(en), c > en.startIndex, !Dub.languageTag(en) else { return nil }
        let head = en[..<c].uppercased().components(separatedBy: " IN ")[0].filter { $0 >= "A" && $0 <= "Z" }
        return head.isEmpty ? nil : head
    }

    /// "LUCLA" is Lucia, "EESAMEJASON" Jason
    private static func oneName(_ a: String, _ b: String) -> Bool {
        a.contains(b) || b.contains(a) || Dub.lettersOff(Array(a), Array(b)) <= max(1, min(a.count, b.count) / 3)
    }

    private static func wordsOf(_ s: String) -> [String] {
        s.lowercased().filter { !"‘’'".contains($0) }.split { !(($0 >= "a" && $0 <= "z") || ($0 >= "0" && $0 <= "9")) }.map(String.init)
    }

    /// F288 (support #1863, Uncharted 4: "and not to beat on my inmates." then "andnot to beat ... But here we are" was said twice): two words read as one
    private static func parted(_ w: [String], _ like: [String]) -> [String] {
        w.flatMap { x -> [String] in
            if like.contains(x) || like.count < 2 { return [x] }
            guard let i = (0 ..< like.count - 1).first(where: { like[$0] + like[$0 + 1] == x }) else { return [x] }
            return [like[i], like[i + 1]]
        }
    }

    /// nearly all the words of the shorter one, in their order, are in the longer one, and it is at least 60% of it
    private static func partOf(_ a: String, _ b: String) -> Bool {
        func size(_ w: [String]) -> Int { w.reduce(0) { $0 + $1.count } }
        let wa = wordsOf(a), wb = wordsOf(b)
        var x = parted(wa, wb), y = parted(wb, wa)
        if size(x) > size(y) { swap(&x, &y) }
        if x.count < 3 || size(x) < 10 || Double(size(x)) < 0.6 * Double(size(y)) { return false }
        var row = [Int](repeating: 0, count: y.count + 1)
        for w in x {
            var next = [0]
            for j in y.indices { next.append(w == y[j] ? row[j] + 1 : max(row[j + 1], next[j])) }
            row = next
        }
        return Double(row[y.count]) >= 0.85 * Double(x.count)
    }

    /// the Persian's letters alone, without its «name:»
    private static func faOf(_ s: String) -> String {
        String(String.UnicodeScalarView(bodyOf(s).unicodeScalars.filter { ("\u{0621}"..."\u{06FF}").contains($0) || ("0"..."9").contains($0) }))
    }
}
