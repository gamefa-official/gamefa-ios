import SwiftUI
import UIKit

/** The app's own log, for a support message: everything it writes to stderr (NSLog), the last of it. */
enum AppLog {
    private static var file: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("app.log") }

    static func start() {
        if Gamefa.demo { return }
        let f = file
        let attrs = try? FileManager.default.attributesOfItem(atPath: f.path)
        let n = (attrs?[.size] as? NSNumber)?.intValue ?? 0
        if n > 2_000_000 { try? FileManager.default.removeItem(at: f) }
        freopen(f.path, "a", stderr)
        NSLog("---- Gamefa iOS %@ started", Gamefa.version)
    }

    static func tail() -> String {
        guard let d = try? Data(contentsOf: file) else { return "(no log)" }
        return String(decoding: d.suffix(90_000), as: UTF8.self)
    }
}

/** A message to gamefa's support with the app's state and log, and the answers so far. */
struct SupportPanel: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.kit) var k
    @Environment(\.openURL) var openURL
    @State private var text = ""
    @State private var sending = false
    @State private var note = ""
    @State private var replies: [(id: Int, question: String, text: String)] = []
    /** 1.0.22 (owner 2026-12-29): two tabs, the message and the games asked for */
    @State private var part = "message"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Segmented(options: [("message", "پیام به پشتیبانی"), ("wish", "بازی پیشنهادی")], value: part) { part = $0 }
            if part == "wish" { WishPart() } else { message }
        }
        .padding(.top, 8)
        .task { await load() }
    }

    @ViewBuilder private var message: some View {
            Muted("مشکل را کامل بنویسید؛ وضعیت برنامه هم خودش فرستاده می‌شود. جواب‌ها را در «تاریخچهٔ جواب‌های پشتیبانی» (همین پایین) می‌توانید ببینید.")
            TextEditor(text: $text)
                .font(k.font(k.base)).foregroundColor(k.text)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 130)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 14).fill(k.panel2))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(k.line, lineWidth: 1))
            KButton(sending ? "در حال ارسال…" : "ارسال به پشتیبانی", primary: true) { send() }.disabled(sending)
            if !note.isEmpty { Callout(note, note.hasPrefix("✓") ? k.ok : k.err) }
            KButton("گروه تلگرامی برنامه") { if let u = URL(string: Gamefa.telegram) { openURL(u) } }
            H3("تاریخچهٔ جواب‌های پشتیبانی")
            if replies.isEmpty { Muted("هنوز جوابی نیامده است.", small: true) }
            ForEach(replies, id: \.id) { r in
                Box(pad: 14) {
                    if !r.question.isEmpty { Muted(r.question, small: true) }
                    Text(r.text).font(k.font(k.base)).foregroundColor(k.text).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                }
            }
    }

    private func load() async {
        let (code, j) = await Gamefa.server("/replies?all=1&key=" + Gamefa.token)
        guard code == 200, let l = j["replies"] as? [[String: Any]] else { return }
        replies = l.map { (($0["id"] as? NSNumber)?.intValue ?? 0, $0["question"] as? String ?? "", $0["text"] as? String ?? "") }
    }

    private func send() {
        let msg = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard msg.count >= 3 else {
            note = "اول مشکل را بنویسید."
            return
        }
        sending = true
        note = ""
        let state = "\(m.state) \(m.detail ?? "") · \(m.statusText)"
        let core = m.core
        let areas = m.cfg.areaList().map { "\(Cfg.s($0, "id"))\(Cfg.b($0, "enabled") ? "+" : "-")" }.joined(separator: " ")
        let console = "\(Prefs.console) ps5=\(Ps5.saved != nil) account=\(Ps5.accountId.isEmpty ? "none" : "set")"
        let sys = UIDevice.current.systemName + " " + UIDevice.current.systemVersion
        Task { @MainActor in
            let perf = await Task.detached { core?.engine.perfJson() ?? "" }.value
            let tvs = await Task.detached { core?.pairedTvs().map { "\($0.name) \($0.online ? "online" : "offline")" }.joined(separator: ", ") ?? "" }.value
            let t = "Gamefa iOS \(Gamefa.version) · \(sys)\nLive: \(state)\nServer: \(Server.choice) \(Server.nowText)\nConsole: \(console)\nAreas: \(areas)\nTVs: \(tvs)\nDub: \(Dub.shared.status)\nPhone translation: \(PhoneTr.shared.report)\nSubscription: \(Sub.line)\nXbox way: \(xboxWayLog())\nInstall: \(Install.summary)\nTV install: \(TvWaysState.shared.log.suffix(60).joined(separator: " | "))\nCore perf: \(perf.prefix(3000))\n"
            let body: [String: Any] = ["kind": "support", "platform": "ios", "v": "iOS " + Gamefa.version, "device": Gamefa.device() + " · " + sys,
                                       "key": Gamefa.token, "text": t, "message": msg, "logcat": AppLog.tail()]
            let (code, j) = await Gamefa.server("/report", body, timeout: 40)
            sending = false
            if code == 200, j["ok"] as? Bool == true {
                text = ""
                note = "✓ پیام شما به پشتیبانی گیمفا ارسال شد."
            } else {
                note = "پیام ارسال نشد. " + Gamefa.failText(code)
            }
        }
    }
}

