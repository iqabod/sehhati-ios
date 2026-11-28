import SwiftUI
import UIKit

// MARK: - Colours (light and dark)

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    /// A colour that follows light and dark appearance.
    init(light: UInt32, dark: UInt32) {
        self = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

enum Palette {
    static let teal = Color(light: 0x0E9F94, dark: 0x14B3A5)
    static let tealDark = Color(light: 0x0A6E67, dark: 0x5ED6CB)
    static let tealLight = Color(light: 0xD9F3F0, dark: 0x11302E)
    static let navy = Color(light: 0x12325B, dark: 0x4A7CC7)
    static let navyLight = Color(light: 0xE6EDF7, dark: 0x1A2A42)
    static let ink = Color(light: 0x0F2A3D, dark: 0xE9EFF5)
    static let body = Color(light: 0x3E5466, dark: 0xB9C6D3)
    static let faint = Color(light: 0x5E7387, dark: 0x93A3B3)
    static let bg = Color(light: 0xF4F8FA, dark: 0x0D141D)
    static let card = Color(light: 0xFFFFFF, dark: 0x16202C)
    static let border = Color(light: 0xE1E8ED, dark: 0x2A3848)
    static let green = Color(light: 0x15803D, dark: 0x2DBB68)
    static let greenLight = Color(light: 0xDCF5E5, dark: 0x12301F)
    static let amber = Color(light: 0x7A4F04, dark: 0xF0B95A)
    static let amberLight = Color(light: 0xFDF1D8, dark: 0x33280F)
    static let red = Color(light: 0xB42318, dark: 0xF07468)
    static let redLight = Color(light: 0xFDE8E6, dark: 0x3A1A18)
    static let coral = Color(light: 0xE0603F, dark: 0xE0603F)
}

// MARK: - Background

/// Behind every screen. In Glass mode a soft colour field shows through the glass.
struct AppBackground: View {
    @Environment(AppState.self) private var app
    var tint: Color = Palette.teal
    var body: some View {
        ZStack {
            Palette.bg
            if app.settings.glass {
                GeometryReader { g in
                    ZStack {
                        Circle().fill(tint.opacity(0.55)).frame(width: g.size.width * 0.9).blur(radius: 70)
                            .offset(x: -g.size.width * 0.35, y: -g.size.height * 0.32)
                        Circle().fill(Palette.navy.opacity(0.45)).frame(width: g.size.width * 0.8).blur(radius: 80)
                            .offset(x: g.size.width * 0.4, y: g.size.height * 0.05)
                        Circle().fill(Palette.coral.opacity(0.30)).frame(width: g.size.width * 0.6).blur(radius: 80)
                            .offset(x: -g.size.width * 0.2, y: g.size.height * 0.4)
                    }
                    .frame(width: g.size.width, height: g.size.height)
                }
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Glass

/// Card surface: Liquid Glass on iOS 26 in Glass mode, frosted material on earlier versions,
/// and a plain card when Glass mode is off.
struct Surface: ViewModifier {
    @Environment(AppState.self) private var app
    var radius: CGFloat = 22
    var tint: Color? = nil
    var padding: CGFloat = 14

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if app.settings.glass {
            if #available(iOS 26.0, *) {
                content.padding(padding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassEffect(tint.map { Glass.regular.tint($0.opacity(0.35)) } ?? Glass.regular, in: shape)
            } else {
                content.padding(padding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.ultraThinMaterial, in: shape)
                    .background(tint.map { $0.opacity(0.18) } ?? Color.clear, in: shape)
                    .overlay(shape.stroke(Color.white.opacity(0.28), lineWidth: 1))
            }
        } else {
            content.padding(padding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(tint ?? Palette.card, in: shape)
                .shadow(color: Palette.ink.opacity(0.07), radius: 12, y: 5)
        }
    }
}

extension View {
    func surface(radius: CGFloat = 22, tint: Color? = nil, padding: CGFloat = 14) -> some View {
        modifier(Surface(radius: radius, tint: tint, padding: padding))
    }
}

/// Main action button. Glass prominent on iOS 26 in Glass mode.
struct ActionButton: View {
    @Environment(AppState.self) private var app
    let title: String
    var color: Color = Palette.teal
    var outline = false
    var small = false
    var busy = false
    var disabled = false
    let action: () -> Void

    var body: some View {
        let label = HStack(spacing: 8) {
            if busy { ProgressView().tint(outline ? color : .white) }
            Text(title).font(small ? .subheadline.weight(.bold) : .headline.weight(.bold)).lineLimit(2).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: small ? 40 : 48)

        Group {
            if app.settings.glass, #available(iOS 26.0, *) {
                if outline {
                    Button(action: action) { label.foregroundStyle(color) }.buttonStyle(.glass)
                } else {
                    Button(action: action) { label }.buttonStyle(.glassProminent).tint(color)
                }
            } else {
                Button(action: action) {
                    label.foregroundStyle(outline ? color : .white)
                        .padding(.horizontal, 12)
                        .background(outline ? Color.clear : color, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(outline ? color : .clear, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }
        }
        .disabled(disabled || busy)
        .opacity(disabled ? 0.45 : 1)
    }
}

/// Small rounded label.
struct Pill: View {
    let text: String
    var bg: Color = Palette.tealLight
    var fg: Color = Palette.tealDark
    var body: some View {
        Text(text).font(.caption.weight(.bold)).foregroundStyle(fg)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(bg, in: Capsule())
    }
}

/// Choice chip (specialty, source, category…).
struct Chip: View {
    @Environment(AppState.self) private var app
    let text: String
    let on: Bool
    var color: Color = Palette.teal
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(.subheadline.weight(.bold))
                .foregroundStyle(on ? Color.white : Palette.body)
                .padding(.horizontal, 14).frame(minHeight: 40)
                .background(on ? color : (app.settings.glass ? Color.white.opacity(0.18) : Palette.card), in: Capsule())
                .overlay(Capsule().stroke(on ? Color.clear : Palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

struct Notice: View {
    enum Tone { case info, ok, bad }
    let text: String
    var tone: Tone = .info
    var body: some View {
        let (bg, fg): (Color, Color) = tone == .bad ? (Palette.redLight, Palette.red) : tone == .ok ? (Palette.tealLight, Palette.tealDark) : (Palette.amberLight, Palette.amber)
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(fg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12).background(bg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct EmptyStateView: View {
    let title: String
    var sub: String = ""
    var icon: String = "tray"
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 34)).foregroundStyle(Palette.faint)
            Text(title).font(.headline).foregroundStyle(Palette.ink)
            if !sub.isEmpty { Text(sub).font(.subheadline).foregroundStyle(Palette.body).multilineTextAlignment(.center) }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 28)
    }
}

struct SectionTitle: View {
    let text: String
    var trailing: String? = nil
    var body: some View {
        HStack {
            Text(text).font(.title3.weight(.heavy)).foregroundStyle(Palette.ink)
            Spacer()
            if let trailing { Text(trailing).font(.footnote.weight(.bold)).foregroundStyle(Palette.body) }
        }
        .padding(.top, 6)
    }
}

/// Field with a label above it.
struct LabeledField: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var keyboard: UIKeyboardType = .default
    var ltr = false
    var multiline = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.subheadline.weight(.heavy)).foregroundStyle(Palette.ink)
            Group {
                if multiline {
                    TextField(placeholder, text: $text, axis: .vertical).lineLimit(3...6)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .keyboardType(keyboard)
            .multilineTextAlignment(ltr ? .center : .leading)
            .environment(\.layoutDirection, ltr ? .leftToRight : .rightToLeft)
            .padding(.horizontal, 14).frame(minHeight: 50)
            .background(Palette.card.opacity(0.92), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.border, lineWidth: 1.2))
            .accessibilityLabel(label)
        }
    }
}

/// Avatar: the first letter in a coloured circle (no photos of real people).
struct Initial: View {
    let name: String
    var size: CGFloat = 48
    var color: Color = Palette.teal
    var body: some View {
        let letter = name.replacingOccurrences(of: "د. ", with: "").first.map(String.init) ?? "•"
        Text(letter).font(.system(size: size * 0.42, weight: .heavy)).foregroundStyle(color)
            .frame(width: size, height: size).background(color.opacity(0.15), in: Circle())
    }
}

/// Loads data on appear and on pull-to-refresh, showing a spinner first and errors in place.
struct Loader<T, Content: View>: View {
    let load: () async throws -> T
    @ViewBuilder let content: (T, @escaping () async -> Void) -> Content
    @State private var value: T?
    @State private var error: String?

    var body: some View {
        Group {
            if let value {
                content(value, reload)
            } else if let error {
                VStack(spacing: 12) {
                    Notice(text: error, tone: .bad)
                    ActionButton(title: L("جرّب مرة ثانية"), outline: true) { Task { await reload() } }
                }.padding()
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 160)
            }
        }
        .task { await reload() }
    }

    func reload() async {
        do { value = try await load(); error = nil } catch { self.error = error.localizedDescription }
    }
}
