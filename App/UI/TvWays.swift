import SafariServices
import SwiftUI

/**
 * Gamefa on the television, every way of it (owner 2026-12-25: "we support all the ways, with full explanations, and the
 * player picks"): in an LG TV's own browser, or its app installed from this phone, no computer needed. The ways, their steps
 * and every text come from the shared code (gamefa-tvinstall), the same in all the apps; this only shows them.
 */
struct TvWays: View {
    @Environment(\.kit) var k
    @ObservedObject private var s = TvWaysState.shared
    let port: UInt16
    let connect: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !s.brands.isEmpty {
                SectionTitle("گرفتن گیمفا روی تلویزیون")
                Muted("گیمفا هنوز روی تلویزیون شما نیست؟ نوع تلویزیون را انتخاب کنید؛ همهٔ راه‌ها این‌جاست، هر کدام را دوست داشتید انتخاب کنید. کامپیوتر لازم نیست.")
                Picker("", selection: $s.brand) {
                    ForEach(s.brands.indices, id: \.self) { Text(s.brands[$0].name).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().padding(.top, 12)
                let ways = s.brands[min(s.brand, s.brands.count - 1)].ways
                ForEach(ways) { w in way(w, only: ways.count == 1) }
            }
        }
        .onAppear { s.load(port) }
        // (inside the app: Samsung's answer comes back to this phone, and iOS stops an app behind Safari)
        .sheet(isPresented: $s.signing) { if let u = URL(string: s.page) { SignInPage(url: u).ignoresSafeArea() } }
    }

    private func way(_ w: TvWay, only: Bool) -> some View {
        let on = only || s.open == w.kind
        return VStack(alignment: .leading, spacing: 0) {
            Button { s.open = s.open == w.kind ? "" : w.kind } label: {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(w.title).font(k.font(k.base + 1, .bold)).foregroundColor(k.text)
                        Muted(w.who, small: true)
                    }
                    Spacer(minLength: 0)
                    Text("آزمایشی").font(k.font(k.base - 2.5, .bold)).foregroundColor(k.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(only)
            if on { steps(w) }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14).fill(k.panel))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? k.accentUi : k.line, lineWidth: on ? 1.5 : 1))
        .padding(.top, 10)
    }

    @ViewBuilder private func steps(_ w: TvWay) -> some View {
        ForEach(Array(w.steps.enumerated()), id: \.offset) { i, t in
            HStack(alignment: .top, spacing: 10) {
                Text(TvWaysState.fa(i + 1)).font(k.font(k.base - 1, .bold)).foregroundColor(.white)
                    .frame(width: 24, height: 24).background(Circle().fill(k.accentUi))
                Text(t).font(k.font(k.base)).foregroundColor(k.text).lineSpacing(4).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 12)
        }
        ForEach(w.notes, id: \.self) { Muted("• " + $0, small: true).padding(.top, 8).textSelection(.enabled) }
        Callout(w.trial).padding(.top, 12)
        if !w.install {
            KButton("وصل کردن تلویزیون", primary: true) { connect() }.padding(.top, 12)
        } else if s.running, s.jobKind == w.kind {
            working
        } else if let r = s.result, s.jobKind == w.kind {
            Callout(r.ok ? r.text + (s.renewing ? "" : "\n" + w.after) : r.text, r.ok ? k.ok : k.err).padding(.top, 12).textSelection(.enabled)
            if r.ok { KButton("وصل کردن تلویزیون", primary: true) { connect() }.padding(.top, 10) }
            KButton(r.ok ? "برگشت" : "دوباره") { s.result = nil }.padding(.top, 8)
        } else {
            form(w)
        }
    }

    @ViewBuilder private func form(_ w: TvWay) -> some View {
        if !w.apps.isEmpty {
            Picker("", selection: $s.app) { ForEach(w.apps, id: \.0) { Text($0.1).tag($0.0) } }
                .pickerStyle(.segmented).labelsHidden().padding(.top, 14)
            Muted(w.appsNote, small: true).padding(.top, 6)
        }
        KButton("پیدا کردن تلویزیون") { s.find(w.kind) }.padding(.top, 14)
        if s.looking {
            Muted("در حال گشتن در وای‌فای خانه… (چند ثانیه)", small: true).padding(.top, 6)
        } else if let f = s.found {
            if f.isEmpty { Muted("پیدا نشد. تلویزیون روشن و روی همین وای‌فای باشد و فیلترشکن خاموش؛ یا آدرسش را خودتان بنویسید. (در تنظیمات آیفون، «Local Network» گیمفا هم روشن باشد.)", small: true).padding(.top, 6) }
            ForEach(f, id: \.address) { t in
                HStack(spacing: 10) {
                    Image(systemName: Icon.tv).foregroundColor(k.muted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.name).font(k.font(k.base, .bold)).foregroundColor(k.text)
                        Muted(t.address + (t.ready ? " · آمادهٔ نصب" : " · مرحله‌های بالا را هنوز کامل نکرده"), small: true)
                    }
                    Spacer(minLength: 0)
                    KButton("انتخاب", full: false) { s.address = t.address }
                }
                .padding(.top, 8)
            }
        }
        Muted("آدرس تلویزیون", small: true).padding(.top, 12)
        KInput(value: s.address, placeholder: "192.168.1.30", ltr: true) { s.address = $0 }.id("a" + (s.found?.first?.address ?? "") + s.picked)
        if !w.code.isEmpty {
            Muted(w.code, small: true).padding(.top, 10)
            KInput(value: "", placeholder: "AB12CD", ltr: true) { s.code = $0 }
        }
        KButton("نصب روی تلویزیون", primary: true) { s.start(w.kind, w.kind) }.padding(.top, 12)
        if !w.renew.isEmpty { KButton(w.renew) { s.start("lg_renew", w.kind) }.padding(.top, 8) }
    }

    private var working: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(s.say).font(k.font(k.base, .bold)).foregroundColor(k.text).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            if let p = s.percent { ProgressView(value: Double(p), total: 100).tint(k.accentUi) } else { ProgressView() }
            if let u = URL(string: s.page), !s.page.isEmpty {
                KButton("باز کردن صفحهٔ سامسونگ", primary: true) { s.signing = u.scheme == "https" || u.scheme == "http" }
            }
            KButton("توقف") { s.stop() }
        }
        .padding(.top, 14)
    }
}

