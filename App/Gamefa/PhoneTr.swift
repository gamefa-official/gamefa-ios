import Foundation
import MLKitCommon
import MLKitTranslate

/**
 * Google's on-device translation (ML Kit), English to Persian, offline once its model (about 30 MB) is on the phone. The model
 * comes from Google's own server, once.
 */
final class MlTranslate: @unchecked Sendable {
    static let shared = MlTranslate()

    enum State: Equatable { case unknown, missing, downloading, ready, failed }

    private let lock = NSLock()
    private var now = State.unknown
    private var why = ""
    private let translator = Translator.translator(options: TranslatorOptions(sourceLanguage: .english, targetLanguage: .persian))

    var state: State { lock.withLock { now } }
    var failure: String { lock.withLock { why } }

    private func set(_ s: State, _ reason: String = "") {
        lock.withLock {
            now = s
            why = reason
        }
        DispatchQueue.main.async { PhoneTrState.shared.state = s }
    }

    /** Where the model is: asked of ML Kit once, then remembered. */
    func look() {
        guard state == .unknown else { return }
        let here = ModelManager.modelManager().isModelDownloaded(TranslateRemoteModel.translateRemoteModel(language: .persian))
        if state == .unknown { set(here ? .ready : .missing) }
    }

    /** The model, if it isn't here or on its way (any network); [done] with what came of it, on the main thread. */
    func download(_ done: ((Bool) -> Void)? = nil) {
        let go = lock.withLock { () -> Bool in
            if now == .ready || now == .downloading { return false }
            now = .downloading
            why = ""
            return true
        }
        guard go else {
            done?(state == .ready)
            return
        }
        DispatchQueue.main.async { [self] in
            PhoneTrState.shared.state = .downloading
            translator.downloadModelIfNeeded(with: ModelDownloadConditions(allowsCellularAccess: true, allowsBackgroundDownloading: true)) { [self] e in
                if let e { NSLog("the phone's own translator did not come: %@", e.localizedDescription) }
                set(e == nil ? .ready : .failed, e?.localizedDescription ?? "")
                done?(e == nil)
            }
        }
    }

    /** [text] in Persian (its model is here). Blocking, never on the main thread: ML Kit answers there. */
    func translate(_ text: String) -> String? {
        if Thread.isMainThread { return nil }
        let done = DispatchSemaphore(value: 0)
        let box = Held<String?>(nil)
        translator.translate(text) { fa, e in
            if let e { PhoneTr.shared.problem = String(e.localizedDescription.prefix(160)) }
            box.value = fa
            done.signal()
        }
        return done.wait(timeout: .now() + 6) == .success ? box.value : nil
    }

    private final class Held<T>: @unchecked Sendable {
        var value: T
        init(_ v: T) { value = v }
    }
}

/** What the screens draw of it. */
final class PhoneTrState: ObservableObject {
    static let shared = PhoneTrState()
    @Published var state = MlTranslate.State.unknown
}

/**
 * F271 (owner 2026-12-27; F246 on Android, run/PhoneTr.kt): a line that is in no pack on the phone and that gamefa's server cannot
 * give now is translated by the phone itself (the core asks: phone_mt.rs). It is shown and kept nowhere, and it is given no voice;
 * the next time gamefa's own translation comes. «بازی‌های دیگر»: any game that is not gamefa's own, by the phone alone.
 */
final class PhoneTr: PhoneTranslator, @unchecked Sendable {
    static let shared = PhoneTr()
    /** any other game than gamefa's own (the core's MORE_GAMES) */
    static let other = "other"
    static let fetchAgain: TimeInterval = 600

    private static let d = UserDefaults.standard

    /** (F251, owner 2026-12-26: "on for everyone: no line may be left out") on unless the player switched it off */
    static var on: Bool {
        get { d.object(forKey: "gamefa_phone_tr") as? Bool ?? true }
        set { d.set(newValue, forKey: "gamefa_phone_tr") }
    }

    /**
     * Open exactly while the app itself is (owner 2026-12-26: "when it is over nothing may be open, not even the phone's own
     * translation"): the free hours or a subscription.
     */
    static var mine: Bool { Sub.allowed }