/**
 * 1.0.22 (owner 2026-12-29: "a part for the names of suggested games, so I see which one is asked for most"): the games this member
 * would like in the app, up to the server's own number of them (gtr 0.83.0 /wish).
 */
struct Wish {
    struct Game: Identifiable { let id: String; let name: String; let have: Bool }
    let max: Int
    let mine: [Game]
    let said: String, error: String

    /** nil: not an answer of the server */
    init?(_ j: [String: Any]) {
        guard let a = j["mine"] as? [[String: Any]] else { return nil }
        max = (j["max"] as? NSNumber)?.intValue ?? 5
        mine = a.map { Game(id: $0["id"] as? String ?? "", name: $0["name"] as? String ?? "", have: $0["have"] as? Bool ?? false) }
        said = j["said"] as? String ?? ""
        error = j["error"] as? String ?? ""
    }

    static func path(_ key: String, add: String = "", del: String = "") -> String {
        func e(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? "" }
        return "/wish?p=ios&key=" + e(key) + (add.isEmpty ? "" : "&add=" + e(add)) + (del.isEmpty ? "" : "&del=" + e(del))
    }
}

struct WishPart: View {
    @Environment(\.kit) var k
    @State private var name = ""
    @State private var busy = false
    @State private var note = ""
    @State private var state: Wish?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Muted("دوست دارید کدام بازی به گیمفا اضافه شود؟ اسمش را فارسی یا انگلیسی بنویسید. پیشنهادها شمرده می‌شوند؛ پیشنهاد به معنی اضافه شدن حتمی نیست.")
            TextField("مثلاً: Uncharted یا آنچارتد", text: $name)
                .font(k.font(k.base)).foregroundColor(k.text)
                .autocorrectionDisabled().submitLabel(.send).onSubmit { add() }
                .padding(.horizontal, 12).padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 9).fill(k.panel2))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(k.line, lineWidth: 1))
            KButton(busy ? "کمی صبر کنید…" : "ثبت پیشنهاد", primary: true) { add() }.disabled(busy)
            if !note.isEmpty { Callout(note, state?.said == note ? k.ok : k.warn) }
            if let s = state, !s.mine.isEmpty {
                Text("پیشنهادهای شما (\(Sub.fa(String(s.mine.count))) از \(Sub.fa(String(s.max))))").font(k.font(k.base, .bold)).foregroundColor(k.text)
                ForEach(s.mine) { g in
                    Box(pad: 10) {
                        HStack(spacing: 10) {
                            Text(g.name).font(k.font(k.base, .bold)).foregroundColor(k.text).frame(maxWidth: .infinity, alignment: .leading)
                            if g.have { Muted("✓ در برنامه هست", small: true) }
                            Button { go(del: g.id) } label: { Image(systemName: "trash").font(.system(size: 17)).foregroundColor(k.muted).frame(width: 44, height: 44) }
                                .buttonStyle(.plain).disabled(busy).accessibilityLabel("برداشتن " + g.name)
                        }
                    }
                }
            }
        }
        .task { if state == nil { go() } }
    }

    private func add() {
        let n = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        if n.count < 2 { note = "اول اسم بازی را بنویسید." } else { go(add: n) }
    }

    private func go(add: String = "", del: String = "") {
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            let (code, j) = await Gamefa.server(Wish.path(Gamefa.token, add: add, del: del))
            busy = false
            guard code == 200, let s = Wish(j) else {
                note = "انجام نشد. " + Gamefa.failText(code)
                return
            }
            state = s
            note = s.error.isEmpty ? s.said : s.error
            if !add.isEmpty && s.error.isEmpty { name = "" }
        }
    }
}

