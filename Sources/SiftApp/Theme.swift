import SwiftUI
import AppKit
import SiftCore

typealias Settings = SiftCore.Settings

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
    static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light }
    }
}

/// Every colour, size, font and spring in the app. Views never use literals.
enum Theme {
    static let accentNS = NSColor.dynamic(light: NSColor(hex: 0x087A80), dark: NSColor(hex: 0x4CD6D0))
    static let accent = Color(nsColor: accentNS)
    static let accentSoft = Color(nsColor: .dynamic(light: NSColor(hex: 0x087A80, alpha: 0.12), dark: NSColor(hex: 0x4CD6D0, alpha: 0.18)))
    static let onAccent = Color(nsColor: .dynamic(light: .white, dark: NSColor(white: 0, alpha: 0.85)))
    static let warn = Color.orange
    static let danger = Color.red
    static var hairline: Color {
        let strong = Debug.increaseContrast || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        return Color(nsColor: .dynamic(light: NSColor(white: 0, alpha: strong ? 0.3 : 0.08), dark: NSColor(white: 1, alpha: strong ? 0.3 : 0.10)))
    }
    static let paper = Color.white

    enum Radius {
        static let line: CGFloat = 1.5, tag: CGFloat = 3, thumb: CGFloat = 4, chip: CGFloat = 6, button: CGFloat = 8, control: CGFloat = 10, buttonLarge: CGFloat = 12, card: CGFloat = 14, sheet: CGFloat = 20, hero: CGFloat = 28
    }

    enum Space {
        static let xxs: CGFloat = 2, xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, xl: CGFloat = 24, xxl: CGFloat = 32, xxxl: CGFloat = 48
    }

    enum Typo {
        static let display = Font.system(size: 34, weight: .semibold, design: .serif)
        static let title = Font.system(size: 24, weight: .semibold, design: .serif)
        static let heading = Font.system(size: 15, weight: .semibold)
        static let name = Font.system(size: 13, weight: .medium)
        static let body = Font.system(size: 13)
        static let was = Font.system(size: 11, design: .monospaced)
        static let caption = Font.system(size: 11)
        static let label = Font.system(size: 10, weight: .semibold)
        static let count = Font.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit()
        static let bigNumber = Font.system(size: 44, weight: .semibold, design: .rounded).monospacedDigit()
    }

    enum TypoToken { case display, title, heading, name, body, was, caption, label, count, bigNumber, field, answer, badge, key }

    /// Sizes for SF Symbols used as controls and marks. Like type, they scale with the user's text size.
    enum Glyph {
        case chevron, mark, small, body, control, large, hero
        var size: CGFloat { switch self { case .chevron: 8; case .mark: 10; case .small: 12; case .body: 13; case .control: 15; case .large: 18; case .hero: 40 } }
        var weight: Font.Weight { switch self { case .chevron: .bold; case .mark: .semibold; case .small, .large: .medium; case .body, .control: .regular; case .hero: .light } }
    }

    /// Field tags drawn on the page itself. The page does not scale with text size, so neither do they.
    static func tag(small: Bool = false) -> Font { .system(size: small ? 6 : 7.5, weight: .bold) }

    /// A type token at the user's text size. `scale` comes from `@ScaledMetric`.
    static func font(_ t: TypoToken, scale: CGFloat) -> Font {
        switch t {
        case .display: .system(size: 34 * scale, weight: .semibold, design: .serif)
        case .title: .system(size: 24 * scale, weight: .semibold, design: .serif)
        case .heading: .system(size: 15 * scale, weight: .semibold)
        case .name: .system(size: 13 * scale, weight: .medium)
        case .body: .system(size: 13 * scale)
        case .was: .system(size: 11 * scale, design: .monospaced)
        case .caption: .system(size: 11 * scale)
        case .label: .system(size: 10 * scale, weight: .semibold)
        case .count: .system(size: 13 * scale, weight: .semibold, design: .rounded).monospacedDigit()
        case .bigNumber: .system(size: 44 * scale, weight: .semibold, design: .rounded).monospacedDigit()
        case .field: .system(size: 20 * scale)
        case .answer: .system(size: 15 * scale)
        case .badge: .system(size: 11 * scale, weight: .semibold, design: .rounded).monospacedDigit()
        case .key: .system(size: 12 * scale, weight: .medium, design: .rounded)
        }
    }

    enum Motion {
        static var reduced: Bool { Debug.reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
        private static let calm = Animation.easeOut(duration: 0.2)
        static var snap: Animation { reduced ? calm : .spring(response: 0.28, dampingFraction: 0.86) }
        static var glide: Animation { reduced ? calm : .spring(response: 0.45, dampingFraction: 0.84) }
        static var fly: Animation { reduced ? calm : .spring(response: 0.55, dampingFraction: 0.80) }
        static var settle: Animation { reduced ? calm : .spring(response: 0.50, dampingFraction: 0.62) }
        static let fade = Animation.easeOut(duration: 0.18)
    }

