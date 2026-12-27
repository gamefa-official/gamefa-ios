import SwiftUI

/**
 * F271: «ترجمهٔ خود گوشی» on a screen of its own in More: its switch, its model, a sentence to try it with, and in plain words what
 * it is and that gamefa's AI translates better (the words of Android's PhoneTrCard).
 */
struct PhoneTrPanel: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.kit) var k
    @ObservedObject private var tr = PhoneTrState.shared
    @State private var on = PhoneTr.on
    @State private var tried = ""
    @State private var trying = false

    static let what = "وقتی هوش مصنوعی گیمفا جواب ندهد (اینترنت قطع یا ضعیف باشد، سرور جواب ندهد یا سهم ترجمهٔ روز پر شده باشد)، خود گوشی جمله را ترجمه می‌کند تا چیزی جا نماند."
    static let all = "برای همه روشن است و مدلش (حدود ۳۰ مگابایت) یک بار خودش دانلود می‌شود."
    static let quality = "کیفیت این ترجمه از ترجمهٔ هوش مصنوعی گیمفا پایین‌تر است: ساده‌تر و گاهی رسمی یا اشتباه است و اصطلاح و شوخی را همیشه نمی‌فهمد."
    static let more = [
        "اول همیشه بستهٔ روی گوشی و هوش مصنوعی گیمفا هستند. ترجمهٔ خود گوشی فقط جای خالی را پر می‌کند.",
        "این ترجمه فقط روی صفحهٔ شما نشان داده می‌شود و هیچ‌جا ذخیره نمی‌شود؛ دفعهٔ بعد که همان جمله بیاید، ترجمهٔ اصلی گیمفا می‌آید.",
        "جمله‌هایی که خود گوشی ترجمه می‌کند دوبله ندارند.",
        "برای همهٔ بازی‌هاست. بازی شما در فهرست نیست؟ زیر فهرست، «بازی‌های دیگر» را بزنید: زیرنویس انگلیسی پایین تصویر را خود گوشی ترجمه می‌کند.",
        "بعد از دانلود، بدون اینترنت هم کار می‌کند. با به‌روزرسانی برنامه دوباره دانلود نمی‌شود.",
        "هر وقت نخواستید خاموشش کنید؛ آن وقت جمله‌ای که هوش مصنوعی جواب نداده انگلیسی می‌ماند.",
    ]
    static let failed = "دانلود انجام نشد. این فایل از سرور گوگل می‌آید: اینترنت را بررسی کنید و دوباره بزنید؛ اگر باز نشد، یک بار با اینترنت دیگری (وای‌فای یا سیم‌کارت) امتحان کنید."
    static let sentence = "Come on, we gotta get out of here before the cops show up."

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Muted(Self.what)
            WarnBox(Self.quality)
            if !PhoneTr.mine {
                Muted("زمان استفادهٔ شما تمام شده است؛ ترجمهٔ خود گوشی هم مثل بقیهٔ برنامه با اشتراک باز می‌شود.")
                KButton("دیدن اشتراک‌ها", primary: true) { m.go("sub") }
            } else {
                Muted(Self.all)
                Box(pad: 14) {
                    Check(label: "ترجمهٔ خود گوشی", on: on) { v in
                        on = v
                        PhoneTr.on = v
                        if v { MlTranslate.shared.download() }
                    }
                    model.padding(.top, 8)
                }
                if on && tr.state == .ready { tryIt }
            }
            Box(pad: 16) {
                ForEach(Array(Self.more.enumerated()), id: \.offset) { i, s in
                    HStack(alignment: .top, spacing: 10) {
                        Text("•").font(k.font(k.base, .bold)).foregroundColor(k.accentUi)
                        Muted(s, small: true)
                    }
                    .padding(.top, i == 0 ? 0 : 8)
                }
            }
        }
        .padding(.top, 8)
        .onAppear { MlTranslate.shared.look() }
    }

    @ViewBuilder private var model: some View {
        switch tr.state {
        case .ready: Badge("مدل آماده است ✓", on: true)
        case .downloading:
            HStack(spacing: 10) {
                ProgressView().tint(k.accentUi)
                Muted("در حال دانلود مدل (حدود ۳۰ مگابایت)…", small: true)
            }
        case .failed:
            Callout(Self.failed, k.warn)
            KButton("دوباره دانلود کن", primary: true) { MlTranslate.shared.download() }.padding(.top, 8)
        case .missing: KButton("دانلود مدل (حدود ۳۰ مگابایت)", primary: true) { MlTranslate.shared.download() }
        case .unknown: Muted("در حال بررسی…", small: true)
        }
    }

    private var tryIt: some View {
        Box(pad: 14) {
            Text("امتحان با یک جمله").font(k.font(k.base, .bold)).foregroundColor(k.text)
            Text(Self.sentence).font(k.font(k.base - 2)).foregroundColor(k.muted).environment(\.layoutDirection, .leftToRight).padding(.vertical, 6)
            KButton(trying ? "در حال ترجمه…" : "امتحان کن") {
                trying = true
                let game = m.cfg.profileGame()
                Task { @MainActor in
                    let fa = await Task.detached { () -> String? in
                        PhoneTr.shared.forget()
                        return PhoneTr.shared.line(en: Self.sentence, game: game, why: "try")
                    }.value
                    tried = fa ?? "ترجمه نشد؛ دوباره بزنید. اگر باز نشد، از «پشتیبانی» به ما بگویید."
                    trying = false
                }
            }
            .disabled(trying)
            if !tried.isEmpty { Text(tried).font(k.font(k.base)).foregroundColor(k.text).padding(.top, 8).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/** «بازی‌های دیگر», by itself under the list of games (F248), and what it still needs. */
struct OtherGameRow: View {
    @Environment(\.kit) var k
    @EnvironmentObject var m: AppModel
    @ObservedObject private var tr = PhoneTrState.shared
    let on: Bool

    static let name = "بازی‌های دیگر"
    static let note = "بازی شما در فهرست نیست؟ خود گوشی زیرنویسش را ترجمه می‌کند."

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { if !on { m.cfg.playGame(PhoneTr.other) } } label: {
                HStack(spacing: 12) {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 21)).foregroundColor(on ? Kit.brand : k.muted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.name).font(k.font(k.base + 0.5, .bold)).foregroundColor(k.text)
                        Text(Self.note).font(k.font(k.base - 2)).foregroundColor(k.muted).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 54)
                .background(RoundedRectangle(cornerRadius: 11).fill(on ? k.accentSoft : k.panel2))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(on ? Kit.brand : k.line, lineWidth: on ? 2 : 1))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityIdentifier("other-game")
            if on && PhoneTr.mine && (!PhoneTr.on || tr.state != .ready) {
                Callout(PhoneTr.on ? "مدل «ترجمهٔ خود گوشی» (حدود ۳۰ مگابایت) هنوز دانلود نشده است؛ اینترنت گوشی را وصل نگه دارید. آماده که شد، زیرنویس می‌آید."
                        : "برای «بازی‌های دیگر» باید «ترجمهٔ خود گوشی» روشن باشد.", k.warn)
                KLink("ترجمهٔ خود گوشی") { m.go("phonetr") }
            }
        }
        .onAppear { if on { PhoneTr.shared.prepare() } }
    }
}