    /** is it time to fetch the model? (once, and again ten minutes after a try that brought nothing) */
    static func fetchNow(on: Bool, mine: Bool, here: Bool, last: Date?, now: Date) -> Bool {
        on && mine && !here && (last.map { now.timeIntervalSince($0) >= fetchAgain } ?? true)
    }

    private let lock = NSLock()
    private var fetched: Date?
    private var count = 0
    private var because = ""
    private var trouble = ""
    var problem: String {
        get { lock.withLock { trouble } }
        set { lock.withLock { trouble = newValue } }
    }

    /** The model comes by itself for whoever may use the app: once the subscription's answer is here, and when a game begins. */
    func prepare() {
        guard !Gamefa.demo else { return }
        MlTranslate.shared.look()
        let here = MlTranslate.shared.state == .ready
        let go = lock.withLock { () -> Bool in
            guard Self.fetchNow(on: Self.on, mine: Self.mine, here: here, last: fetched, now: Date()) else { return false }
            fetched = Date()
            return true
        }
        if go { MlTranslate.shared.download() }
    }

    // ---- the core's questions, from its translating thread

    func ready() -> Bool { Self.on && Self.mine && MlTranslate.shared.state == .ready }

    func up(en: String, game: String) -> Bool { standing.of(game, en) != nil }

    func line(en: String, game: String, why: String) -> String? {
        // (only marks, numbers or a scrap: nothing to translate)
        if en.filter({ $0.isLetter }).count < 2 { return nil }
        lock.withLock { because = why }
        guard let fa = standing.of(game, en) ?? make(en, game).map({ standing.put(game, en, $0) }) else { return nil }
        remember(fa)
        return fa
    }

    private static let mark = try! NSRegularExpression(pattern: "\\[\\d+]")

    private func make(_ en: String, _ game: String) -> String? {
        autoreleasepool {
            var parts: [String] = []
            for s in PhoneWords.sentences(PhoneWords.plain(en)) {
                guard let t = MlTranslate.shared.translate(s)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
                parts.append(t)
            }
            guard let fa = PhoneWords.shown(en, Self.joined(parts), Self.names[game] ?? [:]) else { return nil }
            // (what a button or an address stands for is put back by the core: "[1]")
            let n = en as NSString
            guard Self.mark.matches(in: en, range: NSRange(location: 0, length: n.length)).allSatisfy({ fa.contains(n.substring(with: $0.range)) }) else { return nil }
            lock.withLock { count += 1 }
            return fa
        }
    }

    /** (a sentence's full stop is lost now and then: they would run into one another) */
    static func joined(_ parts: [String]) -> String {
        parts.enumerated().map { i, s in i < parts.count - 1 && s.last?.isLetter == true ? s + "." : s }.joined(separator: " ")
    }

    /** the names of each game's people and places, as gamefa writes them (the Android app's file) */
    static let names: [String: [String: String]] = {
        guard let u = Bundle.main.url(forResource: "phone-names", withExtension: "json"), let t = try? Data(contentsOf: u) else { return [:] }
        return (try? JSONDecoder().decode([String: [String: String]].self, from: t)) ?? [:]
    }()

    // ---- what is up

    /**
     * What the phone made a moment ago, for the same line read again, a letter off perhaps: the same words at once. In the memory
     * only, for some minutes: gamefa's own translation is still asked for first, and is never kept from coming (F255).
     */
    final class Shown: @unchecked Sendable {
        static let keep: TimeInterval = 180, up: TimeInterval = 6
        private struct One {
            let game: String, key: String, words: [String], fa: String, at: Date
            var seen: Date
        }
        private var last: [One] = []
        private let lock = NSLock()
        private let now: () -> Date
        init(_ now: @escaping () -> Date = { Date() }) { self.now = now }

        private static func asks(_ s: String) -> Int { s.filter { $0 == "?" }.count }
        private static func key(_ en: String, _ ws: [String]) -> String { ws.joined() + String(repeating: "?", count: asks(en)) }

