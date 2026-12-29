import PhotosUI
import SwiftUI
import UIKit

/**
 * 1.0.2 (owner 2026-12-23: "nobody may use it for free, all must buy a subscription"): may this member translate? The server's
 * word (gtr 0.58.0 /sub), the same on every device of the member, kept here: with no answer the last one holds for some days,
 * and a subscription ends by itself. While the owner's switch is not on, it is free for all. (As the Android app's Sub.kt.)
 */
enum Sub {
    struct State: Codable, Equatable {
        var free = true
        var until: Double = 0
        var trial: Double = 0
        var waiting = false
        var open = false
        var days: Double = 14
        var checked: Double = 0
        /** the server has answered for this member since the login */
        var said = false

        /** nothing heard from the server for too long (or the clock put back) */
        func stale(_ now: Double) -> Bool {
            now - checked > (free ? 30 : min(max(days, 1), 60)) * 86400 || checked - now > 86400
        }

        func active(_ now: Double) -> Bool { !stale(now) && (free || until > now) }
    }

    /** The server's answer; nil when it said nothing about the subscription. */
    static func of(_ code: Int, _ j: [String: Any], _ now: Double) -> State? {
        func n(_ k: String) -> Double { (j[k] as? NSNumber)?.doubleValue ?? 0 }
        if code == 200, j["ok"] as? Bool == true {
            return State(free: !(j["required"] as? Bool ?? false), until: n("until"), trial: n("trial"), waiting: j["waiting"] as? Bool ?? false,
                         open: true, days: j["offline_days"] == nil ? 14 : n("offline_days"), checked: now, said: true)
        }
        // (not open to this member yet: the translation is free for all)
        if code == 404, !j.isEmpty { return State(checked: now, said: true) }
        return nil
    }

    private static let d = UserDefaults.standard
    private static var now: Double { Date().timeIntervalSince1970 }

