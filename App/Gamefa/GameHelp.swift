import SwiftUI
import UIKit

/**
 * F254 on the iPhone (owner 2026-12-27: "the rest"): what helps a player besides the subtitles, one screen of three parts as on
 * Android (GameHelp.kt, Story.kt, Words.kt): «کجا بودم؟» (what was going on, from the lines this player has seen), «گیر کردم» (the next
 * step, from the game's picture now) and the words (a word of a line tapped: its meaning; kept; practised). gtr's /help answers. The
 * lines and the words stay on this phone.
 */
struct SeenLine: Codable, Equatable {
    var en: String
    var fa: String
    var at: Double
}

/// The dialogue this player has seen in each game, the newest last.
final class Story {
    static let shared = Story()
    static let max = 400
    private var kept: [String: [SeenLine]] = [:]
    private var lastId: UInt64?
    private var saving = false

    private static func file(_ game: String) -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("story-\(game).json")
    }

    func all(_ game: String) -> [SeenLine] {
        if let l = kept[game] { return l }
        let l = (try? Data(contentsOf: Self.file(game))).flatMap { try? JSONDecoder().decode([SeenLine].self, from: $0) } ?? []
        kept[game] = l
        return l
    }

    /// The core's latest lines while translating (a translation comes on its line a moment later: such a line is looked at again).
    func lines(_ recent: [RecentLine], _ game: String) {
        guard let newest = recent.map({ $0.id }).max() else { return }
        guard let last = lastId, newest >= last else {
            lastId = newest
            return
        }
        var l = all(game)
        let before = l
        for r in recent.sorted(by: { $0.id < $1.id }) where r.id > last {
            if r.text.isEmpty || r.text == "…" {
                if Date().timeIntervalSince1970 * 1000 - Double(r.atMs) < 12_000 { break }
                lastId = r.id
                continue
            }
            lastId = r.id
            guard r.area == "subtitles" else { continue }
            let en = Self.split(r.en), fa = Self.split(r.text), now = Date().timeIntervalSince1970
            if en.count > 1 && en.count == fa.count {
                for i in en.indices { Self.put(&l, en[i], fa[i], now) }
            } else {
                Self.put(&l, r.en.replacingOccurrences(of: "\n", with: " "), r.text.replacingOccurrences(of: "\n", with: " "), now)
            }
        }
        guard l != before else { return }
        kept[game] = l
        save(game)
    }

    private static func split(_ s: String) -> [String] {
        s.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// One line kept once: read again a moment later (a word more, its name late), the fuller one stays.
    static func put(_ l: inout [SeenLine], _ en: String, _ fa: String, _ at: Double) {
        guard !en.isEmpty, !fa.isEmpty else { return }
        for i in l.indices.suffix(4).reversed() where at - l[i].at <= 60 && SaidOnce.same(l[i].en, l[i].fa, en, fa) {
            if en.count > l[i].en.count { l[i] = SeenLine(en: en, fa: fa, at: at) }
            return
        }
        l.append(SeenLine(en: en, fa: fa, at: at))
        if l.count > max { l.removeFirst(l.count - max) }
    }

    /// (written at most every few seconds)
    private func save(_ game: String) {
        guard !saving else { return }
        saving = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [self] in
            saving = false
            let l = all(game), f = Self.file(game)
            DispatchQueue.global(qos: .utility).async {
                try? FileManager.default.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? JSONEncoder().encode(l).write(to: f, options: .atomic)
            }
        }
    }
}

struct KeptWord: Codable, Equatable {
    var base: String
    var kind: String
    var fa: String
    var en: String
    var tr: String
    var known = 0
}

/// The book of words, on this phone.
enum Words {
    static let full = 1000
    private static let key = "gamefa_words"

    static var all: [KeptWord] {
        get { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([KeptWord].self, from: $0) } ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }

    static func has(_ base: String) -> Bool { all.contains { $0.base == base } }

    static func drop(_ base: String) { all = all.filter { $0.base != base } }

    static func keep(_ w: KeptWord) -> Bool {
        let l = all.filter { $0.base != w.base }
        guard l.count < full else { return false }
        all = l + [w]
        return true
    }

    static func answered(_ base: String, _ knew: Bool) {
        all = all.map { w in
            guard w.base == base else { return w }
            var x = w
            x.known = knew ? w.known + 1 : 0
            return x
        }
    }

