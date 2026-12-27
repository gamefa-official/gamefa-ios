import Foundation

/** One expression, with its matches replaced: what the lists below are made of. */
struct RX {
    let re: NSRegularExpression

    init(_ p: String, any: Bool = false) { re = try! NSRegularExpression(pattern: p, options: any ? [.caseInsensitive] : []) }

    func has(_ s: String) -> Bool { re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }

    /** each match by what [f] makes of it and its first group */
    func each(_ s: String, _ f: (String, String) -> String) -> String {
        let n = s as NSString
        var out = "", at = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: n.length)) {
            let g = m.numberOfRanges > 1 && m.range(at: 1).location != NSNotFound ? n.substring(with: m.range(at: 1)) : ""
            out += n.substring(with: NSRange(location: at, length: m.range.location - at)) + f(n.substring(with: m.range), g)
            at = m.range.location + m.range.length
        }
        return at == 0 ? s : out + n.substring(from: at)
    }

    func with(_ s: String, _ to: String) -> String { each(s) { _, g in P.filled(to, g) } }

    /** "$1" in [to] is [g]: by the letters' codes, for a half-space after it belongs to the 1 for Swift ("$1" was left in the line) */
    static func filled(_ to: String, _ g: String) -> String {
        var out = String.UnicodeScalarView(), mark = false
        for c in to.unicodeScalars {
            if mark, c == "1" {
                out.append(contentsOf: g.unicodeScalars)
                mark = false
                continue
            }
            if mark { out.append("$") }
            mark = c == "$"
            if !mark { out.append(c) }
        }
        if mark { out.append("$") }
        return String(out)
    }
}

/**
 * F271 (owner 2026-12-27: "the phone's own translation for the iPhone too"; F246 on Android, run/PhoneWords.kt, the same words): what
 * goes to the phone's own translator and what comes back, made as good as such a small one can: the game's spoken, curse-filled and
 * sometimes misread English said plainly first, and no answer shown that is no Persian or has a word the owner does not want.
 */
enum PhoneWords {
    private struct P {
        let re: RX, to: String
        init(_ p: String, _ t: String, any: Bool = true) {
            re = RX(p, any: any)
            to = t
        }
    }

    /** the OCR's usual slips: l and I for one another, an apostrophe lost */
    private static let read: [P] = [
        P("\\bl(?=['’](?:m|ll|ve|d)\\b)", "I", any: false),
        P("\\bI['’]I[Il]\\b", "I'll", any: false),
        P("(?<=[A-Za-z])['’]I[Il]\\b", "'ll", any: false),
        P("\\bl\\b", "I", any: false),
        P("\\bl(?=[tnsf]\\b|t['’]s)", "I", any: false),
        P("\\bfu(?:e+c?|ce|a)k", "fuck"),
        P("\\bfuc[hli]?(?!\\w)", "fuck"),
    ]

    /** as people say it -> as a translator knows it */
    private static let spoken: [P] = [
        P("\\bc['’]?mon\\b", "come on"),
        P("\\bgonna\\b", "going to"),
        P("(?<=['’](?:ve|s|d) )gotta\\b", "got to"),
        P("\\bgotta\\b", "have to"),
        P("\\bwanna\\b", "want to"),
        P("\\bgimme\\b", "give me"),
        P("\\blemme\\b", "let me"),
        P("\\bkinda\\b", "kind of"),
        P("\\bsorta\\b", "sort of"),
        P("\\boutta\\b", "out of"),
        P("\\bdunno\\b", "do not know"),
        P("(?<!\\w)['’](?:cause|cuz|cos)\\b|\\bcuz\\b|\\bcoz\\b", "because"),
        P("(?<!\\w)['’]em\\b", "them"),
        P("(?<!\\w)['’]bout\\b", "about"),
        P("\\b(?:I['’]?mma|imma)\\b", "I am going to"),
        P("\\by['’]?all\\b", "you all"),
        P("\\b(?:ya|yo)\\b(?=\\s+\\w)", "you"),
        P("\\byo\\b", "hey"),
        P("\\bnah\\b", "no"),
        P("\\b(?:yep|yup)\\b", "yes"),
        P("\\b(I)\\s+ain['’]t\\b", "I am not"),
        P("\\bain['’]t\\b", "is not"),
        P("\\b(\\w{2,})in['’](?!\\w)", "$1ing"),
        P("\\bwhatcha\\b", "what are you"),
        P("\\bgotcha\\b", "I understand"),
    ]

