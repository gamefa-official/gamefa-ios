import Foundation
import SwiftUI
import UserNotifications

/**
 * How long this copy of the app keeps opening (2026-12-18, F182). An IPA installed with Sideloadly, AltStore or
 * SideStore carries the provisioning profile it was signed with (embedded.mobileprovision); with a free Apple ID it
 * ends after 7 days and the app no longer opens. The app reads that date, says in time to install it again, and
 * offers a reminder the day before (a notification, after the member's yes). No profile (TrollStore, TestFlight,
 * the App Store, the Simulator): nothing is said.
 */
enum Install {
    struct Profile: Equatable {
        let created: Date
        let expires: Date
        /** a free Apple ID's (it lives 7 days; a paid account's lives a year) */
        var free: Bool { expires.timeIntervalSince(created) < 8 * 86400 }
    }

    static let profile: Profile? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }
        return parse(data)
    }()

    /** The profile's dates: the plist inside its CMS envelope, between the XML's own first and last marks. */
    static func parse(_ data: Data) -> Profile? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return nil }
        let xml = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let p = (try? PropertyListSerialization.propertyList(from: xml, options: [], format: nil)) as? [String: Any],
              let expires = p["ExpirationDate"] as? Date else { return nil }
        return Profile(created: p["CreationDate"] as? Date ?? expires.addingTimeInterval(-7 * 86400), expires: expires)
    }

    /** Whole days left (0: it ends within a day); nil without a profile. */
    static func daysLeft(_ now: Date = Date()) -> Int? {
        guard let p = profile else { return nil }
        return max(0, Int((p.expires.timeIntervalSince(now) / 86400).rounded(.down)))
    }

    /** Said on Home from two days before the end. */
    static var soon: Bool { (daysLeft() ?? 99) <= 2 }

    /** "۵ روز دیگر", "کمتر از یک روز" */
    static var leftText: String {
        guard let d = daysLeft() else { return "" }
        return d == 0 ? "کمتر از یک روز" : "\(fa(d)) روز دیگر"
    }

    /** "سه‌شنبه ۹ دی، ساعت ۱۸:۲۰" (the solar calendar, the phone's own time) */
    static func when(_ d: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .persian)
        f.locale = Locale(identifier: "fa_IR")
        f.dateFormat = "EEEE d MMMM، 'ساعت' HH:mm"
        return f.string(from: d)
    }

    static func fa(_ n: Int) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "fa_IR")
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    /** What Home says near the end. */
    static var warning: String {
        guard let p = profile else { return "" }
        return "نصب گیمفا \(when(p.expires)) تمام می‌شود و بعد از آن برنامه باز نمی‌شود. قبل از آن همان فایل را با همان Apple ID دوباره نصب کنید"
            + " (برنامه را پاک نکنید تا ورود و تنظیمات بماند)، یا در SideStore «Refresh» بزنید."
    }

    /** For the support message (no names: only the kind and the dates). */
    static var summary: String {
        guard let p = profile else { return "no profile (TrollStore, TestFlight or App Store)" }
        let iso = ISO8601DateFormatter()
        return "\(p.free ? "free Apple ID" : "paid account") profile, made \(iso.string(from: p.created)), ends \(iso.string(from: p.expires)) (\(daysLeft() ?? 0) d left)"
    }

    // ---- the reminder

    private static let remindKey = "gf_install_remind"
    /** the member asked for it once: every new install is reminded too */
    static var remindOn: Bool { UserDefaults.standard.bool(forKey: remindKey) }

    /** Asked by the member: the permission, then the two notifications. false: not allowed (or no profile). */
    @discardableResult
    static func remind() async -> Bool {
        guard profile != nil else { return false }
        let c = UNUserNotificationCenter.current()
        guard (try? await c.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        UserDefaults.standard.set(true, forKey: remindKey)
        await schedule(c)
        return true
    }

    /** At every start: a new install's dates (the reminders of the last one would come at the wrong time). */
    static func refresh() {
        guard remindOn, profile != nil else { return }
        Task {
            let c = UNUserNotificationCenter.current()
            let s = await c.notificationSettings()
            if s.authorizationStatus == .authorized || s.authorizationStatus == .provisional { await schedule(c) }
        }
    }

    private static func schedule(_ c: UNUserNotificationCenter) async {
        guard let p = profile else { return }
        let ids = ["gf-install-1", "gf-install-2"]
        c.removePendingNotificationRequests(withIdentifiers: ids)
        let texts = [
            (86400.0, "نصب گیمفا فردا تمام می‌شود. امروز همان فایل را با همان Apple ID دوباره نصب کنید (یا در SideStore «Refresh» بزنید)؛ ورود و تنظیمات می‌ماند."),
            (3 * 3600.0, "نصب گیمفا تا ۳ ساعت دیگر تمام می‌شود و برنامه دیگر باز نمی‌شود. همین حالا دوباره نصبش کنید."),
        ]
        for (i, (before, text)) in texts.enumerated() {
            let wait = p.expires.addingTimeInterval(-before).timeIntervalSinceNow
            guard wait > 60 else { continue }
            let n = UNMutableNotificationContent()
            n.title = "تمدید گیمفا"
            n.body = text
            n.sound = .default
            try? await c.add(UNNotificationRequest(identifier: ids[i], content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)))
        }
    }
}

/** More's row: how long this install lasts; a tap offers the reminder and the way to renew. */
struct InstallRow: View {
    @Environment(\.kit) var k
    @Environment(\.openURL) var openURL
    @State private var ask = false
    @State private var note = ""

    var body: some View {
        if Install.profile != nil {
            Line()
            SettingRow(icon: "calendar.badge.clock", label: "اعتبار نصب", action: { ask = true }) {
                Text(Install.leftText).font(k.font(k.base - 0.5)).foregroundColor(Install.soon ? k.warn : k.muted)
            }
            .accessibilityIdentifier("install-days")
            .confirmationDialog(Install.profile.map { "نصب گیمفا \(Install.when($0.expires)) تمام می‌شود." } ?? "", isPresented: $ask, titleVisibility: .visible) {
                Button(Install.remindOn ? "یادآوری روشن است" : "یک روز قبل یادم بینداز") {
                    Task { @MainActor in
                        note = await Install.remind() ? "✓ یک روز و ۳ ساعت قبل از پایان یادآوری می‌شود."
                            : "اجازهٔ اعلان داده نشد: Settings › Notifications › Gamefa را روشن کنید."
                    }
                }
                Button("آموزش تمدید") { if let u = URL(string: Gamefa.landing) { openURL(u) } }
            }
            if !note.isEmpty { Callout(note, note.hasPrefix("✓") ? k.ok : k.warn).padding(.bottom, 8) }
        }
    }
}