    /// The words of one practice: the least known first.
    static func lesson(_ l: [KeptWord], _ n: Int = 10) -> [KeptWord] {
        Array(l.shuffled().enumerated().sorted { ($0.element.known, $0.offset) < ($1.element.known, $1.offset) }.map { $0.element }.prefix(n))
    }

    /// A line in pieces: its words may be tapped, the speaker's name before ": " not.
    static func pieces(_ en: String) -> [(text: String, word: Bool)] {
        var out: [(text: String, word: Bool)] = []
        var at = en.startIndex
        if let c = en.prefix(48).range(of: ": ") {
            out.append((String(en[..<c.upperBound]), false))
            at = c.upperBound
        }
        while at < en.endIndex, let r = en.range(of: "[A-Za-z]+(?:['’-][A-Za-z]+)*", options: .regularExpression, range: at..<en.endIndex) {
            if r.lowerBound > at { out.append((String(en[at..<r.lowerBound]), false)) }
            out.append((String(en[r]), true))
            at = r.upperBound
        }
        if at < en.endIndex { out.append((String(en[at...]), false)) }
        return out
    }
}

/// gtr's /help: its answer, or why not, in Persian.
enum HelpAsk {
    static func ask(_ body: [String: Any], timeout: TimeInterval = 75) async -> (answer: [String: Any]?, why: String) {
        var b = body
        b["key"] = Gamefa.token
        let (code, j) = await Gamefa.server("/help", b, timeout: timeout)
        return read(code, j)
    }

    static func read(_ code: Int, _ j: [String: Any]) -> (answer: [String: Any]?, why: String) {
        if code == 200 && j["error"] == nil { return (j, "") }
        if let e = j["error"] as? String, e.contains(where: { !$0.isASCII }) { return (nil, e) }
        if code == 429 { return (nil, "کمی صبر کنید و دوباره بزنید.") }
        if code <= 0 { return (nil, "به سرور گیمفا نرسیدیم؛ اینترنت را بررسی کنید و دوباره بزنید.") }
        return (nil, "سرور گیمفا جواب نداد؛ چند ثانیه بعد دوباره بزنید.")
    }

    /// The game's picture for "stuck": small enough for the way to the server.
    static func picture(_ last: (Data, Int, Int)) -> String? {
        guard let img = Reader.small(last.0, last.1, last.2, maxWidth: 1280) else { return nil }
        for q in [0.8, 0.65, 0.5, 0.35] {
            guard let d = img.jpegData(compressionQuality: q) else { return nil }
            if d.count <= 170_000 || q == 0.35 { return d.base64EncodedString() }
        }
        return nil
    }
}

