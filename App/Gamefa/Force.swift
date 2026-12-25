import SwiftUI

/**
 * 1.0.15 (owner 2026-12-25: "the forced update's lock for the iPhone and the TV without a phone too"): the server's /dl/min.json
 * "ios": a version below it is not used until the new one is installed. The last answer is kept, so no internet does not get round
 * it. An iPhone app cannot install itself: the lock says how, and opens the page to get it from.
 */
enum Force {
    private static let d = UserDefaults.standard
    private static let key = "force_min"

    static func older(_ a: String, than b: String) -> Bool { a.compare(b, options: .numeric) == .orderedAscending }

    /** the lowest version to keep: min.json's, never above the newest there is to install; nothing when either did not answer */
    static func least(_ min: [String: Any], newest: String?) -> String? {
        guard let n = newest, !n.isEmpty, min["android"] != nil else { return nil }
        let m = min["ios"] as? String ?? "0.0.0"
        return older(n, than: m) ? n : m
    }

    static func locked(_ version: String = Gamefa.version, _ least: String? = nil) -> Bool {
        older(version, than: least ?? d.string(forKey: key) ?? "0.0.0")
    }

    /** Both files asked now: (is this version too old, the newest one's number when it is newer than this) */
    static func ask() async -> (Bool, String?) {
        let (c1, news) = await Gamefa.server("/dl/ios.json")
        let v = c1 == 200 ? news["version"] as? String : nil
        let (c2, min) = await Gamefa.server("/dl/min.json")
        if c2 == 200, let m = least(min, newest: v) { d.set(m, forKey: key) }
        return (locked(), v.flatMap { older(Gamefa.version, than: $0) ? $0 : nil })
    }
}

struct ForceView: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.kit) var k
    @State private var asking = false

    static let steps = [
        "گیمفا روی آیفون خودش نمی‌تواند خودش را به‌روز کند؛ نسخهٔ تازه را مثل دفعهٔ اول با کامپیوتر و Sideloadly نصب کنید.",
        "برنامهٔ فعلی را پاک نکنید: نسخهٔ تازه را با همان Apple ID روی همین نصب کنید تا ورود و تنظیمات شما بماند.",
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Image("Logo").resizable().frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: 20)).padding(.top, 70)
                Text("به‌روزرسانی لازم است").font(k.font(k.base + 9, .heavy)).foregroundColor(k.text)
                Text("نسخهٔ شما \(Gamefa.version)" + (m.newVersion.isEmpty ? "" : "، نسخهٔ تازه \(m.newVersion)")).font(k.font(k.base)).foregroundColor(k.muted)
                Text("این نسخه دیگر کار نمی‌کند. برای ادامه، نسخهٔ تازه را نصب کنید.").font(k.font(k.base + 1, .bold)).foregroundColor(k.text).multilineTextAlignment(.center)
                ForEach(Self.steps, id: \.self) { Callout($0) }
                KButton("دریافت نسخهٔ تازه و آموزش نصب", primary: true) { if let u = URL(string: Gamefa.landing) { UIApplication.shared.open(u) } }
                    .padding(.top, 8).accessibilityIdentifier("force-get")
                KLink(asking ? "در حال بررسی…" : "بررسی دوباره") {
                    guard !asking else { return }
                    asking = true
                    Task { @MainActor in
                        await m.checkVersion()
                        asking = false
                    }
                }
            }
            .frame(maxWidth: 420)
            .padding(.horizontal, 28).padding(.bottom, 40)
            .frame(maxWidth: .infinity)
        }
        .background(k.bg.ignoresSafeArea())
    }
}
