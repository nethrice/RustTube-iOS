// Colors, type and springs. The Material look takes them from the core, which works them out
// with Google's own color math. The native Liquid Glass look takes text, surfaces, type and
// springs from the system, and only the accent comes from the color of the choice. See Glass.swift.

import Observation
import RustTubeCore
import SwiftUI

/// Material's names for what a color is for.
enum Tone: String {
    case primary
    case onPrimary = "on-primary"
    case primaryContainer = "primary-container"
    case onPrimaryContainer = "on-primary-container"
    case secondaryContainer = "secondary-container"
    case onSecondaryContainer = "on-secondary-container"
    case tertiary
    case surface
    case surfaceLow = "surface-low"
    case surfaceContainer = "surface-container"
    case surfaceHigh = "surface-high"
    case surfaceHighest = "surface-highest"
    case onSurface = "on-surface"
    case onSurfaceVariant = "on-surface-variant"
    case outline
    case outlineVariant = "outline-variant"
    case inverseSurface = "inverse-surface"
    case inverseOnSurface = "inverse-on-surface"
}

struct Palette: Equatable {
    private var colors: [String: Color]

    init(_ hex: [String: String]) { colors = hex.mapValues { Color(hex: $0) } }

    init(native colors: [Tone: Color]) {
        self.colors = Dictionary(uniqueKeysWithValues: colors.map { ($0.key.rawValue, $0.value) })
    }

    subscript(_ tone: Tone) -> Color { colors[tone.rawValue] ?? .gray }

    /// The native look: text and surfaces are the system's own colors, so light, dark and the
    /// accessibility settings work by themselves. The accent is the color of the choice.
    static func native(accent: Palette, dark: Bool, black: Bool) -> Palette {
        let isGrey = dark && !black
        return Palette(native: [
            .primary: accent[.primary],
            .onPrimary: accent[.onPrimary],
            .primaryContainer: accent[.primaryContainer],
            .onPrimaryContainer: accent[.onPrimaryContainer],
            .secondaryContainer: accent[.secondaryContainer],
            .onSecondaryContainer: accent[.onSecondaryContainer],
            .tertiary: accent[.tertiary],
            .surface: Color(uiColor: isGrey ? .secondarySystemBackground : .systemBackground),
            .surfaceLow: Color(uiColor: isGrey ? .secondarySystemBackground : .systemBackground),
            .surfaceContainer: Color(uiColor: isGrey ? .tertiarySystemBackground : .secondarySystemBackground),
            .surfaceHigh: Color(uiColor: .tertiarySystemBackground),
            .surfaceHighest: Color(uiColor: .systemGray5),
            .onSurface: Color(uiColor: .label),
            .onSurfaceVariant: Color(uiColor: .secondaryLabel),
            .outline: Color(uiColor: .systemGray3),
            .outlineVariant: Color(uiColor: .separator),
            .inverseSurface: Color(uiColor: .label),
            .inverseOnSurface: Color(uiColor: .systemBackground),
        ])
    }
}

extension Color {
    init(hex: String) {
        let number = UInt32(hex.dropFirst(), radix: 16) ?? 0x808080
        self.init(
            red: Double(number >> 16 & 0xFF) / 255,
            green: Double(number >> 8 & 0xFF) / 255,
            blue: Double(number & 0xFF) / 255
        )
    }
}

extension EnvironmentValues {
    @Entry var palette = ThemeStore.first.dark
}

struct ColorChoice: Identifiable {
    var id: String
    var name: String
    var light: Palette
    var dark: Palette
}

/// The look, for code that has no view to ask: the fonts and the motion read it. ThemeStore
/// keeps it up to date, and starts from the saved choice.
enum Look {
    nonisolated(unsafe) static var isNative = ThemeStore.startsNative
}

@MainActor @Observable
final class ThemeStore {
    static let shared = ThemeStore()

    enum Mode: String, CaseIterable { case system, light, dark }
    enum Movement: String, CaseIterable { case expressive, calm, off }
    /// What the app is made of, see Glass.swift.
    enum Style: String, CaseIterable { case material, glass }