struct GameHelpPanel: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.kit) var k
    @State private var part = "recap"
    @State private var question = ["recap": "", "stuck": ""]
    @State private var told: [String: String] = [:]
    @State private var why: [String: String] = [:]
    @State private var busy = ""
    @State private var words = Words.all
    @State private var allWords = false
    @State private var tapped: TappedWord?
    @State private var practising = false

    static let parts = [("recap", "کجا بودم؟"), ("stuck", "گیر کردم"), ("words", "کلمه‌ها")]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !Sub.allowed {
                Muted("زمان استفادهٔ شما تمام شده است؛ «کمک بازی» هم مثل بقیهٔ برنامه با اشتراک باز می‌شود.")
                KButton("دیدن اشتراک‌ها", primary: true) { m.go("sub") }
            } else {
                Segmented(options: Self.parts, value: part) { part = $0 }
                if part == "words" { book } else { asking(part) }
            }
        }
        .padding(.top, 8)
        .sheet(item: $tapped) { t in
            MeaningSheet(word: t.word, en: t.en, tr: t.tr, game: m.cfg.profileGame()) { words = Words.all }.environment(\.kit, k)
        }
        .sheet(isPresented: $practising) { PracticeSheet(list: Words.lesson(words)) { words = Words.all }.environment(\.kit, k) }
    }

    @ViewBuilder private func asking(_ kind: String) -> some View {
        let recap = kind == "recap", at = kind + m.cfg.profileGame()
        Muted(recap ? "از روی آخرین جمله‌هایی که در این بازی دیده‌اید می‌گوید داستان تا کجا رسیده بود. چیزی از ادامهٔ داستان لو نمی‌رود."
            : "تصویر همین لحظهٔ بازی را نگاه می‌کند و فقط قدم بعدی را می‌گوید. وقتی خود بازی روی صفحه است بزنید. گاهی ممکن است اشتباه کند؛ عکس روی سرور نمی‌ماند.")
        Text("سؤال شما (لازم نیست)").font(k.font(k.base - 1, .bold)).foregroundColor(k.text)
        TextField(recap ? "مثلاً: قرار بود کجا برویم؟" : "مثلاً: این در چطور باز می‌شود؟", text: Binding(get: { question[kind] ?? "" }, set: { question[kind] = String($0.prefix(300)) }))
            .font(k.font(k.base)).foregroundColor(k.text)
            .padding(.horizontal, 12).padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 9).fill(k.panel2))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(k.line, lineWidth: 1))
        KButton(busy == kind ? "کمی صبر کنید…" : (recap ? "برایم تعریف کن" : "قدم بعدی چیست؟"), primary: true) { ask(kind, at) }.disabled(!busy.isEmpty)
        if let w = why[at] { Callout(w, k.warn) }
        if let t = told[at] {
            Box(pad: 14) { Text(t).font(k.font(k.base)).lineSpacing(6).foregroundColor(k.text).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }
        }
    }

    private func ask(_ kind: String, _ at: String) {
        let game = m.cfg.profileGame(), l = Story.shared.all(game)
        why[at] = nil
        told[at] = nil
        if kind == "recap" && l.count < 4 {
            why[at] = "هنوز جملهٔ کافی از این بازی ندیده‌اید. کمی با زیرنویس بازی کنید و دوباره بزنید."
            return
        }
        var body: [String: Any] = ["kind": kind, "game": game, "q": question[kind] ?? "", "lines": l.suffix(kind == "recap" ? 160 : 12).map { [$0.en] }]
        let last = kind == "stuck" ? m.reader?.last : nil
        if kind == "stuck" && last == nil {
            why[at] = "تصویری از بازی نیست. اول «شروع ترجمه» را بزنید و وقتی بازی روی صفحه است دوباره امتحان کنید."
            return
        }
        busy = kind
        Task { @MainActor in
            if let last { body["image"] = await Task.detached { HelpAsk.picture(last) }.value ?? "" }
            let r = await HelpAsk.ask(body)
            if let t = r.answer?["text"] as? String, !t.isEmpty { told[at] = t } else { why[at] = r.why.isEmpty ? "سرور گیمفا جواب نداد؛ چند ثانیه بعد دوباره بزنید." : r.why }
            busy = ""
        }
    }

    @ViewBuilder private var book: some View {
        let mine = Array(words.reversed()), seen = Array(Story.shared.all(m.cfg.profileGame()).suffix(40).reversed())
        Muted("در جمله‌های پایین روی هر کلمهٔ انگلیسی بزنید تا معنی‌اش بیاید و اگر خواستید در دفتر بماند. دفتر فقط روی همین گوشی است.")
        if mine.count >= 3 { KButton("تمرین کلمه‌ها", primary: true) { practising = true } }
        Text("دفتر من (\(PickSheet.fa(mine.count)))").font(k.font(k.base + 1, .bold)).foregroundColor(k.text).padding(.top, 6)
        if mine.isEmpty { Muted("هنوز کلمه‌ای نگه نداشته‌اید.") }
        ForEach(allWords ? mine : Array(mine.prefix(8)), id: \.base) { w in
            Box(pad: 12) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.base).font(k.font(k.base, .bold)).foregroundColor(k.text)
                        Muted(w.fa, small: true)
                    }
                    Spacer(minLength: 8)
                    KButton("حذف", full: false) {
                        Words.drop(w.base)
                        words = Words.all
                    }
                }
            }
        }
        if !allWords && mine.count > 8 { KButton("نمایش همه") { allWords = true } }
        Text("آخرین جمله‌های بازی").font(k.font(k.base + 1, .bold)).foregroundColor(k.text).padding(.top, 6)
        if seen.isEmpty { Muted("بعد از کمی بازی با زیرنویس، جمله‌ها اینجا می‌آیند.") }
        ForEach(Array(seen.enumerated()), id: \.offset) { _, s in
            Box(pad: 12) {
                WordLine(en: s.en) { tapped = TappedWord(word: $0, en: s.en, tr: s.fa) }
                Muted(s.fa, small: true).padding(.top, 4)
            }
        }
    }
}

struct TappedWord: Identifiable {
    let id = UUID()
    let word: String
    let en: String
    let tr: String
}

/// An English line whose every word may be tapped.
private struct WordLine: View {
    @Environment(\.kit) var k
    let en: String
    let tap: (String) -> Void