    static var state: State {
        get {
            if let t = d.data(forKey: "gamefa_sub"), let s = try? JSONDecoder().decode(State.self, from: t) { return s }
            let s = State(checked: now) // (never answered: counted from now)
            d.set(try? JSONEncoder().encode(s), forKey: "gamefa_sub")
            return s
        }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: "gamefa_sub") }
    }

    static func forget() {
        d.removeObject(forKey: "gamefa_sub")
        d.removeObject(forKey: "gamefa_sub_number")
    }

    /** 1.0.22 (owner 2026-12-29): the member's subscription number, shown under the account; "" while the server has not told it */
    static var number: String { d.integer(forKey: "gamefa_sub_number") > 0 ? String(d.integer(forKey: "gamefa_sub_number")) : "" }

    static var allowed: Bool { Gamefa.demo || state.active(now) }
    static var said: Bool { Gamefa.demo || state.said }

    /** Asks the server now: its answer (nil: none), kept. */
    @discardableResult
    static func ask(timeout: TimeInterval = 20, shop: Bool = false) async -> (Int, [String: Any]) {
        guard !Gamefa.token.isEmpty else { return (0, [:]) }
        let key = Gamefa.token
        let (code, j) = await Gamefa.server("/sub?tg=1&nc=1&pp=1&num=1&key=" + key + (shop ? "&pay=1" : ""), timeout: timeout)   // (pay=1: the banks' logos too)
        if key == Gamefa.token { heard(code, j) }
        return (code, j)
    }

    /**
     * 1.0.9 (F219: "a member who is logged in, why does it say log in?"): the server's word that this login has ended (another
     * phone took its place; gtr 0.74.0 says why); nil: it said nothing of the kind (the CDN's own 403 page too).
     */
    static func gone(_ code: Int, _ j: [String: Any]) -> String? {
        guard code == 403, !j.isEmpty else { return nil }
        if let t = (j["gone"] as? [String: Any])?["text"] as? String, !t.isEmpty { return t }
        return "ورود شما روی این دستگاه تمام شده است. دوباره با همان حساب گیمفا وارد شوید."
    }

    static func heard(_ code: Int, _ j: [String: Any]) {
        if let s = of(code, j, now) { state = s }
        if code == 200, let n = (j["number"] as? NSNumber)?.intValue, n > 0 { d.set(n, forKey: "gamefa_sub_number") }
    }

    /** what a member who may not translate now is told */
    static var message: String {
        let s = state
        if s.stale(now) { return "مدتی است برنامه به سرور گیمفا وصل نشده است؛ یک بار به اینترنت وصل شوید تا اشتراک شما بررسی شود." }
        if s.waiting { return "مهلت موقت شما تمام شد و رسیدتان هنوز در انتظار تأیید گیمفاست. بعد از تأیید، ترجمه باز می‌شود." }
        return "برای استفاده از زیرنویس و دوبلهٔ فارسی باید اشتراک بخرید. اگر با دستگاه دیگری خریده‌اید، این‌جا هم با همان حساب وارد شوید."
    }

    static var button: String { state.stale(now) || state.waiting ? "دیدن وضعیت" : "خرید اشتراک" }

    /** for a support message */
    static var line: String {
        let s = state
        return "free=\(s.free) active=\(s.active(now)) until=\(Int(s.until)) trial=\(Int(s.trial)) waiting=\(s.waiting) open=\(s.open) checked=\(Int(now - s.checked) / 60)min ago"
    }

    // ---- the numbers and days on the screen

    static func fa(_ s: String) -> String { String(s.map { c in c.isASCII ? (c.wholeNumberValue.map { Array("۰۱۲۳۴۵۶۷۸۹")[$0] } ?? c) : c }) }

    static func money(_ n: Int) -> String {
        var s = String(n), out = ""
        while s.count > 3 {
            out = "٬" + s.suffix(3) + out
            s.removeLast(3)
        }
        return fa(s + out)
    }

    static func day(_ t: Double, hour: Bool = false) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .persian)
        f.locale = Locale(identifier: "fa_IR")
        f.dateFormat = hour ? "H:mm (d MMMM)" : "d MMMM yyyy"
        return f.string(from: Date(timeIntervalSince1970: t))
    }

    /** The running subscription, line by line: what is known of it (one given without a payment has only its end). */
    static func mine(_ j: [String: Any], _ until: Double, _ now: Double, _ on: (Double) -> String = { day($0) }) -> [(String, String)] {
        let m = j["mine"] as? [String: Any] ?? [:]
        func n(_ k: String) -> Double { (m[k] as? NSNumber)?.doubleValue ?? 0 }
        var l: [(String, String)] = []
        if let p = m["plan"] as? String, !p.isEmpty { l.append(("مدت", p)) }
        if let a = m["amount"] as? String, !a.isEmpty { l.append(("مبلغ", a)) } else if n("price") > 0 { l.append(("مبلغ", money(Int(n("price"))) + " تومان")) }
        if n("paid_at") > 0 { l.append(("تاریخ واریز", on(n("paid_at")))) }
        if n("start") > 0 { l.append(("شروع اشتراک", on(n("start")))) }
        l.append(("پایان اشتراک", on(until)))
        l.append(("باقی‌مانده", fa(String(max(1, Int(((until - now) / 86400).rounded(.up))))) + " روز"))
        if let i = (j["number"] as? NSNumber)?.intValue, i > 0 { l.append(("شمارهٔ اشتراک", String(i))) }
        return l
    }

    /** A newcomer's free hours (gtr 0.61.0), what the page says of them; nil: none. (As Android's SubShop.newcomer.) */
    static func newcomer(_ j: [String: Any], _ now: Double, _ at: (Double) -> String = { day($0, hour: true) }) -> String? {
        guard let n = j["newcomer"] as? [String: Any], let until = (n["until"] as? NSNumber)?.doubleValue, until > now else { return nil }
        if let start = (n["start"] as? NSNumber)?.doubleValue, start > 0 {
            return "آزمایش رایگان شما تا ساعت \(at(until)) باز است ✓ زیرنویس و دوبله کار می‌کند. برای بعد از آن، همین‌جا اشتراک بخرید."
        }
        return fa(String(max(1, Int(((until - now) / 3600).rounded())))) + " ساعت آزمایش رایگان دارید ✓ زمانش از اولین ورود شما بعد از نصب حساب می‌شود، چه بازی کنید چه نکنید. برای بعد از آن، همین‌جا اشتراک بخرید."
    }

    /** what was paid, in words: PayPal's dollars as gtr writes them, or the toman */
    static func paid(_ p: [String: Any]) -> String {
        if let a = p["amount"] as? String, !a.isEmpty { return a }
        return money((p["price"] as? NSNumber)?.intValue ?? 0) + " تومان"
    }

    /** gamefa's Telegram for questions about the subscription (the owner writes it in the panel); nil: none */
    static func telegram(_ j: [String: Any]) -> URL? {
        guard let s = (j["support"] as? [String: Any])?["url"] as? String, s.range(of: "^https://t\\.me/[A-Za-z0-9_]{4,40}$", options: .regularExpression) != nil else { return nil }
        return URL(string: s)
    }

    /** a subscription that runs (not free for all, nor the hours of a receipt or a newcomer): the crown beside the name */
    static var member: Bool { state.trial == 0 && state.until > now }

    /** a card's number in fours */
    static func fours(_ s: String) -> String {
        stride(from: 0, to: s.count, by: 4).map { i in
            let a = s.index(s.startIndex, offsetBy: i), b = s.index(a, offsetBy: 4, limitedBy: s.endIndex) ?? s.endIndex
            return String(s[a..<b])
        }.joined(separator: " ")
    }

    // ---- the receipt

    /** The receipt's picture sent in pieces (a piece lost on a weak connection goes again alone): its id, or why not. */
    static func attach(_ data: Data, _ said: @escaping (Int) -> Void) async -> (id: String, error: String) {
        let piece = 190 * 1024
        var id = "", at = 0, tries = 0
        while true {
            said(at * 100 / max(1, data.count))
            let base = tries % 2 == 0 ? Gamefa.main : Gamefa.backup
            guard let u = URL(string: "\(base)/attach?key=\(Gamefa.token)&size=\(data.count)&at=\(at)" + (id.isEmpty ? "" : "&id=\(id)")) else { return ("", "عکس فرستاده نشد.") }
            var r = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 45)
            r.httpMethod = "POST"
            r.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            r.httpBody = data.subdata(in: min(at, data.count)..<min(at + piece, data.count))
            let (code, j) = await Gamefa.send(r)
            if code == 200 || code == 409, let i = j["id"] as? String, let got = (j["got"] as? NSNumber)?.intValue {
                if j["done"] as? Bool == true || (j["done"] as? NSNumber)?.intValue == 1 { return (i, "") }
                if code == 200 { tries = 0 }
                id = i
                at = got
                if code == 200 { continue }
            } else if [403, 413, 415, 429, 507].contains(code), let e = j["error"] as? String {
                return ("", e)
            } else if code == 404 {
                id = ""
                at = 0
            }
            tries += 1
            if tries > 6 { return ("", "عکس رسید فرستاده نشد؛ اینترنت را بررسی کنید و دوباره بزنید.") }
            try? await Task.sleep(nanoseconds: UInt64(tries) * 1_000_000_000)
        }
    }
}

