import SwiftUI

/**
 * The app, as a phone app: one screen at a time over a floating bottom bar (Home, Translator, Source,
 * Show on, More), as the Android app. Home shows what is happening and starts or stops translating,
 * with the picture and the live translations; More leads to the less-used screens (Game profile,
 * Read areas, Game pages, Snapshot) and the app's own settings.
 */
struct RootView: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.kit) var k

    var body: some View {
        ZStack(alignment: .bottom) {
            if !m.member {
                LoginView()
            } else if m.tooOld && !m.state.running {
                // (never in the middle of a game: when it is stopped)
                ForceView()
            } else if m.loaded {
                screen
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                bar
                    .padding(.horizontal, 14).padding(.bottom, 6)
            } else {
                VStack {
                    Spacer()
                    ProgressView().tint(k.accentUi)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            }
        }
        // (the status bar's strip, the time and the battery, on the app's ground: a screen scrolled up goes under
        // it, not through it)
        .overlay(alignment: .top) {
            k.bg.frame(height: 0).ignoresSafeArea(edges: .top).allowsHitTesting(false)
        }
        .overlay(alignment: .top) {
            if !m.savedLabel.isEmpty {
                Text(m.savedLabel).font(k.font(k.base - 2, .bold)).foregroundColor(k.text)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Capsule().fill(k.panel2))
                    .overlay(Capsule().stroke(k.line, lineWidth: 1))
                    .padding(.top, 4)
            }
        }
        .background(k.bg.ignoresSafeArea())
        .alert("باید اشتراک بخرید", isPresented: $m.subNeeded) {
            Button(Sub.button) { m.go("sub") }
            Button("بعداً", role: .cancel) {}
        } message: {
            Text(Sub.message)
        }
        .sheet(item: $m.xbox) { mode in
            XboxPlayerView(mode: mode).environmentObject(m).environment(\.kit, k)
        }
        .sheet(isPresented: Binding(get: { m.askPin != nil }, set: { if !$0 { m.askPin = nil } })) {
            PinSheet(incorrect: m.askPin ?? false).environmentObject(m).environment(\.kit, k)
        }
    }

    /// The app's own version (1.0.4: 1.0.3 still said 1.0.2, a second copy of the number that nobody had changed)
    static var versionLabel: String { Gamefa.version }

    // ---- the floating bottom bar

    /** The bottom bar's screens, the start of the bar first. */
    static let barItems: [(String, String, String)] = [
        ("home", "Home", "house"),
        ("source", "Source", Icon.source),
        ("show", "Show on", Icon.show),
        ("more", "More", "square.grid.2x2"),
    ]

    private var bar: some View {
        let lit = Self.barItems.contains { $0.0 == m.tab } ? m.tab : "more"
        return HStack(spacing: 0) {
            ForEach(Self.barItems, id: \.0) { (id, label, icon) in
                let on = id == lit
                Button {
                    m.go(id)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: icon).font(.system(size: 19, weight: .semibold))
                        Text(L(label)).font(k.font(k.base - 3, .bold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundColor(on ? .white : k.muted)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(RoundedRectangle(cornerRadius: 11).fill(on ? Kit.brand : Color.clear))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L(label))
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("bar-" + id)
            }
        }
        .padding(5)
        .background(RoundedRectangle(cornerRadius: 15).fill(k.panel).shadow(color: .black.opacity(k.dark ? 0.4 : 0.14), radius: 12, y: 3))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(k.line, lineWidth: 1))
        .frame(maxWidth: 560)
    }

    // ---- the screen

    @ViewBuilder private var screen: some View {
        if m.tab == "home" {
            PlayPanel()
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    if let sub = AppModel.moreScreens.first(where: { $0.0 == m.tab }) { backRow(L(sub.1)) }
                    Group {
                        switch m.tab {
                        case "guide": GuidePanel()
                        case "support": SupportPanel()
                        case "sub": SubPanel()
                        case "phonetr": PhoneTrPanel()
                        case "gamehelp": GameHelpPanel()
                        case "show": ShowPanel()
                        case "more": MorePanel()
                        case "profile": ProfilePanel()
                        case "areas": AreasPanel()
                        case "pages": PagesPanel()
                        default: SourcePanel()
                        }
                    }
                }
                .frame(maxWidth: 760)
                .padding(.horizontal, 16).padding(.top, 4)
                // (the end of the content clear of the floating bar)
                .padding(.bottom, 110)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .id(m.tab)
        }
    }

    /** More's screens: their name, and the way back to More. */
    private func backRow(_ title: String) -> some View {
        HStack(spacing: 12) {
            Button { m.go("more") } label: {
                Image(systemName: "chevron.backward").font(.system(size: 17, weight: .semibold)).foregroundColor(k.text)
                    .frame(width: 44, height: 44).background(Circle().fill(k.panel2))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("More"))
            Text(title).font(k.font(k.base + 9, .heavy)).foregroundColor(k.text)
            Spacer(minLength: 0)
        }
        .padding(.top, 12).padding(.bottom, 4)
    }
}