extension Gamefa {
    /** the model ("iPhone16,2") */
    static func device() -> String {
        var s = utsname()
        uname(&s)
        return withUnsafePointer(to: &s.machine) { $0.withMemoryRebound(to: CChar.self, capacity: Int(_SYS_NAMELEN)) { String(cString: $0) } }
    }
}

/** How to use it, step by step, and the usual questions. */
struct GuidePanel: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.kit) var k

    /** 1.0.19 (owner 2026-12-27: "the guide still says only GTA VI"): the app's own list, so a new game is in it by itself */
    static func games(_ cfg: Cfg) -> (String, [String]) {
        ("کدام بازی‌ها فارسی می‌شوند؟", ["این بازی‌ها زیرنویس و دوبلهٔ فارسی دارند. بازی خودتان را بالای «شروع ترجمه» انتخاب کنید؛ «تنظیمات» همان بازی می‌گوید چه چیزی باید در خود بازی روشن باشد."]
            + Cfg.games.map { "\u{200F}\(cfg.gameName($0))\u{200F}: \(GameOwn.reads($0))" }
            + ["بازی شما در فهرست نیست؟ زیر فهرست «بازی‌های دیگر» را بزنید: خود گوشی زیرنویسش را ترجمه می‌کند (ساده‌تر و بدون دوبله)."])
    }

    private static let parts: [(String, [String])] = [
        ("شروع با PS5", [
            "روی PS5: Settings › System › Remote Play را روشن کنید.",
            "یک حساب PSN دوم (رایگان) بسازید و یک بار روی همان PS5 با آن وارد شوید. با حسابی که با آن بازی می‌کنید وصل نشوید، وگرنه دسته قطع می‌شود.",
            "در برنامه «منبع» › PS5: آیدی حساب دوم را بنویسید، PS5 را انتخاب کنید و کد ۸ رقمی را وارد کنید. کد را باید با همان حساب دوم بگیرید: Settings › System › Remote Play › Pair Device.",
            "بازی را با حساب اصلی خودتان باز کنید و در برنامه «شروع ترجمه» را بزنید.",
        ]),
        ("شروع با ایکس‌باکس", [
            "روی ایکس‌باکس: Settings › Devices & connections › Remote features را روشن کنید و در Settings › General › Power options حالت Sleep را انتخاب کنید.",
            "در برنامه «منبع» › Xbox: کد کوتاه را بگیرید و در microsoft.com/link بنویسید (روی همین گوشی یا هر دستگاه دیگری). با همان حساب مایکروسافتی وارد شوید که روی ایکس‌باکس دارید؛ رمز در برنامه نوشته نمی‌شود.",
            "ایکس‌باکس خود را از فهرست انتخاب کنید (فقط یک بار). بازی را روی کنسول باز کنید و در برنامه «شروع ترجمه» را بزنید.",
            "PS4 در برنامهٔ آیفون پشتیبانی نمی‌شود؛ برنامهٔ اندروید آن را دارد.",
        ]),
        ("دیدن زیرنویس", [
            "روی گوشی: زیر «شروع ترجمه»، دکمهٔ «فقط زیرنویس فارسی (بدون تصویر بازی)» را بزنید و گوشی را کنار تلویزیون بگذارید.",
            "در همان صفحه، یک بار لمس صفحه دکمه‌های بالا را پنهان می‌کند تا روی صفحهٔ گوشی سایه نیندازند؛ لمس دوباره برشان می‌گرداند.",
            "روی تلویزیون: برنامهٔ تلویزیون گیمفا را نصب کنید (app.gamefa.net) و در «نمایش روی» با کد ۶ رقمی به گوشی وصلش کنید.",
            "بدون کامپیوتر: پایین «نمایش روی»، «گرفتن گیمفا روی تلویزیون» همهٔ راه‌ها را قدم به قدم دارد: LG در مرورگر خود تلویزیون، و نصب روی LG، سامسونگ و Android TV از همین گوشی (آزمایشی).",
            "گوشی و کنسول (و تلویزیون) باید روی یک وای‌فای باشند و VPN گوشی خاموش باشد.",
            "برنامه را هنگام بازی باز نگه دارید؛ iOS برنامه‌های پس‌زمینه را متوقف می‌کند.",
        ]),
        ("دوبله", [
            "در تنظیمات زیرنویس بازی «Speaker Names» را روشن کنید (اگر بازی آن را دارد) تا هر شخصیت با صدای خودش حرف بزند.",
            "GTA VI: بدون نام گوینده دوبله پخش نمی‌شود. بازی‌های دیگر: جملهٔ بدون نام هم گفته می‌شود: با صدای خود شخصیت، اگر از متن بازی معلوم باشد؛ وگرنه با یک صدای ثابت. The Witcher 3 و Elden Ring نام گوینده ندارند، پس همیشه یک صدا دارند.",
            "Kingdom Come: Deliverance II: زیرنویس و «Speaker name» در Settings › Game Settings هستند و «Speaker name» از اول خاموش است.",
            "دوبله از گوشی پخش می‌شود. صدای رسانهٔ گوشی را زیاد کنید.",
        ]),
        ("کمک بازی: کجا بودم؟ گیر کردم، کلمه‌ها", [
            "زیر «شروع ترجمه» دکمهٔ «کمک بازی» را بزنید. «کجا بودم؟» از روی جمله‌هایی که دیده‌اید می‌گوید داستان تا کجا رسیده بود.",
            "«گیر کردم» تصویر همین لحظهٔ بازی را نگاه می‌کند و قدم بعدی را می‌گوید؛ ترجمه باید روشن و بازی روی صفحه باشد. گاهی ممکن است اشتباه کند.",
            "در «کلمه‌ها» روی هر کلمهٔ انگلیسی بزنید تا معنی‌اش بیاید، در دفترتان نگهش دارید و بعد تمرین کنید.",
        ]),
        ("ترجمهٔ خود گوشی و بازی‌های دیگر", [
            "وقتی اینترنت قطع باشد یا هوش مصنوعی گیمفا جواب ندهد، خود گوشی همان جمله را ترجمه می‌کند. ساده‌تر از ترجمهٔ گیمفاست، ذخیره نمی‌شود و دوبله ندارد.",
            "مدلش (حدود ۳۰ مگابایت) یک بار خودش دانلود می‌شود. در «بیشتر» › «ترجمهٔ خود گوشی» آن را ببینید، امتحان کنید یا خاموش کنید.",
            "بازی شما در فهرست نیست؟ زیر فهرست بازی‌ها «بازی‌های دیگر» را بزنید: زیرنویس انگلیسی پایین تصویر فارسی می‌شود. اگر زیرنویس بازی جای دیگری است، در «بیشتر» › «ناحیه‌های خواندن» جایش را عوض کنید.",
        ]),
        ("پیام‌های رایج", [
            "PS5 پیدا نشد: روشن باشد، روی همان وای‌فای باشد و در تنظیمات آیفون › گیمفا › Local Network روشن باشد.",
            "کد پذیرفته نشد: کد را با حساب دوم بگیرید و همان لحظه وارد کنید؛ هر بار کد تازه می‌شود.",
            "Remote Play در حال استفاده است: برنامهٔ رسمی PS Remote Play را روی همهٔ دستگاه‌ها ببندید.",
            "برنامه باز نمی‌شود یا منقضی شده است: اگر با کامپیوتر و Apple ID رایگان نصب کرده‌اید، نصب ۷ روز اعتبار دارد؛ همان فایل را دوباره نصب کنید (اطلاعات شما می‌ماند).",
        ]),
        ("نصب و تمدید", [
            "ساده‌ترین راه سیبچه است: از روی خود آیفون نصب و به‌روز می‌شود و تمدید ۷ روزه نمی‌خواهد. لینکش در app.gamefa.net، بخش آیفون است. نکته‌های پایین برای نصب با کامپیوتر است.",
            "پیام «Untrusted Developer»: Settings › General › VPN & Device Management، زیر «Developer App» روی Apple ID خودتان بزنید، بعد «Trust» و دوباره «Trust».",
            "پیام «Developer Mode Required»: Settings › Privacy & Security › Developer Mode را روشن کنید، گوشی را ری‌استارت کنید و بعد «Turn On» را بزنید.",
            "پیام «Unable to Verify App» یا «Trust» کار نکرد: آیفون باید به اینترنت وصل باشد تا اپل نصب را تأیید کند؛ VPN را یک بار روشن یا خاموش کنید و دوباره بزنید.",
            "با Apple ID رایگان هر نصب ۷ روز کار می‌کند؛ روزهای باقی‌مانده در «بیشتر» › «اعتبار نصب» است و همان‌جا می‌توانید بخواهید یک روز قبل یادآوری شود.",
            "تمدید: همان فایل را با همان Apple ID دوباره نصب کنید و برنامه را پاک نکنید؛ ورود و تنظیمات می‌ماند. با SideStore تمدید روی خود آیفون انجام می‌شود.",
            "نسخهٔ تازه هم همین‌طور نصب می‌شود، روی همین برنامه. آموزش کامل با عکس: app.gamefa.net، بخش آیفون.",
        ]),
        ("حقوق ترجمه‌ها", [
            "© گیمفا. ترجمه‌ها، دوبله‌ها و بسته‌های آفلاین فارسی گیمفا با هزینه و زمان زیاد ساخته شده‌اند و همهٔ حقوق آن‌ها محفوظ است. کپی، بازنشر، فروش یا استفاده از آن‌ها در برنامه، سایت یا بستهٔ دیگر بدون اجازهٔ کتبی گیمفا ممنوع است. نام بازی‌ها و متن اصلی آن‌ها متعلق به سازندگان بازی‌هاست و بخش‌هایی که از دیگران است مجوز خودش را دارد.",
        ]),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach([Self.games(m.cfg)] + Self.parts, id: \.0) { title, steps in
                SectionTitle(title)
                Box(pad: 16) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .top, spacing: 10) {
                            Text("•").font(k.font(k.base, .bold)).foregroundColor(k.accentUi)
                            Text(s).font(k.font(k.base)).foregroundColor(k.text)
                                .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.top, i == 0 ? 0 : 10)
                    }
                }
            }
        }
    }
}