        private func find(_ game: String, _ en: String) -> String? {
            let t = now()
            last.removeAll { t.timeIntervalSince($0.at) > Self.keep }
            let ws = Self.words(en), k = Self.key(en, ws)
            // (a letter read otherwise: only of the line that is up now)
            guard let i = last.lastIndex(where: { $0.game == game && $0.key == k })
                ?? last.lastIndex(where: { $0.game == game && t.timeIntervalSince($0.seen) < Self.up && Self.near($0.words, ws) && Self.asks($0.key) == Self.asks(k) }) else { return nil }
            last[i].seen = t
            return last[i].fa
        }

        func of(_ game: String, _ en: String) -> String? { lock.withLock { find(game, en) } }

        /** what is up for [en] from now on: the first one made stays */
        func put(_ game: String, _ en: String, _ fa: String) -> String {
            lock.withLock {
                if let f = find(game, en) { return f }
                let ws = Self.words(en), t = now()
                last.append(One(game: game, key: Self.key(en, ws), words: ws, fa: fa, at: t, seen: t))
                if last.count > 60 { last.removeFirst() }
                return fa
            }
        }

        func clear() { lock.withLock { last.removeAll() } }

        /** a line's words, the letters one is read for another written one way ("lalways" is "I always", "rn" is "m") */
        static func words(_ en: String) -> [String] {
            en.split(whereSeparator: \.isWhitespace).map { w in
                let s = w.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "|" }
                if s.contains(where: { "23456789".contains($0) }) { return s }
                return String(s.map { "i1|j".contains($0) ? "l" : $0 == "0" ? "o" : $0 }).replacingOccurrences(of: "rn", with: "m").replacingOccurrences(of: "vv", with: "w")
            }.filter { !$0.isEmpty }
        }

        /** the same words, one letter of a longer one read otherwise ("now" and "not", "he" and "she" are other words) */
        static func near(_ a: [String], _ b: [String]) -> Bool {
            if a.count != b.count || a.count < 3 { return false }
            let other = a.indices.filter { a[$0] != b[$0] }
            guard other.count == 1 else { return false }
            let x = Array(a[other[0]]), y = Array(b[other[0]])
            return x.count >= 5 && x.count == y.count && !x.contains { $0.isNumber } && x.indices.filter { x[$0] != y[$0] }.count == 1
        }
    }

    private let standing = Shown()
    /** a try from the settings: made anew */
    func forget() { standing.clear() }

    // ---- what it made: these lines get no voice, and nothing of them is sent anywhere

    private var madeLines: [String: Date] = [:]
    private static func bare(_ fa: Substring) -> String { String(fa.filter { $0.isLetter }) }
    private static func said(_ row: Substring) -> Substring { row.firstIndex(of: ":").map { row[row.index(after: $0)...] } ?? row }

    func remember(_ fa: String) {
        let now = Date()
        lock.withLock {
            // (and without the speaker's name, which the core writes its own way)
            for s in [Self.bare(fa[...]), Self.bare(Self.said(fa[...]))] where s.count > 1 { madeLines[s] = now }
            if madeLines.count > 400 { madeLines = madeLines.filter { now.timeIntervalSince($0.value) < 600 } }
        }
    }

    /** Is this line on the screen (the speaker's name perhaps before it) one the phone made? */
    func made(_ fa: String) -> Bool {
        lock.withLock {
            !madeLines.isEmpty && fa.split(separator: "\n").contains { madeLines[Self.bare($0)] != nil || madeLines[Self.bare(Self.said($0))] != nil }
        }
    }

    /** for a support report */
    var report: String {
        let (n, b, f, p) = lock.withLock { (count, because, fetched, trouble) }
        let ml = MlTranslate.shared
        return "on=\(Self.on) subscriber=\(Self.mine) model=\(ml.state)\(ml.failure.isEmpty ? "" : " (\(ml.failure))") fetched=\(f.map { "\(Int(-$0.timeIntervalSinceNow))s ago" } ?? "-") lines=\(n) last because=\(b.isEmpty ? "-" : b)" + (p.isEmpty ? "" : " problem: \(p)")
    }
}