/**
 * More: the less-used screens as tiles (Game profile, Read areas, Game pages, Snapshot), then the
 * app's own settings (its language, light or dark, the Preview switch, the version).
 */
struct MorePanel: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.kit) var k

    var body: some View {
        let _ = m.rev
        VStack(alignment: .leading, spacing: 0) {
            PageTitle(L("More"), sub: L("Game and app settings"))
            // 1.0.6 (owner 2026-12-24: "two themes, dark and light"): first, in words
            Box(pad: 12) {
                SettingRow(icon: m.dark ? Icon.moon : Icon.sun, label: "ظاهر برنامه") {
                    Segmented(options: [("dark", "تیره"), ("light", "روشن")], value: m.dark ? "dark" : "light") { m.setDark($0 == "dark") }
                        .frame(width: 170)
                }
            }
            .padding(.bottom, 12)
            HStack(spacing: 12) {
                tile("profile", Icon.profile, k.accentUi, L("Game profile"), m.cfg.activeProfile().map { Cfg.s($0, "name") } ?? "")
                tile("areas", Icon.areas, k.accentUi, L("Read areas"), L("Where the app reads text in the picture"))
            }
            HStack(spacing: 12) {
                // (only GTA VI has pages of its own)
                if GameOwn.switches(m.cfg.profileGame()) { tile("pages", Icon.pages, k.live, L("Game pages"), L("Game pages with ready translations")) }
                tile("guide", "book", k.warn, "راهنما", "قدم به قدم، و سؤال‌های رایج")
            }
            .padding(.top, 12)
            SectionTitle("گیمفا")
            GamefaRows()
            SectionTitle(L("App"))
            Box(pad: 16) {
                SettingRow(icon: "eye", label: L("Preview")) {
                    Toggle("", isOn: Binding(get: { Prefs.preview }, set: { m.setPreview($0) })).labelsHidden().tint(k.accentUi)
                        .accessibilityLabel(L("Preview"))
                }
                Line()
                ServerRow()
                Line()
                SettingRow(icon: "info.circle", label: L("Version")) {
                    Text(RootView.versionLabel).font(k.font(k.base - 0.5)).foregroundColor(k.muted)
                        .environment(\.layoutDirection, .leftToRight)
                }
            }

        }
    }

    private func tile(_ id: String, _ icon: String, _ color: Color, _ title: String, _ sub: String) -> some View {
        Button { m.go(id) } label: {
            VStack(alignment: .leading, spacing: 0) {
                IconChip(name: icon, color: color)
                Text(title).font(k.font(k.base + 2, .heavy)).foregroundColor(k.text).padding(.top, 14).padding(.bottom, 2)
                Text(sub).font(k.font(k.base - 1.5)).foregroundColor(k.muted).lineLimit(3).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 14).fill(k.panel))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(k.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("more-" + id)
    }
}

/** The PS5 asks for the account's passcode. */
struct PinSheet: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.kit) var k
    let incorrect: Bool
    @State private var pin = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L(incorrect ? "Wrong passcode: try again" : "The PS5 asks for the account's passcode")).font(k.font(k.base + 0.5, .bold)).foregroundColor(k.text)
            DigitEntry(digits: $pin, count: 4, secure: true)
            KButton(L("OK"), primary: true) {
                // (digits only: an Arabic keyboard's digits as 0-9, as the PS5 wants them)
                let d = Ps5.digitsOnly(pin)
                if !d.isEmpty { m.pin(d) }
            }
            Spacer()
        }
        .sheetCard(k)
        .presentationDetents([.large])
    }
}

/** A panel's lock note, with "Make a copy" (the desktop's .lock-note). */
struct LockNote: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.kit) var k

    var body: some View {
        if m.cfg.locked(), let p = m.cfg.activeProfile() {
            HStack(spacing: 10) {
                Image(systemName: Icon.lock).foregroundColor(k.accentUi)
                Text(L("“{name}” is built in and can't be changed.", ("name", Cfg.s(p, "name")))).font(k.font(k.base - 1, .bold)).foregroundColor(k.text)
                Spacer(minLength: 0)
                KButton(L("Make a copy"), primary: true, full: false) { m.cfg.copyProfile(p) }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12).fill(k.accentSoft))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(k.accentUi, lineWidth: 1))
            .padding(.top, 12)
        }
    }
}
