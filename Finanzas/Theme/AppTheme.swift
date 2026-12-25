import SwiftUI
import AppKit

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }

    /// Colour that adapts to the effective appearance (including the in-app override).
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

enum AppTheme {
    // Surfaces and ink are the app's own, tuned for contrast (body text ≥ 4.5:1 in both appearances).
    // The accent is the asset catalog's AccentColor, so macOS still honours a colour the user forces system-wide.
    static let background = Color(light: 0xF5F5F2, dark: 0x111215)
    static let card = Color(light: 0xFFFFFF, dark: 0x1C1E23)
    /// Tracks, wells and quiet fills inside a card.
    static let cardSecondary = Color(light: 0xEFEFEB, dark: 0x282B32)
    static let separator = Color(light: 0xE4E4DF, dark: 0x32353D)

    // Text
    static let textPrimary = Color(light: 0x17181C, dark: 0xF2F2F4)
    static let textSecondary = Color(light: 0x5F6368, dark: 0xAEB0B8)

    // Semantic
    static let accent = Color(nsColor: .controlAccentColor)
    static let controlAccent = Color(nsColor: .controlAccentColor)
    static let accentSoft = Color(nsColor: NSColor(name: nil) { _ in NSColor.controlAccentColor.withAlphaComponent(0.12) })
    /// Text and icons placed on top of the accent colour.
    static let onAccent = Color.white

    static let positive = Color(light: 0x0F7A4D, dark: 0x4CD597)
    static let negative = Color(light: 0xB42342, dark: 0xFF7A93)
    static let warning = Color(light: 0x8A5A00, dark: 0xF2B84B)
    /// Amber for bars and tinted surfaces; `warning` is the darker ink for text on light backgrounds.
    static let warningFill = Color(light: 0xA86D00, dark: 0xF2B84B)

    /// Distinct hues for portfolio segments and their legends, in a fixed order.
    static let chartPalette: [Color] = [
        Color(light: 0x2A6FDB, dark: 0x3D8EF0),
        Color(light: 0xD9620F, dark: 0xE0701F),
        Color(light: 0x00917A, dark: 0x12A58C),
        Color(light: 0xB07D00, dark: 0xBD8A00),
        Color(light: 0xCF4F93, dark: 0xDC5A9E),
        Color(light: 0x3D8C12, dark: 0x4F9E28),
        Color(light: 0x7A55D9, dark: 0x9274EE),
        Color(light: 0x73777F, dark: 0x8E939C)
    ]

    enum Radius {
        static let card: CGFloat = 14
        static let small: CGFloat = 8
        static let chip: CGFloat = 6
    }

    enum Spacing {
        static let screen: CGFloat = 24
        static let card: CGFloat = 18
        static let section: CGFloat = 16
        static let item: CGFloat = 12
    }

    /// Every screen shares one reading width, so the left edge never jumps between sections.
    static let contentWidth: CGFloat = 1120

    enum Motion {
        static let navigation = Animation.easeInOut(duration: 0.18)
        static let interaction = Animation.easeOut(duration: 0.20)
        static let press = Animation.easeOut(duration: 0.10)
        static let release = Animation.easeOut(duration: 0.20)
        static let layout = Animation.smooth(duration: 0.24)
        static let value = Animation.easeOut(duration: 0.30)
        static let highlight = Animation.easeInOut(duration: 0.18)

        static let reveal = AnyTransition.opacity
    }

    /// Display amounts: large, tabular, calm.
    static func amountFont(_ style: Font.TextStyle = .largeTitle) -> Font {
        .system(style, design: .default).weight(.semibold).monospacedDigit()
    }

    static let eyebrow: Font = .callout.weight(.medium)
}

extension FinanceCategory {
    /// Category colour for icons, charts and tinted surfaces.
    var color: Color { Color(light: accentHex, dark: darkAccentHex) }

    /// Icons drawn in the category colour; body text always uses the text colours instead.
    var labelColor: Color { color }
}

extension View {
    /// Quiet metric label; section titles use SectionHeader.
    func eyebrowStyle() -> some View {
        self.font(AppTheme.eyebrow)
            .foregroundStyle(AppTheme.textSecondary)
    }

    /// Shared, quiet content background.
    func screenBackground() -> some View {
        self.background { AmbientBackground().ignoresSafeArea() }
    }
}

/// A flat canvas: cards carry the structure, so nothing competes with the figures.
struct AmbientBackground: View {
    var body: some View { AppTheme.background }
}

/// Content surfaces share one fill, border and soft shadow.
struct FinanceSurface: ViewModifier {
    var secondary = false
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppTheme.Radius.card, style: .continuous)
        content
            .background {
                shape.fill(secondary ? AppTheme.cardSecondary : AppTheme.card)
                    .shadow(color: .black.opacity(secondary || scheme == .dark ? 0 : 0.04), radius: 8, y: 2)
            }
            .overlay { shape.strokeBorder(AppTheme.separator, lineWidth: 1) }
    }
}

extension View {
    func financeSurface(secondary: Bool = false) -> some View {
        modifier(FinanceSurface(secondary: secondary))
    }
}

/// Local press feedback without moving or shrinking readable content.
struct PressableStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.5)
            .animation(reduceMotion ? nil : (configuration.isPressed ? AppTheme.Motion.press : AppTheme.Motion.release), value: configuration.isPressed)
    }
}

/// Native button styles retain Apple's focus, press, hover and disabled behaviour.
struct PrimaryButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 32)
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.small))
            .controlSize(.large)
            .tint(AppTheme.controlAccent)
    }
}

struct CompactPrimaryButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.small))
            .controlSize(.large)
            .tint(AppTheme.controlAccent)
    }
}

struct SecondaryButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: AppTheme.Radius.small))
            .controlSize(.large)
            // Neutral by default: one filled accent button per screen carries the emphasis.
            .tint(configuration.role == .destructive ? AppTheme.negative : nil)
    }
}


extension View {
    /// Sheets open at their ideal size but can shrink on small windows and grow on large ones.
    func sheetFrame(width: CGFloat, height: CGFloat) -> some View {
        frame(minWidth: min(width, max(360, width * 0.78)), idealWidth: width, maxWidth: width * 1.7,
              minHeight: min(height, max(320, height * 0.72)), idealHeight: height, maxHeight: height * 1.6)
    }
}

/// Two columns when there is room (primary grows, secondary stays between `sideMin` and `sideMax`),
/// a single column otherwise. Decides from the width it is actually given.
struct AdaptiveColumns<Primary: View, Secondary: View>: View {
    var sideMin: CGFloat = 300
    var sideMax: CGFloat = 380
    var spacing: CGFloat = AppTheme.Spacing.item
    var primaryMin: CGFloat = 380
    @ViewBuilder var primary: Primary
    @ViewBuilder var secondary: Secondary

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: spacing) {
                primary.frame(minWidth: primaryMin, maxWidth: .infinity)
                secondary.frame(minWidth: sideMin, maxWidth: sideMax)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: spacing) {
                primary
                secondary
            }
        }
    }
}

/// Section title with a small accent tick, used across the screens.
struct SectionTitle: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(AppTheme.textPrimary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