    /** the curses, mild: the small translator puts them in Persian word for word, or leaves them as they were */
    private static let mild: [P] = [
        P("\\bwhat\\s+the\\s+(?:fuck|shit|hell)\\b", "what"),
        P("\\b(who|where|why|how)\\s+the\\s+(?:fuck|hell)\\b", "$1"),
        P("\\bshut\\s+the\\s+(?:fuck|hell)\\s+up\\b", "shut up"),
        P("\\bthe\\s+(?:fuck|hell)\\s+(?=up|out|off|away|down)", ""),
        P("\\bfuck(?:ing|in['’]?)?\\s+off\\b", "get lost"),
        P("\\bfuck\\s+(?:you|u)\\b", "damn you"),
        P("\\bfuck\\s+(him|her|them|that|this|it)\\b", "forget $1"),
        P("\\bholy\\s+(?:shit|fuck)\\b", "oh my god"),
        P("\\bmother\\s*-?\\s*f\\w*s\\b", "bastards"),
        P("\\bmother\\s*-?\\s*f\\w*", "bastard"),
        P("\\bf+u+c*k+(?:ing|in['’]?|en)(?!\\w)\\s*", ""),
        P("\\bf+u+c*k+(?:er|a)s\\b", "bastards"),
        P("\\bf+u+c*k+(?:er|a)\\b", "bastard"),
        P("\\bf+u+c*k+ed\\s+up\\b", "ruined"),
        P("\\bf+u+c*k+ed\\b", "ruined"),
        P("\\bf+u+c*k+s?\\b", "damn it"),
        P("\\bbull\\s*-?\\s*shit\\b", "nonsense"),
        P("\\bshitty\\b", "bad"),
        P("\\b(?:this|that|the|some|my|your)\\s+shit\\b", "this thing"),
        P("\\bshit\\b", "damn it"),
        P("\\bgod\\s*-?\\s*dam+n?\\s*-?\\s*it\\b|\\bdam+n\\s*-?\\s*it\\b", "damn it"),
        P("\\bgod\\s*-?\\s*dam+n?\\s*", "damn "),
        P("\\bson\\s+of\\s+a\\s+b\\w*", "bastard"),
        P("\\bbitch(?:ing|in['’])(?!\\w)", "complaining"),
        P("\\bbitches\\b", "bastards"),
        P("\\bbitch\\b", "bastard"),
        P("\\bdumb\\s*-?\\s*ass\\b|\\bjack\\s*-?\\s*ass\\b", "idiot"),
        P("\\bbad\\s*-?\\s*ass\\b", "tough"),
        P("\\bass\\s*-?\\s*holes\\b", "bastards"),
        P("\\bass\\s*-?\\s*hole\\b", "bastard"),
        P("\\b(?:my|your|his|her)\\s+(?:white\\s+|black\\s+|dumb\\s+)?ass\\b", "myself"),
        P("\\bass(?:es)?\\b", "body"),
        P("\\b(?:dick(?:head)?|prick|cunt|twat|cock(?:sucker)?|wanker)\\b", "bastard"),
        P("\\b(?:pussy|pussies)\\b", "coward"),
        P("\\b(?:whore|slut|hoe|hooker)s?\\b", "bad woman"),
        P("\\bnigg(?:a|er|ah)s\\b", "guys"),
        P("\\bnigg(?:a|er|ah)\\b", "guy"),
        P("\\bfag(?:got)?s?\\b|\\bretard(?:ed|s)?\\b", "idiot"),
        P("\\bpiss(?:ed)?\\s+off\\b|\\bpissed\\b", "angry"),
        P("\\bsexy\\b", "attractive"),
        P("\\b(?:boobs?|tits?|titties)\\b", "chest"),
        P("\\bcrap\\b", "nonsense"),
    ]

