import SwiftUI
import UIKit

/// Every color and font in Memlock comes from here, so restyling the app
/// means editing this one file.
///
/// The look is "pastel green layering": a cream base, soft sage cards on top,
/// and a deeper olive green for anything you can tap.
enum Theme {
    // MARK: Colors (each has a light and a dark mode value)

    /// The app background: warm cream.
    static let background = Color(light: 0xF5F2E4, dark: 0x161A14)
    /// First layer on the background: pale sage cards.
    static let card = Color(light: 0xE4EBD6, dark: 0x232B1F)
    /// Second layer: stronger sage, used for panels and selected states.
    static let panel = Color(light: 0xB8C8A4, dark: 0x34422D)
    /// Empty slots (days without a photo) in calendars and week strips.
    static let empty = Color(light: 0xD7E0C6, dark: 0x2B3526)
    /// Buttons and the selected tab.
    static let accent = Color(light: 0x52703F, dark: 0xA9C98F)
    /// The little leaf in the wordmark.
    static let leaf = Color(light: 0x9CC27A, dark: 0x9CC27A)
    /// Round buttons floating over the camera.
    static let moss = Color(light: 0x5F6E4C, dark: 0x5F6E4C)
    /// Main text.
    static let ink = Color(light: 0x2C3524, dark: 0xEEF2E6)
    /// Secondary text.
    static let muted = Color(light: 0x7D8670, dark: 0x9AA38D)
    /// Text and icons on top of `accent`.
    static let onAccent = Color(light: 0xF8F6EC, dark: 0x1A2216)
    /// Light text and icons over the camera preview.
    static let cream = Color(light: 0xFBF8EE, dark: 0xFBF8EE)

    // MARK: Fonts

    /// Serif type for the wordmark and big titles, for a soft "journal" feel.
    static func display(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif, weight: weight)
    }

    // MARK: Shapes

    static let cardRadius: CGFloat = 24
    static let tileRadius: CGFloat = 12
}

extension Color {
    /// A color that switches between two hex values for light and dark mode.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

// MARK: - Reusable pieces

/// The leaf + "Memlock" wordmark from the top of the camera.
struct Wordmark: View {
    var color: Color = Theme.ink
    var size: Font.TextStyle = .title2

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "leaf.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.leaf)
                .rotationEffect(.degrees(-20))
            Text("Memlock")
                .font(Theme.display(size))
                .foregroundStyle(color)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Memlock")
    }
}

/// A screen title in the journal serif, with an optional subtitle.
struct ScreenHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.display(.largeTitle, weight: .medium))
                    .foregroundStyle(Theme.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer()
            trailing
        }
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// Big olive capsule button ("Save memory", "Allow Camera").
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Theme.accent, in: Capsule())
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Soft sage capsule for secondary actions.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.accent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Theme.card, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Shrinks slightly while pressed. Used for round icon buttons and tiles.
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.92

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension View {
    /// Gives the status bar a solid cream background, so scrolled content
    /// doesn't show through behind the clock.
    func statusBarBacking() -> some View {
        overlay(alignment: .top) {
            Theme.background
                .frame(height: 0)
                .ignoresSafeArea(edges: .top)
        }
    }

    /// Wraps content in a pale sage card: the "first layer" of the design.
    func cardStyle(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