    // MARK: Fields

    static func color(_ f: Field) -> Color {
        switch f {
        case .who: .blue
        case .what, .kind: .purple
        case .date: .orange
        case .amount: .green
        case .place: .pink
        }
    }

    static func label(_ f: Field) -> String {
        switch f {
        case .who: "From"
        case .what, .kind: "What"
        case .date: "When"
        case .amount: "How much"
        case .place: "Where"
        }
    }

    // MARK: Kinds and categories

    static func symbol(_ k: DocKind) -> String {
        let name: String
        switch k {
        case .invoice: name = "doc.text"
        case .receipt: name = "receipt"
        case .bill: name = "scroll"
        case .statement: name = "tablecells"
        case .payslip: name = "dollarsign.square"
        case .tax: name = "percent"
        case .ticket: name = "ticket"
        case .boardingPass: name = "airplane.departure"
        case .booking: name = "bed.double"
        case .itinerary: name = "map"
        case .contract: name = "signature"
        case .resume: name = "person.crop.rectangle"
        case .letter: name = "envelope"
        case .report: name = "doc.richtext"
        case .screenshot: name = "camera.viewfinder"
        case .photo: name = "photo"
        case .image: name = "photo.artframe"
        case .scan: name = "doc.viewfinder"
        case .audio: name = "waveform"
        case .video: name = "film"
        case .archive: name = "doc.zipper"
        case .installer: name = "shippingbox"
        case .code: name = "chevron.left.forwardslash.chevron.right"
        case .ebook: name = "book.closed"
        case .spreadsheet: name = "tablecells"
        case .presentation: name = "rectangle.on.rectangle.angled"
        case .document, .other: name = "doc"
        }
        return NSImage(systemSymbolName: name, accessibilityDescription: nil) == nil ? "doc" : name
    }

    static func category(_ name: String) -> (symbol: String, color: Color) {
        switch name {
        case "Finance": ("banknote", .green)
        case "Travel": ("airplane", .blue)
        case "Work", "Documents": ("briefcase", .indigo)
        case "Personal": ("person.text.rectangle", .pink)
        case "Screenshots": ("camera.viewfinder", .purple)
        case "Photos": ("photo", .orange)
        case "Images": ("photo.artframe", .teal)
        case "Audio": ("waveform", .red)
        case "Video": ("film", .yellow)
        case "Books": ("book.closed", .brown)
        case "Installers": ("shippingbox", .gray)
        case "Archives": ("doc.zipper", .gray)
        case "Trash": ("trash", .gray)
        default: ("folder", accent)
        }
    }
}

// MARK: - Surfaces

enum Surface { case card, panel, bar }

struct SurfaceModifier<S: InsettableShape>: ViewModifier {
    let kind: Surface
    let shape: S
    var stroke = true
    @Environment(\.accessibilityReduceTransparency) private var solid

    func body(content: Content) -> some View {
        content
            .background {
                if solid || Debug.reduceTransparency {
                    shape.fill(Color(nsColor: kind == .card ? .controlBackgroundColor : .windowBackgroundColor))
                } else {
                    switch kind {
                    case .card: shape.fill(.regularMaterial)
                    case .panel: shape.fill(.thickMaterial)
                    case .bar: shape.fill(.ultraThinMaterial)
                    }
                }
            }
            .overlay { if stroke { shape.strokeBorder(Theme.hairline, lineWidth: 0.5) } }
    }
}

/// Applies a type token scaled to the user's preferred text size.
struct ScaledTypo: ViewModifier {
    let token: Theme.TypoToken
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @ObservedObject private var size = TextSize.shared
    func body(content: Content) -> some View { content.font(Theme.font(token, scale: scale * size.scale)) }
}

/// A control's own size and weight, at the user's text size. Buttons use this so they grow with the text around them.
struct ScaledFont: ViewModifier {
    let size: CGFloat
    var weight: Font.Weight = .regular
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @ObservedObject private var text = TextSize.shared
    func body(content: Content) -> some View { content.font(.system(size: size * scale * text.scale, weight: weight)) }
}

/// Settings › General › Text size (85–130%), on top of the system text size.
@MainActor final class TextSize: ObservableObject {
    static let shared = TextSize()
    @Published var scale: CGFloat = 1
}

extension View {
    func typo(_ token: Theme.TypoToken) -> some View { modifier(ScaledTypo(token: token)) }
    func glyph(_ g: Theme.Glyph) -> some View { modifier(ScaledFont(size: g.size, weight: g.weight)) }

