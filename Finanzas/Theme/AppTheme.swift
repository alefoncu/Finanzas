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
    // Hallmark · native workbench · blue accent / solid content surfaces / system typography.
    // Pre-emit critique: P4 H4 E4 S4 R5 V4 · adaptive light and dark tokens.
    // Surfaces and text come from the system's semantic colours, so the app follows the user's appearance,
    // accent colour, increased contrast and the rest of macOS without extra work.
    static let background = Color(nsColor: .windowBackgroundColor)
    static let card = Color(nsColor: .controlBackgroundColor)
    static let cardSecondary = Color(nsColor: .quaternarySystemFill)
    static let separator = Color(nsColor: .separatorColor)

    // Text
    static let textPrimary = Color(nsColor: .labelColor)
    static let textSecondary = Color(nsColor: .secondaryLabelColor)

    // Semantic
    /// The user's accent colour (System Settings › Appearance), not a fixed brand blue.
    static let accent = Color(nsColor: .controlAccentColor)
    /// Filled controls and tints use the same system accent.
    static let controlAccent = Color(nsColor: .controlAccentColor)
    /// Text and icons placed on top of the accent colour.
    static let onAccent = Color.white

    // Dashboard spotlight: the accent colour, deepened, with a matching high-contrast text pair.
    static let spotlight = Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let base = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        return base.blended(withFraction: isDark ? 0.62 : 0.70, of: .black) ?? base
    })
    static let spotlightText = Color(hex: 0xFFFFFF)
    static let spotlightSecondary = Color(hex: 0xD2DDEC)
    static let spotlightWarning = Color(hex: 0xFFF5C2)

    /// Secondary hue used only for ambient glows and the hero gradient.
    static let glow = Color(light: 0x985BFF, dark: 0x985BFF)
    static let positive = Color(light: 0x007A42, dark: 0x45E695)
    static let negative = Color(light: 0xC81945, dark: 0xFF6D91)
    static let warning = Color(light: 0x895800, dark: 0xFFD43B)
    /// Amber for bars and tinted surfaces; `warning` is the darker ink for text on light backgrounds.
    static let warningFill = Color(light: 0xE5A00D, dark: 0xFFD43B)

    /// Vivid, distinct hues for portfolio segments and their legends.
    static let chartPalette: [Color] = [
        Color(nsColor: .systemBlue),
        Color(light: 0xFF704D, dark: 0xFF704D),
        Color(light: 0xFFD43B, dark: 0xFFD43B),
        Color(light: 0x985BFF, dark: 0x985BFF),
        Color(light: 0x24CCEF, dark: 0x24CCEF),
        Color(light: 0x98E63B, dark: 0x98E63B),
        Color(light: 0xFF55AA, dark: 0xFF55AA),
        Color(light: 0xFFAC3D, dark: 0xFFAC3D)
    ]

    enum Radius {
        static let card: CGFloat = 10
        static let small: CGFloat = 8
        static let chip: CGFloat = 14
    }

    enum Spacing {
        static let screen: CGFloat = 24
        static let card: CGFloat = 16
        static let section: CGFloat = 24
        static let item: CGFloat = 12
    }

    /// Short opacity transitions for navigation; smooth layout changes without bounce.
    /// Callers disable these animations when Reduce Motion is enabled.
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

    static let eyebrow: Font = .caption.weight(.semibold)
}

extension FinanceCategory {
    /// Saturated category colours are used for charts, bars and tinted surfaces.
    var color: Color { Color(hex: accentHex) }

    /// Stronger ink on light surfaces, brighter ink on dark surfaces.
    var labelColor: Color {
        let components = [16, 8, 0].map { Double((accentHex >> $0) & 0xFF) / 255 }
        let light = NSColor(srgbRed: components[0] * 0.5,
                            green: components[1] * 0.5,
                            blue: components[2] * 0.5, alpha: 1)
        let dark = NSColor(srgbRed: components[0] * 0.7 + 0.3,
                           green: components[1] * 0.7 + 0.3,
                           blue: components[2] * 0.7 + 0.3, alpha: 1)
        return Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }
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

/// A stable canvas keeps charts, forms and financial amounts equally readable.
struct AmbientBackground: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            AppTheme.background
            // A faint wash that follows the time of day. It never exceeds 6 % and is dropped for Increase Contrast
            // and Reduce Transparency, so text contrast is unaffected.
            if contrast == .standard && !reduceTransparency {
                LinearGradient(colors: [tint.opacity(TimeOfDay.current().tintStrength), .clear], startPoint: .top, endPoint: .center)
            }
        }
    }

    private var tint: Color {
        switch TimeOfDay.current() {
        case .morning: return AppTheme.warningFill
        case .afternoon: return AppTheme.accent
        case .evening: return AppTheme.glow
        case .night: return AppTheme.accent
        }
    }
}

/// Content surfaces share one fill and border in both appearances.
struct FinanceSurface: ViewModifier {
    var secondary = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppTheme.Radius.card, style: .continuous)
        content
            .background { shape.fill(secondary ? AppTheme.cardSecondary : AppTheme.card) }
            .overlay { shape.strokeBorder(AppTheme.separator, lineWidth: 0.5) }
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
            .frame(maxWidth: .infinity, minHeight: 44)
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
            // The control tint is tuned for filled buttons; as text on a dark surface it is too dim.
            .tint(configuration.role == .destructive ? AppTheme.negative : AppTheme.accent)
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
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(AppTheme.textPrimary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