/**
 * What there is to pay to (owner 2026-12-23: "sheba or account to account too, 4 of them, and I write the title myself, not card 1
 * or card 2"; the bank's logo; the payment's kind said with the receipt): gtr 0.65.0's `pay`; the cards alone from a server before it.
 */
struct PayTo {
    struct Number: Identifiable { let id: String; let label: String; let show: String; let note: String; var copy = true /* gtr 0.82.2, PayPal's «با پشتیبانی تماس بگیرید»: words, nothing to copy */
        /** the support's Telegram (owner 2026-12-29, PayPal: "no copy button there, only a button that opens the support's Telegram"); nil = a number */
        var opens: URL? { id.range(of: "^https://t\\.me/[A-Za-z0-9_]{4,40}$", options: .regularExpression) == nil ? nil : URL(string: id) }
        var words: String { opens != nil && label.hasSuffix("؛ آیدی") ? String(label.dropLast("؛ آیدی".count)) : label }
    }
    /** plan, way, amount (owner 2026-12-27: "PayPal too, 5 dollars, for a year only"): it is for that plan only, says the payment's kind itself, has its own money */
    struct Place: Identifiable { let id: Int; let title: String; let who: String; let logo: String; let numbers: [Number]; var plan = "", way = "", amount = "" }
    struct Way: Identifiable { let id: String; let name: String; let note: String }
    var how = "", ask = ""
    var ways: [Way] = []
    var places: [Place] = []