    var body: some View {
        let parts = Words.pieces(en)
        var s = AttributedString()
        for (i, p) in parts.enumerated() {
            var a = AttributedString(p.text)
            a.foregroundColor = k.text
            if p.word { a.link = URL(string: "gfword:\(i)") }
            s += a
        }
        return Text(s).font(k.font(k.base)).tint(k.text).lineSpacing(5).frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, .leftToRight)
            .environment(\.openURL, OpenURLAction { u in
                if let i = Int(u.absoluteString.dropFirst("gfword:".count)), parts.indices.contains(i) { tap(parts[i].text) }
                return .handled
            })
    }
}

private struct MeaningSheet: View {
    @Environment(\.kit) var k
    @Environment(\.dismiss) var dismiss
    let word: String
    let en: String
    let tr: String
    let game: String
    let changed: () -> Void
    @State private var found: (base: String, kind: String, fa: String)?
    @State private var said = "در حال پیدا کردن معنی…"

    var body: some View {
        VStack(spacing: 14) {
            Text(found.map { $0.base == word.lowercased() ? word : "\(word)  (\($0.base))" } ?? word).font(k.font(k.base + 6, .heavy)).foregroundColor(k.text)
                .environment(\.layoutDirection, .leftToRight)
            Text(found?.fa ?? said).font(k.font(k.base + 2, .bold)).foregroundColor(k.text).multilineTextAlignment(.center)
            if let f = found {
                if !f.kind.isEmpty { Muted(f.kind, small: true) }
                let there = Words.has(f.base)
                KButton(there ? "از دفتر بردار" : "در دفتر نگه دار", primary: !there) {
                    if there {
                        Words.drop(f.base)
                    } else if !Words.keep(KeptWord(base: f.base, kind: f.kind, fa: f.fa, en: en, tr: tr)) {
                        found = nil
                        said = "دفتر پر است (\(PickSheet.fa(Words.full)) کلمه)؛ چند کلمه را حذف کنید."
                        return
                    }
                    changed()
                    dismiss()
                }
            }
            KButton("بستن") { dismiss() }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(k.panel.ignoresSafeArea())
        .environment(\.layoutDirection, .rightToLeft)
        .presentationDetents([.medium])
        .task {
            let r = await HelpAsk.ask(["kind": "word", "game": game, "word": word, "en": en], timeout: 20)
            guard let j = r.answer else {
                said = r.why
                return
            }
            let fa = j["fa"] as? String ?? "", base = j["base"] as? String ?? ""
            if fa.isEmpty { said = "این کلمه نام است یا معنی جدا ندارد." } else { found = (base.isEmpty ? word.lowercased() : base, j["kind"] as? String ?? "", fa) }
        }
    }
}

private struct PracticeSheet: View {
    @Environment(\.kit) var k
    @Environment(\.dismiss) var dismiss
    let list: [KeptWord]
    let changed: () -> Void
    @State private var i = 0
    @State private var knew = 0
    @State private var shown = false

    var body: some View {
        VStack(spacing: 14) {
            if i < list.count {
                let w = list[i]
                Muted("\(PickSheet.fa(i + 1)) از \(PickSheet.fa(list.count))", small: true)
                Text(w.base).font(k.font(k.base + 10, .heavy)).foregroundColor(k.text)
                Text(w.en).font(k.font(k.base - 1)).foregroundColor(k.muted).multilineTextAlignment(.center).environment(\.layoutDirection, .leftToRight)
                if shown {
                    Text(w.fa).font(k.font(k.base + 4, .bold)).foregroundColor(k.text).multilineTextAlignment(.center)
                    Text(w.tr).font(k.font(k.base - 1)).foregroundColor(k.muted).multilineTextAlignment(.center)
                    HStack(spacing: 10) {
                        KButton("بلد بودم", primary: true) { next(w, true) }
                        KButton("بلد نبودم") { next(w, false) }
                    }
                } else {
                    KButton("معنی را نشان بده", primary: true) { shown = true }
                }
            } else {
                Text("تمام شد").font(k.font(k.base + 6, .heavy)).foregroundColor(k.text)
                Text("\(PickSheet.fa(knew)) از \(PickSheet.fa(list.count)) کلمه را بلد بودید.").font(k.font(k.base)).foregroundColor(k.text)
                KButton("بستن", primary: true) { dismiss() }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(k.panel.ignoresSafeArea())
        .environment(\.layoutDirection, .rightToLeft)
        .presentationDetents([.medium])
        .onDisappear(perform: changed)
    }

    private func next(_ w: KeptWord, _ yes: Bool) {
        Words.answered(w.base, yes)
        if yes { knew += 1 }
        shown = false
        i += 1
    }
}
