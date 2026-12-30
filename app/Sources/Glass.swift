// The looks of the app. Every surface is drawn with `paper`, `card` or `sheetPaper`, so one
// setting changes all of them. Material paints solid colors. Liquid Glass on iOS 26 is the
// system's own: glass only on controls, plain surfaces everywhere else, and no paint of our
// own. On iOS 18 and 25 Liquid Glass is the frosted look, which is the older kind of glass.

import SwiftUI

extension EnvironmentValues {
    @Entry var isGlass = false
    /// The native Liquid Glass look, see `ThemeStore.isNative`.
    @Entry var isNative = false
    /// Whether a Form is around: its sections then draw the rows of the native look.
    @Entry var inForm = false
    /// See `ThemeStore.frost`.
    @Entry var frost = 0.3
}

extension View {
    /// What a button, a control or a bar is made of. `tint` is how much of the color the glass
    /// takes on, `presses` lets it answer a finger. In the native look this is the system's glass,
    /// so use it for controls, and `card` for surfaces that are only content.
    func paper(_ color: Color, in shape: some InsettableShape, tint: Double = 0, presses: Bool = false) -> some View {
        modifier(Paper(color: color, shape: shape, tint: tint, presses: presses))
    }

    /// A surface that is content, such as a card or a row: solid in the native look, and what
    /// `paper` makes of it in the other looks.
    func card(_ color: Color, in shape: some InsettableShape, tint: Double = 0) -> some View {
        modifier(Card(color: color, shape: shape, tint: tint))
    }

    /// Around buttons that stand side by side. Glass can't show other glass, so they have to
    /// share what is behind them. It is also quicker than one after the other. `spacing` is
    /// the one between them: closer ones would flow together.
    func glassGroup(_ spacing: CGFloat) -> some View { modifier(GlassGroup(spacing: spacing)) }

    /// The same for a sheet. iOS makes sheets of glass by itself, if nothing lies in them.
    func sheetPaper(_ color: Color) -> some View { modifier(SheetPaper(color: color)) }
}

private struct Paper<Form: InsettableShape>: ViewModifier {
    var color: Color
    var shape: Form
    var tint: Double
    var presses: Bool
    @Environment(\.isGlass) private var isGlass
    @Environment(\.isNative) private var isNative
    @Environment(\.frost) private var frost
    @Environment(\.palette) private var palette

    /// Up to here Apple's clear glass, from here on its normal one with more and more behind it.
    private static var clear: Double { 0.2 }

    /// What lies behind the glass, so that less shines through.
    private var veil: Color { palette[.surfaceHigh].opacity(max(frost - 0.3, 0) / 0.7 * 0.92) }

    func body(content: Content) -> some View {
        if isNative, #available(iOS 26, *) {
            // The system's own glass, with nothing painted behind it.
            content.glassEffect(
                (frost < Self.clear ? Glass.clear : .regular).tint(tint > 0 ? color.opacity(tint) : nil).interactive(presses),
                in: shape
            )
        } else if !isGlass {
            content.background(color, in: shape)
        } else if #available(iOS 26, *) {
            content
                .glassEffect((frost < Self.clear ? Glass.clear : .regular).tint(tint > 0 ? color.opacity(tint) : nil).interactive(presses), in: shape)
                .background(veil, in: shape)
        } else {
            // Before iOS 26 there is no liquid glass, this is the frosted kind.
            content
                .background(color.opacity(tint * 0.7), in: shape)
                .background(veil, in: shape)
                .background(.ultraThinMaterial, in: shape)
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 0.8
                    )
                    .allowsHitTesting(false)
                }
        }
    }
}

private struct Card<Form: InsettableShape>: ViewModifier {
    var color: Color
    var shape: Form
    var tint: Double
    @Environment(\.isNative) private var isNative

    func body(content: Content) -> some View {
        if isNative {
            content.background(color, in: shape)
        } else {
            content.paper(color, in: shape, tint: tint)
        }
    }
}

private struct GlassGroup: ViewModifier {
    var spacing: CGFloat
    @Environment(\.isGlass) private var isGlass

    func body(content: Content) -> some View {
        if isGlass, #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

private struct SheetPaper: ViewModifier {
    var color: Color
    @Environment(\.isGlass) private var isGlass

    func body(content: Content) -> some View {
        if !isGlass {
            content.background(color)
        } else if #available(iOS 26, *) {
            content
        } else {
            content.presentationBackground(.ultraThinMaterial)
        }
    }
}

/// What lies behind everything. In the native look that is the system's own background, as in
/// its apps: the glass lies on the content, not on paint. The frosted look needs some light in
/// the colors, because glass over one flat color looks like nothing.
struct Ground: View {
    @State private var theme = ThemeStore.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isGlass) private var isGlass
    @Environment(\.isNative) private var isNative
    @Environment(\.palette) private var palette

    var body: some View {
        if isNative {
            palette[.surface]
        } else {
            ZStack {
                palette[.surface]
                // Black means black.
                if isGlass, !(scheme == .dark && theme.isBlack) {
                    glow(palette[.primary], 0.38, UnitPoint(x: 0.05, y: 0.02), 420)
                    glow(palette[.tertiary], 0.32, UnitPoint(x: 1, y: 0.38), 380)
                    glow(palette[.primaryContainer], 0.55, UnitPoint(x: 0.1, y: 0.95), 460)
                }
            }
        }
    }

    private func glow(_ color: Color, _ strength: Double, _ place: UnitPoint, _ size: CGFloat) -> some View {
        RadialGradient(colors: [color.opacity(strength), color.opacity(0)], center: place, startRadius: 0, endRadius: size)
    }
}