    private(set) var light: Palette
    private(set) var dark: Palette
    private(set) var choices: [ColorChoice]

    /// One of the ids in [choices].
    var color: String { didSet { save(color, "color"); paint() } }
    /// `#rrggbb`, for "Your own".
    var custom: String { didSet { save(custom, "custom"); paint() } }
    /// `#rrggbb`, from the thumbnail of the video that is playing.
    var video: String { didSet { save(video, "video"); if color == "video" { paint() } } }
    var mode: Mode { didSet { save(mode.rawValue, "mode") } }
    /// Dark is really black then.
    var isBlack: Bool { didSet { UserDefaults.standard.set(isBlack, forKey: "black"); paint() } }
    var style: Style { didSet { save(style.rawValue, "style"); Look.isNative = isNative; paint() } }
    /// How frosted the glass is in the frosted look: 0 is clear, 1 hides nearly everything behind it.
    /// The native look only has clear and regular glass, and takes 0.2 as the line between them.
    var frost: Double { didSet { UserDefaults.standard.set(frost, forKey: "frost") } }
    var movement: Movement { didSet { save(movement.rawValue, "movement") } }

    /// The native Liquid Glass look: the glass style, where iOS 26 draws the glass itself.
    var isNative: Bool { style == .glass && Self.hasLiquidGlass }

    /// Whether the saved choice starts as the native look. A new install starts as Liquid Glass.
    nonisolated static var startsNative: Bool {
        (UserDefaults.standard.string(forKey: "style") ?? Style.glass.rawValue) == Style.glass.rawValue && hasLiquidGlass
    }

    /// Real Liquid Glass comes with iOS 26. Older systems show the frosted kind.
    nonisolated static var hasLiquidGlass: Bool {
        if #available(iOS 26, *) { return true }
        return false
    }

    /// What the core answers.
    struct Painted {
        var light: Palette
        var dark: Palette
        var choices: [ColorChoice]
    }

    nonisolated static let first = paint(color: "blue", custom: "#00897b", video: "#4285f4", black: false)

    private init() {
        let saved = UserDefaults.standard
        color = saved.string(forKey: "color") ?? "blue"
        custom = saved.string(forKey: "custom") ?? "#00897b"
        video = saved.string(forKey: "video") ?? "#4285f4"
        style = saved.string(forKey: "style").flatMap(Style.init) ?? .glass
        frost = saved.object(forKey: "frost") as? Double ?? 0.3
        isBlack = saved.bool(forKey: "black")
        mode = saved.string(forKey: "mode").flatMap(Mode.init) ?? .system
        movement = saved.string(forKey: "movement").flatMap(Movement.init) ?? .expressive
        light = Self.first.light
        dark = Self.first.dark
        choices = Self.first.choices
        Look.isNative = isNative
        paint()
    }

    private func save(_ value: String, _ key: String) { UserDefaults.standard.set(value, forKey: key) }

    private func paint() {
        let painted = Self.paint(color: color, custom: custom, video: video, black: isBlack)
        // The native look keeps the color of the choice as its accent and takes the rest from the system.
        let isNativeLook = isNative
        withAnimation(.easeInOut(duration: 0.35)) {
            light = isNativeLook ? Palette.native(accent: painted.light, dark: false, black: false) : painted.light
            dark = isNativeLook ? Palette.native(accent: painted.dark, dark: true, black: isBlack) : painted.dark
            choices = painted.choices
        }
    }

    nonisolated private static func paint(color: String, custom: String, video: String, black: Bool) -> Painted {
        struct Wish: Encodable {
            var color: String
            var custom: String
            var video: String
            var black: Bool
        }
        struct Answer: Decodable {
            struct Choice: Decodable {
                var id: String
                var name: String
                var light: [String: String]
                var dark: [String: String]
            }
            var light: [String: String]
            var dark: [String: String]
            var choices: [Choice]
        }
        let wish = (try? JSONEncoder().encode(Wish(color: color, custom: custom, video: video, black: black))) ?? Data()
        guard let answer: Answer = Core.value(rt_theme, wish) else {
            return Painted(light: Palette([:]), dark: Palette([:]), choices: [])
        }
        return Painted(
            light: Palette(answer.light),
            dark: Palette(answer.dark),
            choices: answer.choices.map {
                ColorChoice(id: $0.id, name: $0.name, light: Palette($0.light), dark: Palette($0.dark))
            }
        )
    }

