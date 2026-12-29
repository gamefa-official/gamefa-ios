import SwiftUI

/**
 * 1.0.12 (owner 2026-12-25: "with Red Dead Redemption chosen, the voice of the phone's messages and such mean nothing; each game its
 * own menu, opened when it is chosen; GTA VI's options must not come for God of War"): what each game has, in words; the same as on
 * Android (GameOwn.kt) and in Gamefa PC (gamefa-games.js). GTA VI alone has switches of its own.
 */
enum GameOwn {
    static func switches(_ game: String) -> Bool { game == "gta6" }

    /** its subtitles never say who speaks */
    static func nameless(_ game: String) -> Bool { game == "witcher3" || game == "eldenring" }

    static func reads(_ game: String) -> String {
        switch game {
        case "gta6": return "زیرنویس گفت‌وگوها، پیامک‌ها، هدف مأموریت و راهنمای بازی؛ منوها و اعلان‌ها اگر روشنشان کنید."
        case "witcher3": return "زیرنویس گفت‌وگوها، جواب‌هایی که گرالت انتخاب می‌کند، داستان مأموریت‌ها، دفترچه (شخصیت‌ها، هیولاها، کتاب‌ها)، نامه‌ها و یادداشت‌ها."
        case "rdr2": return "زیرنویس گفت‌وگوها و نوشتهٔ مأموریت پایین صفحه."
        case "other": return "زیرنویس انگلیسی پایین تصویر، در هر بازی دیگری؛ با ترجمهٔ سادهٔ خود گوشی."
        case "re9": return "زیرنویس گفت‌وگوها، پرونده‌ها، تابلوها، یادداشت‌ها و توضیح وسیله‌ها."
        default: return "زیرنویس گفت‌وگوها."
        }
    }

    static func voice(_ game: String) -> String {
        nameless(game) ? "یک صدای ثابت برای همه؛ زیرنویس این بازی نام گوینده ندارد."
            : "هر شخصیت با صدای خودش، وقتی نام گوینده کنار زیرنویس باشد؛ بدون نام، اگر از متن بازی معلوم باشد با صدای خودش، وگرنه با یک صدای ثابت."
    }

    static func setup(_ game: String) -> String {
        switch game {
        case "gta6": return "زیرنویس انگلیسی و نام گوینده روشن باشند: Settings › Language › Speaker Names."
        case "other": return "زبان متن بازی English و زیرنویس (Subtitles) روشن باشد. اگر زیرنویس بازی پایین تصویر نیست، جای آن را در «ناحیه‌های خواندن» عوض کنید."
        case "witcher3", "eldenring": return "زیرنویس انگلیسی روشن باشد."
        case "rdr2": return "Settings › Display: «Subtitles» و «Subtitles Speaker Name» روشن باشند؛ بازی گزینه‌ای برای اندازهٔ زیرنویس ندارد."
        case "kcd2": return "Settings › Game Settings: گزینهٔ «Dialogue and cutscene subtitles» و «Speaker name» روشن باشند. «Speaker name» از اول خاموش است."
        case "crimson": return "زیرنویس انگلیسی روشن باشد؛ نام گوینده خودش می‌آید."
        case "pbz": return "زبان متن را English بگذارید (صدا و متن جدا تنظیم می‌شوند) و زیرنویس روشن باشد."
        default: return "زیرنویس انگلیسی و نام گوینده (Speaker Names) روشن باشند."
        }
    }

    static func rows(_ game: String) -> [(String, String)] {
        // (F271: «بازی‌های دیگر» has no dub)
        [("فارسی می‌شود", reads(game)), ("دوبله", voice(game)), ("در تنظیمات خود بازی", setup(game))].filter { game != "other" || $0.0 != "دوبله" }
    }
}

/** the chosen game's menu, under the start button */
struct GameOwnCard: View {
    @Environment(\.kit) var k
    let game: String
    let name: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("تنظیمات \u{2068}\(name)\u{2069}").font(k.font(k.base + 1, .heavy)).foregroundColor(k.text).padding(.bottom, 8)
            Box(pad: 14) {
                ForEach(Array(GameOwn.rows(game).enumerated()), id: \.offset) { i, r in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.0).font(k.font(k.base, .bold)).foregroundColor(k.text)
                        Text(r.1).font(k.font(k.base - 1.5)).foregroundColor(k.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, i == 0 ? 0 : 10)
                }
                if GameOwn.switches(game), Dub.on { DubMoreRows().padding(.top, 8) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("game-own")
    }
}
