import CoreText
import SwiftUI
import UIKit

/**
 * Gamefa's look (1.0.6, owner 2026-12-24: "the menus' colours as Gamefa's, a design that is not VI Translator's, two themes,
 * black and light"; the same as Android's Kit.kt and Windows' ui/style.css): the site's red on black or on white, flat,
 * corners a little rounded.
 */
struct Kit {
    let dark: Bool

    var bg: Color { Kit.c(dark ? 0x0b0c10 : 0xf3f4f7) }
    var panel: Color { Kit.c(dark ? 0x14161c : 0xffffff) }
    var panel2: Color { Kit.c(dark ? 0x1d2028 : 0xeceef3) }
    var panel3: Color { Kit.c(dark ? 0x353a47 : 0xcfd4de) }
    var line: Color { Kit.c(dark ? 0x282c37 : 0xd9dde6) }
    var text: Color { Kit.c(dark ? 0xf3f4f7 : 0x14161c) }
    var muted: Color { Kit.c(dark ? 0xa0a7b5 : 0x5a6272) }
    /** what is translated and running now */
    var live: Color { Kit.c(dark ? 0x2fd08a : 0x0f8a55) }
    /** links, icons and the borders of what is chosen, on the app's own background */
    var accentUi: Color { Kit.c(dark ? 0xff5574 : 0xcf163d) }
    var accentSoft: Color { Kit.brand.opacity(dark ? 0.16 : 0.09) }
    var stage: Color { Kit.c(dark ? 0x050608 : 0x0b0c10) }
    var ok: Color { live }
    var warn: Color { Kit.c(dark ? 0xffb454 : 0xb45309) }
    var err: Color { Kit.c(dark ? 0xff8a7a : 0xb3261e) }
    /** Gamefa's red (the site's, the logo's): what is chosen, the main buttons */
    static let brand = c(0xec204b)
    /** the read-area boxes (drawn over the dark game picture) */
    static let accent = UIColor(red: 1, green: 0xd2 / 255, blue: 0x5a / 255, alpha: 1)

    /** the base text size: Arabic script reads better a little bigger */
    var base: CGFloat { I18n.arabicScript ? 16 : 15 }

    // ---- type: the desktop's Tajawal for Arabic-script interfaces, the system's for the rest
    func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        // (Gamefa: Tajawal has no Persian ک گ ی چ ژ; the system's own Persian letters)
        return .system(size: size, weight: weight)
    }

    static func c(_ rgb: UInt32) -> Color {
        Color(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }


    /** "#rrggbb" (or "#rgb") as a colour; black when it isn't one */
    static func parse(_ s: String) -> UIColor {
        var h = s.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h.removeFirst() }
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        guard h.count == 6 || h.count == 8, let v = UInt64(h, radix: 16) else { return .black }
        let rgb = h.count == 8 ? v >> 8 : v
        let a = h.count == 8 ? CGFloat(v & 255) / 255 : 1
        return UIColor(red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: a)
    }

    static func hex(_ c: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02x%02x%02x", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}

private struct KitKey: EnvironmentKey {
    static let defaultValue = Kit(dark: true)
}

extension EnvironmentValues {
    var kit: Kit {
        get { self[KitKey.self] }
        set { self[KitKey.self] = newValue }
    }
}

/** The fonts bundled with the shared core (the desktop's BUNDLED_FONTS, SIL Open Font License): the core's settings schema. */
enum Fonts {
    static func options(core: [String], withDefault: String?) -> [(String, String)] {
        var o: [(String, String)] = []
        if let d = withDefault { o.append(("", d)) }
        let bundled = Schema.list("fonts").map { (Cfg.s($0, "name"), Cfg.s($0, "note")) }
        for (n, note) in bundled { o.append((n, "\(n) — \(L(note))")) }
        for n in core where !bundled.contains(where: { $0.0 == n }) { o.append((n, n)) }
        return o
    }

    /** The bundled font for a name the settings use ("Tajawal", "Noto Sans Arabic Medium"...), at [size]. */
    static func ui(_ name: String, size: CGFloat, bold: Bool = false) -> UIFont {
        let family: String
        if name.hasPrefix("Lalezar") { family = "Lalezar" }
        else if name.hasPrefix("Changa") { family = "Changa" }
        else if name.hasPrefix("Cairo") { family = "Cairo" }
        else if name.hasPrefix("Noto Sans Arabic") { family = "Noto Sans Arabic" }
        else { return .systemFont(ofSize: size, weight: bold ? .bold : .regular) }
        let names = UIFont.fontNames(forFamilyName: family)
        let pick = names.first { bold ? $0.contains("Bold") : !$0.contains("Bold") } ?? names.first
        if let n = pick, let f = UIFont(name: n, size: size) { return f }
        return .systemFont(ofSize: size, weight: bold ? .bold : .regular)
    }
}

extension Fonts {
    private static var registered = false

    /**
     * The fonts bundled with the shared core (uiFont: the TV page's fonts, SIL Open Font License)
     * made known to the app by their names ("Tajawal-Bold", the family "Lalezar" …), as fonts listed
     * in Info.plist would be. Once, before the first screen.
     */
    static func register() {
        guard !registered else { return }
        registered = true
        for file in uiFontFiles() {
            guard let data = uiFont(file: file), let provider = CGDataProvider(data: data as CFData),
                  let font = CGFont(provider) else { continue }
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterGraphicsFont(font, &error) {
                NSLog("font \(file) not registered: \(String(describing: error?.takeRetainedValue()))")
            }
        }
    }
}
