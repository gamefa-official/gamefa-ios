import SwiftUI

/** The mobile screens' parts (the bottom bar's screens), as the Android app's Kit has them. */

/** A screen's title: big, with what the screen is for under it, and something at its end (a chip). */
struct PageTitle<End: View>: View {
    @Environment(\.kit) var k
    let title: String
    var sub: String?
    @ViewBuilder var end: () -> End

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(k.font(k.base + 15, .heavy)).foregroundColor(k.text)
                if let sub, !sub.isEmpty {
                    Text(sub).font(k.font(k.base - 0.5)).foregroundColor(k.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            end()
        }
        .padding(.top, 18).padding(.bottom, 14)
    }
}

extension PageTitle where End == EmptyView {
    init(_ title: String, sub: String? = nil) {
        self.title = title
        self.sub = sub
        self.end = { EmptyView() }
    }
}

/** A section's heading inside a screen. */
struct SectionTitle: View {
    @Environment(\.kit) var k
    let text: String
    init(_ t: String) { text = t }

    var body: some View {
        // (Gamefa's red mark before a heading)
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 2).fill(Kit.brand).frame(width: 4, height: 18)
            Text(text).font(k.font(k.base + 2.5, .heavy)).foregroundColor(k.text)
        }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 20).padding(.bottom, 10)
    }
}

/** A rounded box of the mobile screens: a bigger radius than Card. */
struct Box<Content: View>: View {
    @Environment(\.kit) var k
    var pad: CGFloat = 16
    var border: Color?
    var borderWidth: CGFloat = 1
    var fill: AnyShapeStyle?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(pad)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(fill ?? AnyShapeStyle(k.panel)))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(border ?? k.line, lineWidth: borderWidth))
    }
}

/** Two or three short options side by side in a pill; the chosen one lifted, with an accent border. */
struct Segmented: View {
    @Environment(\.kit) var k
    let options: [(String, String)]
    let value: String
    let changed: (String) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { o in
                let on = o.0 == value
                Button {
                    if !on { changed(o.0) }
                } label: {
                    Text(o.1).font(k.font(k.base - 1, .bold)).foregroundColor(on ? .white : k.muted)
                        .lineLimit(2).multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(RoundedRectangle(cornerRadius: 8).fill(on ? Kit.brand : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 11).fill(k.panel2))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(k.line, lineWidth: 1))
    }
}

/** A settings line: an icon, its name, then what is at its end (a value, a switch). */
struct SettingRow<End: View>: View {
    @Environment(\.kit) var k
    let icon: String
    let label: String
    var action: (() -> Void)?
    @ViewBuilder var end: () -> End

    var body: some View {
        let row = HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 19, weight: .semibold)).foregroundColor(k.accentUi).frame(width: 26)
            Text(label).font(k.font(k.base + 0.5, .bold)).foregroundColor(k.text)
            Spacer(minLength: 8)
            end()
        }
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        if let action {
            Button(action: action) { row }.buttonStyle(.plain)
        } else {
            row
        }
    }
}

/** The chevron to the screen's end (it turns with right-to-left by itself). */
struct Chevron: View {
    @Environment(\.kit) var k
    var body: some View {
        Image(systemName: "chevron.forward").font(.system(size: 14, weight: .semibold)).foregroundColor(k.muted)
    }
}

/** A thin line between a box's rows. */
struct Line: View {
    @Environment(\.kit) var k
    var body: some View { Rectangle().fill(k.line).frame(height: 1) }
}

/** An icon on a soft rounded square of its colour (More's tiles, the cards' leading icons). */
struct IconChip: View {
    let name: String
    let color: Color
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: name).font(.system(size: size * 0.45, weight: .semibold)).foregroundColor(color)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: 10).fill(color.opacity(0.14)))
    }
}