/** (owner 2026-12-23) the dub of the street's people, the lines without a name and the texts: for whoever turns them on */
struct DubMoreRows: View {
    @Environment(\.kit) var k
    @State private var on: [Dub.Kind: Bool] = [.street: Dub.Kind.street.isOn, .plain: Dub.Kind.plain.isOn, .texts: Dub.Kind.texts.isOn]

    private func row(_ kind: Dub.Kind, _ name: String, _ about: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(name, isOn: Binding(get: { on[kind] ?? false }, set: { on[kind] = $0; kind.isOn = $0 })).tint(k.accentUi).font(k.font(k.base - 0.5))
            Text(about).font(k.font(k.base - 2)).foregroundColor(k.muted)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("دوبلهٔ بیشتر (سلیقه‌ای)؛ پیش‌فرض فقط شخصیت‌های داستان").font(k.font(k.base - 1.5)).foregroundColor(k.muted)
            row(.street, "مردم خیابان", "محلی‌ها، توریست‌ها، راننده‌ها و بی‌خانمان‌ها، با چند صدای مختلف. بازی نمی‌گوید گوینده زن است یا مرد، پس صدا گاهی با او جور نیست.")
            row(.plain, "جمله‌های بدون نام گوینده", "با یک صدای ثابت؛ اگر سرور گوینده را بشناسد، با صدای خودش.")
            row(.texts, "پیامک‌ها، هدف مأموریت و راهنمای بازی", "فقط آن‌هایی که ترجمه‌شان روشن است خوانده می‌شوند.")
        }.padding(.vertical, 6)
    }
}