/** Samsung's own sign-in page; nothing typed there is seen by Gamefa */
private struct SignInPage: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ c: SFSafariViewController, context: Context) {}
}

struct TvWay: Identifiable {
    let kind, title, who, trial, code, renew, appsNote, after: String
    let steps, notes: [String]
    let apps: [(String, String)]
    let install: Bool
    var id: String { kind }

    init(_ o: [String: Any]) {
        func s(_ key: String) -> String { o[key] as? String ?? "" }
        kind = s("kind"); title = s("title"); who = s("who"); trial = s("trial"); code = s("code")
        renew = s("renew"); appsNote = s("apps_note"); after = s("after")
        steps = o["steps"] as? [String] ?? []
        notes = o["notes"] as? [String] ?? []
        apps = (o["apps"] as? [[String]] ?? []).filter { $0.count == 2 }.map { ($0[0], $0[1]) }
        install = o["install"] as? Bool ?? false
    }
}

/** (kept while the app runs: another tab and back shows the same place, and an installation goes on) */
final class TvWaysState: ObservableObject {
    static let shared = TvWaysState()
    struct Brand { let name: String; let ways: [TvWay] }
    struct Found { let address, name: String; let ready: Bool }

    @Published var brands: [Brand] = []
    @Published var brand = 0 { didSet { found = nil; address = ""; code = "" } }
    @Published var open = ""
    @Published var app = "beside"
    @Published var address = "" { didSet { if found?.contains(where: { $0.address == address }) == true { picked = address } } }
    @Published var picked = ""
    @Published var found: [Found]?
    @Published var looking = false
    @Published var running = false
    @Published var say = ""
    @Published var page = "" { didSet { if page.isEmpty { signing = false } } }
    @Published var signing = false
    @Published var percent: Int?
    @Published var result: (ok: Bool, text: String)?
    var code = ""
    private(set) var jobKind = "", renewing = false
    /** the last installation's steps and what the TV said, for the support report (never a password or a key) */
    private(set) var log: [String] = []
    private var job: TvInstall?
    private let io = DispatchQueue(label: "tvways", qos: .userInitiated)

    static func fa(_ n: Int) -> String { String(String(n).map { c in c.wholeNumberValue.flatMap { "۰۱۲۳۴۵۶۷۸۹".map { $0 }[$0] } ?? c }) }

    private static func list(_ json: String) -> [[String: Any]] {
        (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [[String: Any]] ?? []
    }

    /** (each time it is shown: the phone's address at home may be another one) */
    func load(_ port: UInt16) {
        io.async {
            let all = Self.list(tvInstallWays(port: port)).map { Brand(name: $0["name"] as? String ?? "", ways: ($0["ways"] as? [[String: Any]] ?? []).map(TvWay.init)) }
            DispatchQueue.main.async { self.brands = all }
        }
    }

    func find(_ kind: String) {
        looking = true
        found = nil
        io.async {
            let f = Self.list(tvInstallFind(kind: kind)).map { Found(address: $0["address"] as? String ?? "", name: $0["name"] as? String ?? "", ready: $0["ready"] as? Bool ?? false) }
            DispatchQueue.main.async {
                self.looking = false
                self.found = f
                if f.count == 1 { self.address = f[0].address }
            }
        }
    }

    func start(_ ask: String, _ kind: String) {
        guard !running else { return }
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("tvinstall").path
        let o = ["kind": ask, "address": address.trimmingCharacters(in: .whitespaces), "passphrase": code.trimmingCharacters(in: .whitespaces), "app": app]
        guard let d = try? JSONSerialization.data(withJSONObject: o) else { return }
        jobKind = kind
        renewing = ask == "lg_renew"
        result = nil
        say = ""
        page = ""
        percent = nil
        running = true
        UIApplication.shared.isIdleTimerDisabled = true
        let j = TvInstall.start(dir: dir, ask: String(decoding: d, as: UTF8.self))
        job = j
        follow(j)
    }

    func stop() { job?.stop() }

    private func follow(_ j: TvInstall) {
        guard j === job, let o = (try? JSONSerialization.jsonObject(with: Data(j.state().utf8))) as? [String: Any] else { return }
        log = o["log"] as? [String] ?? []
        if o["done"] as? Bool == true {
            let ok = o["ok"] as? Bool ?? false
            result = (ok, (ok ? o["say"] : o["error"]) as? String ?? "")
            running = false
            page = ""
            job = nil
            UIApplication.shared.isIdleTimerDisabled = false
            return
        }
        say = o["say"] as? String ?? ""
        percent = o["percent"] as? Int
        page = o["open"] as? String ?? ""
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.follow(j) }
    }
}
