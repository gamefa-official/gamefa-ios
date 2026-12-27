import SwiftUI
import UIKit

/**
 * The live translations full screen, to read them on the phone like a second screen (as the
 * Android app's LiveFull): the newest at the bottom in large text (the ones before it dimmer
 * above), upright or sideways. A bar on top: smaller / larger text (kept), the English line on or
 * off (kept), how it turns (with the phone, or held upright or sideways: kept), and close. The
 * screen stays on while it is open. A touch puts the bar away and brings it back (kept): standing in
 * one place for hours it left a shadow on the screen (owner 2026-12-25, F220).
 */
struct LiveFull: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.kit) var k
    @Environment(\.dismiss) var dismiss
    /** lines older than this were cleared from the Play tab's list */
    let clearedAt: UInt64
    @State private var size = Prefs.liveTextSize
    @State private var english = Prefs.liveEnglish
    @State private var rotation = Prefs.liveRotation
    @State private var hidden = Prefs.liveBarHidden
    /** for a moment after the bar went away, and at the start without it: how it comes back */
    @State private var hint = false
    /** 1.0.20 (F284): the answers to choose from and the papers, while the game shows them */
    @State private var doc: [String] = []
    @State private var asking = false
    private let clock = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    /** F284 (support #1847: "the answers to choose from are not translated on the full screen"): what the core reads outside the
        subtitles and draws on the TV (The Witcher 3's answers, books and notes, Resident Evil's files): the overlay's "help" with a "doc". */
    static func document(_ json: String) -> [String] {
        guard let o = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any], let h = o["help"] as? [String: Any], let rows = h["doc"] as? [[String: Any]] else { return [] }
        let dot = h["look"] as? String == "answers" ? "• " : ""
        return rows.compactMap { b in
            let t = ((b["t"] as? [String]) ?? []).joined(separator: " ").replacingOccurrences(of: "🎮", with: "").trimmingCharacters(in: .whitespaces)
            // (one still in English is not here yet)
            return t.unicodeScalars.contains { (0x0622...0x06CC).contains($0.value) } ? dot + t : nil
        }
    }

    private func askDocument() {
        guard !asking, m.state == .reading, let core = m.core else { if m.state != .reading && !doc.isEmpty { doc = [] }; return }
        asking = true
        m.io.async {
            let d = Self.document(core.engine.overlayStateJson())
            DispatchQueue.main.async { asking = false; if d != doc { doc = d } }
        }
    }

    static let minSize = 16.0, maxSize = 72.0, step = 4.0
    /** at most this many lines on screen (the newest) */
    static let maxLines = 30

    var body: some View {
        let rtl = m.core?.language(m.cfg.str("target_lang", "ar"))?.rtl ?? true
        let ls = Array(m.lines.filter { $0.id > clearedAt }.suffix(Self.maxLines))
        VStack(spacing: 0) {
            if !hidden { bar }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        if ls.isEmpty {
                            Text(m.state.running ? L("Translations appear here as the game shows text.") : "اول «شروع ترجمه» را بزنید؛ زیرنویس فارسی همین‌جا می‌آید.")
                                .font(k.font(k.base + 1)).foregroundColor(Kit.c(0x8f84a3))
                                .multilineTextAlignment(.center).padding(24)
                        }
                        ForEach(Array(ls.enumerated()), id: \.element.id) { i, l in
                            line(l, rtl: rtl, latest: i == ls.count - 1)
                        }
                        if !doc.isEmpty {
                            VStack(alignment: .leading, spacing: size * 0.35) {
                                ForEach(doc.indices, id: \.self) { i in
                                    Text(doc[i]).font(.system(size: max(size * 0.72, 15), weight: .semibold)).foregroundColor(Kit.c(0xf3d36b))
                                        .lineSpacing(size * 0.15).frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .environment(\.layoutDirection, .rightToLeft)
                            .padding(.horizontal, 20).padding(.vertical, 14)
                            .background(Color.white.opacity(0.08))
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .frame(maxWidth: .infinity, minHeight: 0, alignment: .bottom)
                }
                .defaultScrollAnchorBottom()
                .onChange(of: ls.last?.id) { _ in withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
                .onChange(of: doc) { _ in proxy.scrollTo("end", anchor: .bottom) }
                .onChange(of: size) { _ in proxy.scrollTo("end", anchor: .bottom) }
                .onAppear { proxy.scrollTo("end", anchor: .bottom) }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture { hide(!hidden) }
        .overlay(alignment: .top) {
            if hidden && hint {
                Text("برای برگشتن دکمه‌ها، یک بار روی صفحه بزنید")
                    .font(k.font(k.base)).foregroundColor(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(Color.white.opacity(0.2)))
                    .padding(.top, 12)
                    .allowsHitTesting(false)
            }
        }
        .onReceive(clock) { _ in askDocument() }
        .task(id: hidden) {
            guard hidden else { return }
            hint = true
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled { withAnimation { hint = false } }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            Orientation.set(rotation)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = m.state.running
            Orientation.set("auto")
        }
    }

    private func line(_ l: RecentLine, rtl: Bool, latest: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if english && !l.en.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(l.en).font(.system(size: max(size * 0.5, 13))).foregroundColor(Kit.c(0x9a90ad))
                    .frame(maxWidth: .infinity, alignment: rtl ? .trailing : .leading)
                    .environment(\.layoutDirection, .leftToRight)
            }
            Text(l.text.isEmpty ? "…" : l.text)
                .font(.system(size: size, weight: .bold))
                .foregroundColor(.white)
                .lineSpacing(size * 0.2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .opacity(latest ? 1 : 0.55)
    }

    private var bar: some View {
        HStack(spacing: 8) {
            pill("A−", L("Smaller text")) { resize(-Self.step) }
            Text("\(Int(size))").font(.system(size: k.base - 2, weight: .bold)).foregroundColor(Kit.c(0xbdb3cc)).frame(minWidth: 36)
            pill("A+", L("Larger text")) { resize(Self.step) }
            pill("EN", L("Show the English"), on: english) {
                english.toggle()
                Prefs.liveEnglish = english
            }
            pill("⟳  " + rotationLabel, rotationLabel) {
                rotation = rotation == "auto" ? "portrait" : rotation == "portrait" ? "landscape" : "auto"
                Prefs.liveRotation = rotation
                Orientation.set(rotation)
            }
            Spacer(minLength: 0)
            Button { hide(true) } label: {
                Image(systemName: "eye.slash").font(.system(size: 17, weight: .bold)).foregroundColor(.white)
                    .frame(width: 44, height: 44).background(Circle().fill(Color.white.opacity(0.2)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("پنهان کردن دکمه‌ها")
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 18, weight: .bold)).foregroundColor(.white)
                    .frame(width: 44, height: 44).background(Circle().fill(Color.white.opacity(0.2)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Close"))
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color.black.opacity(0.8))
        .environment(\.layoutDirection, .leftToRight)
    }

    private var rotationLabel: String {
        switch rotation {
        case "portrait": return L("Portrait")
        case "landscape": return L("Landscape")
        default: return L("Auto-rotate")
        }
    }

    private func hide(_ on: Bool) {
        withAnimation(.easeInOut(duration: 0.2)) { hidden = on }
        Prefs.liveBarHidden = on
    }

    private func resize(_ by: Double) {
        size = min(max(size + by, Self.minSize), Self.maxSize)
        Prefs.liveTextSize = size
    }

    private func pill(_ s: String, _ label: String, on: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(s).font(.system(size: k.base, weight: .bold)).foregroundColor(.white)
                .padding(.horizontal, 14).frame(minWidth: 44, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 9).fill(on ? Kit.brand : Color.white.opacity(0.2)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private extension View {
    /** (iOS 17: the list starts at its bottom; before, it is scrolled there on appearing) */
    @ViewBuilder func defaultScrollAnchorBottom() -> some View {
        if #available(iOS 17.0, *) { self.defaultScrollAnchor(.bottom) } else { self }
    }
}

/** How the app may turn: with the phone ("auto"), or held upright ("portrait") or sideways ("landscape"). */
enum Orientation {
    static var mask: UIInterfaceOrientationMask = .all

    static func set(_ how: String) {
        switch how {
        case "portrait": mask = .portrait
        case "landscape": mask = .landscape
        default: mask = UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
        }
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
    }
}

/** (the app's delegate: only for the orientations the live translations full screen asks for) */
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Orientation.mask
    }
}