/** More's rows of Gamefa's own: the account, the dub, the guide, support, the newest version, the licences. */
struct GamefaRows: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.kit) var k
    @Environment(\.openURL) var openURL
    @State private var askOut = false
    @State private var dub = Dub.on

    var body: some View {
        Box(pad: 16) {
            SettingRow(icon: "waveform", label: "دوبلهٔ فارسی") {
                Toggle("", isOn: Binding(get: { dub }, set: { dub = $0; Dub.on = $0 })).labelsHidden().tint(k.accentUi).accessibilityLabel("دوبلهٔ فارسی")
            }
            // (GTA VI's own: not shown with another game)
            if dub, GameOwn.switches(m.cfg.profileGame()) { DubMoreRows() }
            Line()
            SettingRow(icon: "star", label: "اشتراک", action: { m.go("sub") }) { Chevron() }
            Line()
            SettingRow(icon: "iphone", label: "ترجمهٔ خود گوشی", action: { m.go("phonetr") }) { Chevron() }
            Line()
            SettingRow(icon: "lightbulb", label: "کمک بازی: کجا بودم؟ گیر کردم، کلمه‌ها", action: { m.go("gamehelp") }) { Chevron() }
            Line()
            SettingRow(icon: "book", label: "راهنما", action: { m.go("guide") }) { Chevron() }
            Line()
            SettingRow(icon: "bubble.left.and.bubble.right", label: "پیام به پشتیبانی", action: { m.go("support") }) { Chevron() }
            Line()
            SettingRow(icon: "paperplane", label: "گروه تلگرامی برنامه", action: { if let u = URL(string: Gamefa.telegram) { openURL(u) } }) { Chevron() }
            Line()
            SettingRow(icon: "person.crop.circle", label: Gamefa.name.isEmpty ? "حساب گیمفا" : Gamefa.name, action: { askOut = true }) {
                HStack(spacing: 10) {
                    // (owner 2026-12-23: the words «مشترک گیمفا» with a crown for a member with a subscription, as on the site)
                    if Sub.member {
                        HStack(spacing: 4) {
                            Image(systemName: "crown.fill").font(.system(size: 12)).accessibilityHidden(true)
                            Text("مشترک گیمفا").font(k.font(k.base - 2, .bold)).lineLimit(1)
                        }
                        .foregroundColor(Color(red: 0.79, green: 0.56, blue: 0))
                    }
                    Text("خروج").font(k.font(k.base - 0.5)).foregroundColor(k.err)
                }
            }
            if !Sub.number.isEmpty {
                Text("شمارهٔ اشتراک: \u{2066}\(Sub.number)\u{2069}").font(k.font(k.base - 1)).foregroundColor(k.muted)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.bottom, 12)
            }
            InstallRow()
            Line()
            SettingRow(icon: "chevron.left.forwardslash.chevron.right", label: "مجوزهای متن‌باز", action: { if let u = URL(string: "https://github.com/gamefa-official/gamefa-ios") { openURL(u) } }) { Chevron() }
        }
        .confirmationDialog("از حساب گیمفا خارج می‌شوید؟", isPresented: $askOut, titleVisibility: .visible) {
            Button("خروج", role: .destructive) { m.logOut() }
        }
    }
}