    /// Takes the color that suits a picture best.
    func follow(_ picture: UIImage) {
        guard let image = picture.cgImage else { return }
        let (width, height) = (96, 54)
        var pixels = Data(count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let canvas = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            canvas.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return }
        // Without transparency the fourth byte holds anything, and the core only takes solid pixels.
        for alpha in stride(from: 3, to: pixels.count, by: 4) { pixels[alpha] = 255 }
        if let seed = Core.text(rt_seed, pixels) { video = seed }
    }
}

/// Material 3 Expressive describes movement as springs. "Spatial" ones move and
/// reshape things and may bounce, "effect" ones change color and never do. The
/// numbers are the ones in RustTube's extension. The native look uses the system's
/// own springs for the same two jobs.
@MainActor
enum Motion {
    static var spatialFast: Animation {
        ThemeStore.shared.isNative
            ? nativeMotion(expressive: .snappy(duration: 0.3), calm: .smooth(duration: 0.3))
            : spatial(expressive: (0.6, 800), calm: (0.9, 1400))
    }
    static var spatial: Animation {
        ThemeStore.shared.isNative
            ? nativeMotion(expressive: .bouncy(duration: 0.5), calm: .smooth(duration: 0.5))
            : spatial(expressive: (0.8, 380), calm: (0.9, 700))
    }
    static var spatialSlow: Animation {
        ThemeStore.shared.isNative
            ? nativeMotion(expressive: .bouncy(duration: 0.7), calm: .smooth(duration: 0.7))
            : spatial(expressive: (0.8, 200), calm: (0.9, 300))
    }
    static var effect: Animation {
        if isOff { return .linear(duration: 0) }
        return ThemeStore.shared.isNative ? .smooth(duration: 0.4) : spring(1, 1600)
    }

    /// Things stay where they are when the phone or the person asks for that.
    static var isOff: Bool { ThemeStore.shared.movement == .off || UIAccessibility.isReduceMotionEnabled }

    /// The system's springs in the native look: expressive bounces a little, calm does not.
    private static func nativeMotion(expressive: Animation, calm: Animation) -> Animation {
        if isOff { return .linear(duration: 0) }
        return ThemeStore.shared.movement == .calm ? calm : expressive
    }

    private static func spatial(expressive: (Double, Double), calm: (Double, Double)) -> Animation {
        if isOff { return .linear(duration: 0) }
        let (damping, stiffness) = ThemeStore.shared.movement == .calm ? calm : expressive
        return spring(damping, stiffness)
    }

    private static func spring(_ damping: Double, _ stiffness: Double) -> Animation {
        // This kind goes on with the speed things have already, also a finger's.
        .spring(Spring(mass: 1, stiffness: stiffness, damping: 2 * damping * stiffness.squareRoot()))
    }
}

extension Font {
    /// Google Sans Flex, in sizes that follow the phone's text size. The native look uses the
    /// system's own font in the same text style, so it grows the same way.
    static func google(_ size: CGFloat, _ weight: Font.Weight = .regular, like style: Font.TextStyle = .body) -> Font {
        if Look.isNative { return .system(style, weight: weight) }
        return .custom("GoogleSansFlex-Regular", size: size, relativeTo: style).weight(weight)
    }

    static var headline1: Font { google(28, .bold, like: .title) }
    static var title1: Font { google(20, .semibold, like: .title3) }
    static var title2: Font { google(16, .semibold, like: .headline) }
    static var words: Font { google(15, like: .body) }
    static var label: Font { google(14, .medium, like: .subheadline) }
    static var small: Font { google(13, like: .footnote) }
}