    init(_ j: [String: Any]) {
        func t(_ d: [String: Any], _ k: String) -> String { d[k] as? String ?? "" }
        if let p = j["pay"] as? [String: Any] {
            how = t(p, "how")
            ask = t(p, "ask")
            ways = (p["ways"] as? [[String: Any]] ?? []).map { Way(id: t($0, "id"), name: t($0, "name"), note: t($0, "note")) }
            places = (p["places"] as? [[String: Any]] ?? []).enumerated().map { n, c in
                Place(id: n, title: t(c, "title"), who: t(c, "who"), logo: t(c, "logo"), numbers: (c["numbers"] as? [[String: Any]] ?? []).map {
                    Number(id: t($0, "number"), label: t($0, "label"), show: t($0, "show"), note: t($0, "note"), copy: $0["copy"] as? Bool ?? true)
                }, plan: t(c, "plan"), way: t(c, "way"), amount: t(c, "amount"))
            }.filter { !$0.numbers.isEmpty }
            return
        }
        how = "مبلغ را کارت‌به‌کارت کنید:"
        let cards = (j["cards"] as? [[String: Any]]) ?? [j["card"] as? [String: Any]].compactMap { $0 }
        places = cards.enumerated().compactMap { n, c in
            let num = t(c, "number")
            guard !num.isEmpty else { return nil }
            return Place(id: n, title: "بانک " + t(c, "bank"), who: "بانک \(t(c, "bank")) · به نام \(t(c, "owner"))", logo: "",
                         numbers: [Number(id: num, label: "شمارهٔ کارت", show: Sub.fours(num), note: "")])
        }
    }

    /** the kinds asked for at the place [at]: none where the place itself says it */
    func waysAt(_ at: Int) -> [Way] {
        if places.indices.contains(at), !places[at].way.isEmpty { return [] }
        return ways.filter { w in !places.contains { $0.way == w.id } }
    }

    /** the place to go to when [plan] is chosen at [at]: PayPal is for its own plan only */
    func placeFor(_ plan: String, _ at: Int) -> Int {
        guard places.indices.contains(at), !places[at].plan.isEmpty, places[at].plan != plan else { return at }
        return places.firstIndex { $0.plan.isEmpty } ?? 0
    }

    /** a logo's picture out of the data: text; nil = none */
    static func picture(_ s: String) -> UIImage? {
        guard s.hasPrefix("data:image/"), let at = s.firstIndex(of: ","), let d = Data(base64Encoded: String(s[s.index(after: at)...])) else { return nil }
        return UIImage(data: d)
    }
}