    func surface(_ kind: Surface, radius: CGFloat, stroke: Bool = true) -> some View {
        modifier(SurfaceModifier(kind: kind, shape: RoundedRectangle(cornerRadius: radius, style: .continuous), stroke: stroke))
    }

    func cardShadow() -> some View { modifier(ThemedShadow(opacity: 0.06, radius: 8, y: 2)) }
    func liftedShadow() -> some View { modifier(ThemedShadow(opacity: 0.18, radius: 24, y: 12)) }
    func pageShadow() -> some View { modifier(ThemedShadow(opacity: 0.12, radius: 16, y: 6)) }

    func labelStyle() -> some View { typo(.label).tracking(0.6).textCase(.uppercase).foregroundStyle(.secondary) }
}

struct ThemedShadow: ViewModifier {
    let opacity: Double, radius: CGFloat, y: CGFloat
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.shadow(color: .black.opacity(min(1, opacity * (scheme == .dark ? 1.6 : 1))), radius: radius, y: y)
    }
}

/// Window background: blurred desktop behind the window.
struct WindowBackdrop: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material; v.blendingMode = .behindWindow; v.state = .followsWindowActiveState
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.material = material }
}

// MARK: - Small shared pieces

/// 22 pt glyph chip: the only place a category colour appears.
struct GlyphChip: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 22
    var flash = false
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .medium))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(flash ? 0.3 : 0.14), in: RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
    }
}

struct CategoryChip: View {
    let name: String
    var body: some View {
        let c = Theme.category(name)
        HStack(spacing: 6) {
            GlyphChip(symbol: c.symbol, color: c.color, size: 18)
            Text(name).typo(.caption).foregroundStyle(.secondary)
        }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var large = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(ScaledFont(size: large ? 15 : 13, weight: .semibold))
            .lineLimit(1).fixedSize()
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, large ? 24 : 14)
            .frame(minHeight: large ? 40 : 28)
            .background(Theme.accent.opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.35), in: RoundedRectangle(cornerRadius: large ? Theme.Radius.buttonLarge : Theme.Radius.button, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(Theme.Motion.snap, value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

struct QuietButtonStyle: ButtonStyle {
    var tint: Color? = nil
    var large = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(ScaledFont(size: large ? 15 : 13, weight: .medium))
            .lineLimit(1).fixedSize()
            .foregroundStyle(tint ?? Color.primary)
            .opacity(enabled ? 1 : 0.4)
            .padding(.horizontal, large ? 20 : 12)
            .frame(minHeight: large ? 40 : 28)
            .background(Color.primary.opacity(configuration.isPressed ? 0.14 : 0.07), in: RoundedRectangle(cornerRadius: large ? Theme.Radius.buttonLarge : Theme.Radius.button, style: .continuous))
            .contentShape(Rectangle())
    }
}

/// Hover-only icon button with a 28 pt target.
struct IconButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .modifier(ScaledFont(size: Theme.Glyph.body.size, weight: .medium))
                .foregroundStyle(hover ? Theme.accent : .secondary)
                .frame(width: 28, height: 28)
                .background(Color.primary.opacity(hover ? 0.08 : 0), in: RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Centred glyph, serif title, one line of body, optional actions.
struct EmptyState<Actions: View>: View {
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder var actions: Actions
    var body: some View {
        VStack(spacing: Theme.Space.m) {
            Image(systemName: symbol).glyph(.hero).foregroundStyle(.tertiary)
            Text(title).typo(.title).multilineTextAlignment(.center)
            Text(message).typo(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 380)
            HStack(spacing: Theme.Space.s) { actions }.padding(.top, Theme.Space.s)
        }
        .padding(Theme.Space.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension EmptyState where Actions == EmptyView {
    init(symbol: String, title: String, message: String) {
        self.init(symbol: symbol, title: title, message: message) { EmptyView() }
    }
}

/// Shimmer for rows Sift has not read yet.
struct Shimmer: ViewModifier {
    @State private var phase: CGFloat = -1
    func body(content: Content) -> some View {
        content.overlay {
            if !Theme.Motion.reduced {
                GeometryReader { g in
                    LinearGradient(colors: [.clear, Color.primary.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: g.size.width * 0.5)
                        .offset(x: phase * g.size.width)
                        .blendMode(.sourceAtop)
                }
                .onAppear { withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { phase = 1.2 } }
            }
        }
        .compositingGroup()
    }
}

extension String {
    func plural(_ n: Int) -> String { n == 1 ? self : self + "s" }
}

func countText(_ n: Int, _ noun: String) -> String { "\(n.formatted()) \(noun.plural(n))" }