    private static func upperFirst(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
    private static let space = RX("\\s+"), before = RX("\\s+([.,!?])")

    /** The line in plain English, for the small translator. */
    static func plain(_ en: String) -> String {
        var s = space.with(en.replacingOccurrences(of: "’", with: "'"), " ").trimmingCharacters(in: .whitespacesAndNewlines)
        for p in read { s = p.re.with(s, p.to) }
        // (written all in capitals, every word is a name to it)
        let letters = s.filter { $0.isLetter }
        if letters.count >= 6, s.contains(" "), Double(letters.filter { $0.isUppercase }.count) > Double(letters.count) * 0.75 { s = upperFirst(s.lowercased()) }
        for p in spoken + mild {
            s = p.re.each(s) { all, g in
                let t = p.to.replacingOccurrences(of: "$1", with: g)
                return all.first?.isUppercase == true ? upperFirst(t) : t
            }
        }
        return before.with(space.with(s, " "), "$1").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let sentenceEnd = RX("(?<=[.!?…])\\s+(?=[\"'(\\[A-Z0-9])")
    private static let shortened = RX("\\b(?:Mr|Mrs|Ms|Dr|St|No|vs)\\.$")

    /** Its sentences: the small translator does one well and loses its way in a few ("One pair. Go to the penthouse"). */
    static func sentences(_ s: String) -> [String] {
        var out: [String] = []
        for x in sentenceEnd.with(s, "\n").split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) where !x.isEmpty {
            // (a scrap goes with the one before: "Mr." is no sentence)
            if let last = out.last, shortened.has(last) { out[out.count - 1] = last + " " + x } else { out.append(x) }
        }
        return out
    }

    private static let L = "(?<![\\u0621-\\u064A\\u0671-\\u06D3\\u200c])"
    private static let E = "(?![\\u0621-\\u064A\\u0671-\\u06D3])"

    /** (the owner 2026-12-25: none of the ugly or sexual words; «لعنتی», «حرومزاده», «پدرسگ» may stay) */
    private static let soft: [(RX, String)] = [
        ("فاک", "لعنتی"),
        ("گه", "لعنتی"),
        ("گوه", "لعنتی"),
        ("مادر ?جنده", "حرومزاده"),
        ("جنده", "حرومزاده"),
        ("فاحشه", "عوضی"),
        ("هرزه", "عوضی"),
        ("کون", "پشت"),
        ("الاغ لعنتی", "لعنتی"),
        ("سکسی", "جذاب"),
        ("کیر", "لعنتی"),
        ("خدا (?:آن|ان) را لعنت(?: کند)?", "لعنتی"),
        ("لعنت به آن", "لعنتی"),
        ("نیگا", "رفیق"),
        ("کاکاسیاه", "رفیق"),
    ].map { (RX(L + $0.0 + E), $0.1) }
    private static let ban = RX(L + "(?:جنده|کون|کونی|کیر|کیری|کص|کس[\\u200c ]?کش|گایید\\S*|گاییدن|ساک زدن|مقعد\\S*|سکس\\S*|پورن\\S*|جق|تجاوز جنسی|آلت\\S*|واژن|پستان\\S*|پستون\\S*|شهوت\\S*|حشری|فاحشه|روسپی|جنسی|فاک|دیک|بیضه\\S*|خایه\\S*)" + E)

    static func persian(_ c: Unicode.Scalar) -> Bool { (0x600...0x6FF).contains(c.value) || (0xFB50...0xFDFF).contains(c.value) || (0xFE70...0xFEFF).contains(c.value) }
    private static func latin(_ c: Unicode.Scalar) -> Bool { (65...90).contains(c.value) || (97...122).contains(c.value) }

    private static let marks = RX("[\\u200e\\u200f\\u202a-\\u202e\\u2066-\\u2069]")
    private static let ask = RX("(?<=[\\u0600-\\u06FF\\u200c»)\\s])\\?"), comma = RX("(?<=[\\u0600-\\u06FF])\\s*,"), semi = RX("(?<=[\\u0600-\\u06FF])\\s*;")
    private static let mi = RX(L + "(ن?می) (?=[\\u0621-\\u06D3])"), ha = RX("(?<=[\\u0621-\\u06D3]) (ها|های|هایی|هایم|هایت|هایش)" + E)
    private static let beforeFa = RX("\\s+([.!؟،؛:])")

    /** Persian letters, half-spaces and marks as gamefa's lines have them. */
    static func tidy(_ fa: String) -> String {
        var s = marks.with(fa.replacingOccurrences(of: "ي", with: "ی").replacingOccurrences(of: "ى", with: "ی").replacingOccurrences(of: "ك", with: "ک"), "")
        s = semi.with(comma.with(ask.with(s, "؟"), "،"), "؛")
        s = ha.with(mi.with(s, "$1\u{200c}"), "\u{200c}$1")
        return beforeFa.with(space.with(s, " "), "$1").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let word = RX("[A-Za-z][A-Za-z'’\\-]*"), again = RX("(\\S{2,})(?:\\s+\\1){3,}")

    /** What a translator gave for [en], fit to be shown, or nil (the game's own English stays). [names]: gamefa's own for the game's people. */
    static func shown(_ en: String, _ raw: String, _ names: [String: String] = [:]) -> String? {
        var s = tidy(raw.trimmingCharacters(in: CharacterSet(charactersIn: " \n\t\"“”«»")))
        for (a, b) in soft { s = a.with(s, b) }
        s = word.each(s) { w, _ in names[w] ?? w }
        let u = s.unicodeScalars
        let fa = u.filter { persian($0) && $0.properties.isAlphabetic }.count
        let la = u.filter { latin($0) }.count
        let strange = u.filter { $0.properties.isAlphabetic && !persian($0) && !latin($0) && $0.value > 0x24F }.count
        if fa < 2 || la > fa || strange > 0 || ban.has(s) { return nil }
        // (made up: far longer than what was said; or the same word over and over, a small model going round in circles)
        if s.utf16.count > 40 + en.utf16.count * 5 / 2 || again.has(s) { return nil }
        return s
    }
}