/** «اشتراک»: its state, the plans, the places to pay to, the receipt. */
struct SubPanel: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.kit) var k
    @Environment(\.openURL) var openURL
    @State private var answer: [String: Any]?
    /** this login has ended: why (Sub.gone) */
    @State private var gone: String?
    @State private var plan = "m12"
    @State private var payTo = 0
    @State private var way = ""
    @State private var receipt: UIImage?
    @State private var picked: PhotosPickerItem?
    @State private var choosing = false
    @State private var note = ""
    @State private var busy = false
    @State private var copied = ""
    /** the member's own receipt, on a page of its own */
    @State private var seen: UIImage?

    private struct Plan: Identifiable { let id: String; let name: String; let price: Int }

    private var plans: [Plan] {
        (answer?["plans"] as? [[String: Any]] ?? []).compactMap { p in
            guard let id = p["id"] as? String, let n = (p["price"] as? NSNumber)?.intValue else { return nil }
            return Plan(id: id, name: p["name"] as? String ?? id, price: n)
        }
    }

    private var to: PayTo { PayTo(answer ?? [:]) }

    @ViewBuilder private func badge(_ p: PayTo.Place, _ size: CGFloat) -> some View {
        if let i = PayTo.picture(p.logo) {
            Image(uiImage: i).resizable().scaledToFit().padding(3).frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.white)).accessibilityHidden(true)
        }
    }

    /** a subscription approved and not ended (not the hours a waiting receipt gives) */
    private var running: Bool { Sub.member }

    private var payAt: Int { payTo < to.places.count ? payTo : 0 }
    private var place: PayTo.Place? { to.places.indices.contains(payAt) ? to.places[payAt] : nil }
    /** the plan bought: the place's own, where it is for one plan only */
    private var chosen: Plan? {
        let only = place?.plan ?? ""
        return plans.first { $0.id == (only.isEmpty ? plan : only) } ?? plans.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
          if let gone {
            Box { H3(gone) }
            KButton("ورود دوباره", primary: true) { m.loginEnded("") }
          } else {
            status
            // (owner 2026-12-23: "once it is active: no card numbers and no receipt until it ends; only the dates")
            if answer != nil, Sub.state.open, !Sub.state.waiting, !running {
                if to.places.isEmpty { Muted("جای واریز گیمفا هنوز ثبت نشده است.") } else { form }
            }
            if !note.isEmpty { Callout(note, note.hasPrefix("✓") ? k.ok : k.err) }
            if let u = Sub.telegram(answer ?? [:]) { KButton("پشتیبانی تلگرامی (فقط اشتراک)") { openURL(u) } }
            KButton(busy ? "در حال گرفتن…" : "تازه کردن") { Task { await load() } }.disabled(busy)
            if !running { pays }
          }
        }
        .padding(.top, 8)
        .task { await load() }
        .sheet(isPresented: Binding(get: { seen != nil }, set: { if !$0 { seen = nil } })) {
            NavigationStack {
                ScrollView {
                    if let seen { Image(uiImage: seen).resizable().scaledToFit().padding(12) }
                }
                .background(k.bg.ignoresSafeArea())
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("بستن") { seen = nil } } }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            if !busy { Task { await load() } }
        }
        // 1.0.7 (owner 2026-12-24: "sending with no picture chosen opens the gallery by itself")
        .photosPicker(isPresented: $choosing, selection: $picked, matching: .images)
        .onChange(of: picked) { item in
            guard let item else { return }
            Task { @MainActor in
                if let d = try? await item.loadTransferable(type: Data.self), let i = UIImage(data: d) {
                    receipt = i
                    note = "✓ عکس رسید انتخاب شد. حالا «پرداخت کردم، ارسال رسید» را بزنید."
                } else {
                    note = "این عکس باز نشد؛ از رسید اسکرین‌شات بگیرید و همان را انتخاب کنید."
                }
                picked = nil
            }
        }
    }

    @ViewBuilder private var status: some View {
        let s = Sub.state, now = Date().timeIntervalSince1970
        Box {
            if answer == nil && !s.said {
                Muted(busy ? "در حال گرفتن…" : "وضعیت اشتراک هنوز گرفته نشده است.")
            } else if s.until > now && s.trial == 0 {
                H3("اشتراک شما فعال است ✓")
                ForEach(Array(Sub.mine(answer ?? [:], s.until, now).enumerated()), id: \.offset) { _, l in
                    HStack {
                        Text(l.0).font(k.font(k.base)).foregroundColor(k.muted)
                        Spacer()
                        Text(l.1).font(k.font(k.base, .bold)).foregroundColor(k.text)
                    }
                    .padding(.vertical, 4)
                }
                if let p = (answer?["pays"] as? [[String: Any]])?.first(where: { $0["pic"] as? Bool == true }) { see(p) }
                Muted("با همین حساب روی یک موبایل، یک کامپیوتر و یک تلویزیون (برنامهٔ گیمفا بدون گوشی) کار می‌کند. بعد از پایان اشتراک، خرید دوباره همین‌جا باز می‌شود.", small: true)
            } else if s.until > now, let free = Sub.newcomer(answer ?? [:], now) {
                Text(free).font(k.font(k.base, .bold)).foregroundColor(k.ok).fixedSize(horizontal: false, vertical: true)
            } else if s.until > now && !s.waiting {
                H3("ترجمه برای شما باز است ✓")
                Muted("برای دیدن مهلت، «تازه کردن» را بزنید.")
            } else if s.until > now {
                H3("رسید شما رسید ✓")
                Muted("تا ساعت \(Sub.day(s.trial, hour: true)) می‌توانید از همه چیز استفاده کنید تا گیمفا رسید را بررسی کند. بعد از تأیید، اشتراک خودش شروع می‌شود.")
            } else if s.waiting {
                H3("رسید شما در انتظار تأیید است")
                Muted("بعد از تأیید گیمفا، ترجمه خودش باز می‌شود.")
            } else if s.free {
                H3("ترجمه فعلاً برای همه رایگان است 🎉")
                Muted("ترجمه بعداً برای مشترک‌ها خواهد بود. تا آن موقع بدون اشتراک از همهٔ امکانات استفاده کنید.")
            } else {
                H3("اشتراک ندارید")
                Muted("زیرنویس و دوبلهٔ فارسی با اشتراک باز می‌شود.")
            }
        }
    }

    private func copy(_ what: String, _ text: String) {
        UIPasteboard.general.string = text
        copied = what
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if copied == what { copied = "" } }
    }

    @ViewBuilder private var form: some View {
        // (owner 2026-12-23: "write in red: send the receipt's picture right here, so the subscription is activated")
        Text("لطفاً عکس رسید واریزی را در همین قسمت ارسال کنید تا اشتراک شما فعال شود.")
            .font(k.font(k.base, .bold)).foregroundColor(k.err).fixedSize(horizontal: false, vertical: true)
        // (owner 2026-12-23: "under the red title write: as far as possible by sheba or inside the bank"): gtr's words
        if !to.ask.isEmpty { Text(to.ask).font(k.font(k.base, .bold)).foregroundColor(k.err).fixedSize(horizontal: false, vertical: true) }
        LabelText("۱. مدت اشتراک را انتخاب کنید:")
        ForEach(plans) { p in
            let on = p.id == chosen?.id
            Button {
                if !busy {
                    payTo = to.placeFor(p.id, payAt)
                    plan = p.id
                }
            } label: {
                HStack {
                    Image(systemName: on ? "largecircle.fill.circle" : "circle").foregroundColor(on ? k.accentUi : k.muted)
                    Text(p.name).font(k.font(k.base + 1, .bold)).foregroundColor(k.text)
                    Spacer()
                    Text(Sub.money(p.price) + " تومان").font(k.font(k.base)).foregroundColor(k.text)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(on ? k.panel2 : k.panel))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? k.accentUi : k.line, lineWidth: on ? 2 : 1))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
        LabelText("۲. " + to.how)
        if let p = chosen {
            Box {
                if let own = place?.amount, !own.isEmpty {
                    Text("مبلغ: " + own).font(k.font(k.base + 1, .bold)).foregroundColor(k.text)
                } else {
                    Text("مبلغ: \(Sub.money(p.price)) تومان").font(k.font(k.base + 1, .bold)).foregroundColor(k.text)
                    Text("\(Sub.money(p.price * 10)) ریال").font(k.font(k.base)).foregroundColor(k.text).padding(.vertical, 4)
                    KButton(copied == "amount" ? "کپی شد ✓" : "کپی مبلغ به ریال") { copy("amount", String(p.price * 10)) }.padding(.top, 6)
                }
            }
        }
        // (owner 2026-12-23: "the cards as tabs, not all at once"; then his own titles, the bank's logo)
        let at = payAt
        if to.places.count > 1 {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(Array(to.places.enumerated()), id: \.offset) { n, p in
                    Button { if !busy { payTo = n } } label: {
                        HStack(spacing: 8) {
                            badge(p, 30)
                            Text(p.title).font(k.font(k.base, .bold)).foregroundColor(k.text)
                        }
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(RoundedRectangle(cornerRadius: 12).fill(n == at ? k.panel2 : k.panel))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(n == at ? k.accentUi : k.line, lineWidth: n == at ? 2 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(n == at ? .isSelected : [])
                }
            }
        }
        if to.places.indices.contains(at) {
            let c = to.places[at]
            Box {
                HStack(spacing: 10) {
                    badge(c, 48)
                    Text(c.who).font(k.font(k.base, .bold)).foregroundColor(k.text)
                }
                .frame(maxWidth: .infinity)
                // (owner 2026-12-23: "an icon before the number, not the copy button; and write: to copy, press the icon")
                // (owner 2026-12-29: not over PayPal's: "contact the support" and the id, nothing more)
                if let done = c.numbers.first(where: { $0.id == copied }) { Muted(done.label + " کپی شد ✓", small: true) }
                else if c.way.isEmpty, c.numbers.contains(where: { $0.copy && $0.opens == nil }) { Muted("برای کپی، روی آیکن کنار شماره بزنید.", small: true) }
                ForEach(c.numbers) { n in
                    Muted(n.words, small: true).padding(.top, 8)
                    if let u = n.opens { KButton("باز کردن تلگرام پشتیبانی", primary: true) { openURL(u) } }
                    else { HStack(spacing: 10) {
                        if n.copy { Button { copy(n.id, n.id) } label: {
                            Image(systemName: copied == n.id ? "checkmark" : "doc.on.doc").font(.system(size: 18)).foregroundColor(k.accentUi)
                                .frame(width: 44, height: 44)
                                .background(RoundedRectangle(cornerRadius: 12).fill(k.panel2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("کپی " + n.label) }
                        Text(n.show).font(k.font(n.show.count > 22 ? k.base - 1 : k.base + 4, .bold)).foregroundColor(k.text)
                            .environment(\.layoutDirection, .leftToRight)
                            .lineLimit(1).minimumScaleFactor(0.5)
                    }
                    .frame(maxWidth: .infinity) }
                    if !n.note.isEmpty { Muted(n.note, small: true) }
                }
            }
        }
        // (owner 2026-12-23: "each kind of payment apart: with the receipt they say which"; a sheba keeps the app open longer)
        let ways = to.waysAt(at)
        if ways.count > 1 {
            LabelText("۳. واریز را با کدام روش انجام دادید؟")
            ForEach(ways) { w in
                Button {
                    way = w.id
                    note = ""
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text((w.id == way ? "◉  " : "○  ") + w.name).font(k.font(k.base, .bold)).foregroundColor(k.text)
                        if !w.note.isEmpty { Muted(w.note, small: true) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 12).fill(w.id == way ? k.panel2 : k.panel))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(w.id == way ? k.accentUi : k.line, lineWidth: w.id == way ? 2 : 1))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(w.id == way ? .isSelected : [])
            }
        }
        LabelText(ways.count > 1 ? "۴. عکس رسید:" : "۳. عکس رسید:")
        if let receipt {
            Image(uiImage: receipt).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 180)
                .clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityLabel("عکس رسید")
        }
        // (owner 2026-12-24: "bigger, someone may not see it: about as big as the sending one")
        PhotosPicker(selection: $picked, matching: .images) {
            HStack(spacing: 8) {
                Image(systemName: "photo")
                Text(receipt == nil ? "انتخاب عکس رسید" : "عوض کردن عکس")
            }
            .font(k.font(k.base, .bold)).foregroundColor(k.text)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(RoundedRectangle(cornerRadius: 9).fill(receipt == nil ? k.accentSoft : k.panel2))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(receipt == nil ? k.accentUi : k.line, lineWidth: receipt == nil ? 2 : 1))
        }
        .disabled(busy)
        KButton("پرداخت کردم، ارسال رسید", primary: true) { send() }.disabled(busy)
        Muted("اشتراک بعد از بررسی رسید شروع می‌شود.", small: true)
    }

    @ViewBuilder private var pays: some View {
        let l = answer?["pays"] as? [[String: Any]] ?? []
        if !l.isEmpty {
            H3("پرداخت‌های من")
            ForEach(Array(l.enumerated()), id: \.offset) { _, p in
                let why = p["why"] as? String ?? ""
                Muted("\(Sub.day((p["at"] as? NSNumber)?.doubleValue ?? 0))، \(p["plan"] as? String ?? "") (\(Sub.paid(p))) · \(p["text"] as? String ?? "")" + (why.isEmpty ? "" : ": " + why), small: true)
                if p["pic"] as? Bool == true { see(p) }
            }
        }
    }

    /** 1.0.14 (owner 2026-12-25: "the member must be able to see their own receipt, with a button on the subscription page") */
    private func see(_ p: [String: Any]) -> some View {
        KButton("دیدن رسید") {
            Task { @MainActor in
                if busy { return }
                busy = true
                let (i, why) = await Gamefa.receipt((p["id"] as? NSNumber)?.intValue ?? 0)
                busy = false
                if let i { seen = i } else { note = why }
            }
        }
        .disabled(busy)
    }

    @MainActor private func load() async {
        if busy { return }
        busy = true
        let (code, j) = await Sub.ask(shop: true)
        busy = false
        gone = Sub.gone(code, j)
        if gone != nil { return }
        if code == 200 || code == 404 {
            answer = j
            if note == Gamefa.failText(0) || note == Gamefa.failText(-1) { note = "" }
        } else {
            note = Gamefa.failText(code)
        }
    }

    private func send() {
        guard let p = chosen, !busy else { return }
        let ways = to.waysAt(payAt)
        let own = place?.way ?? ""
        let sent = !own.isEmpty ? own : ways.count == 1 ? ways[0].id : ways.contains { $0.id == way } ? way : ""
        guard ways.isEmpty || !sent.isEmpty else {
            note = "نوع واریز را انتخاب کنید: " + ways.map(\.name).joined(separator: "، ") + "."
            return
        }
        guard let img = receipt, let data = img.receiptJpeg() else {
            note = "عکس رسید را انتخاب کنید."
            choosing = true
            return
        }
        busy = true
        note = ""
        Task { @MainActor in
            defer { busy = false }
            let (id, err) = await Sub.attach(data) { n in DispatchQueue.main.async { if busy { m.savedLabel = "ارسال رسید: " + Sub.fa(String(n)) + "٪" } } }
            m.savedLabel = ""
            guard err.isEmpty else {
                note = err
                return
            }
            let (code, j) = await Gamefa.server("/sub?tg=1&nc=1&pp=1", ["key": Gamefa.token, "plan": p.id, "attach": id, "way": sent, "v": Gamefa.version, "platform": "ios"], timeout: 40)
            Sub.heard(code, j)
            if code == 200, j["ok"] as? Bool == true {
                answer = j
                receipt = nil
                way = ""
                note = "✓ رسید شما ثبت شد."
            } else {
                note = (j["error"] as? String).flatMap { $0.unicodeScalars.contains { $0.value > 0x600 } ? $0 : nil } ?? Gamefa.failText(code)
            }
        }
    }
}

extension UIImage {
    /** a receipt's picture small enough to send, still readable */
    func receiptJpeg() -> Data? {
        let most: CGFloat = 1800
        let f = min(1, most / max(size.width, size.height, 1))
        let to = CGSize(width: size.width * f, height: size.height * f)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: to, format: format).image { _ in draw(in: CGRect(origin: .zero, size: to)) }.jpegData(compressionQuality: 0.8)
    }
}
