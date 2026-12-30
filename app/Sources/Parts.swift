// Buttons, chips, switches, the loader and the wavy line: Material 3 Expressive
// for iPhone, and in the native look the system's own parts. Shapes answer a finger
// by changing.

import SwiftUI

// MARK: Pressing

/// Asks the screen for 120 pictures a second while something moves. Left to itself, iOS
/// often stays at 60 or 80. It lets go afterwards, to save the battery.
@MainActor
final class Smooth: NSObject {
    static let shared = Smooth()

    private var link: CADisplayLink?
    private var until = 0.0

    func keep(for seconds: Double = 0.9) {
        until = CACurrentMediaTime() + seconds
        guard link == nil, Turning.screen.maximumFramesPerSecond > 60 else { return }
        let new = CADisplayLink(target: self, selector: #selector(check))
        new.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        new.add(to: .main, forMode: .common)
        link = new
    }

    @objc private func check() {
        guard CACurrentMediaTime() > until else { return }
        link?.invalidate()
        link = nil
    }
}

/// Lists and pictures give way a little. `touched` runs the moment a finger
/// comes down, before it is known to be a tap.
struct Soft: ButtonStyle {
    var scale = 0.97
    var touched: () -> Void = {}

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !Motion.isOff ? scale : 1)
            .animation(Motion.spatialFast, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                Smooth.shared.keep()
                if pressed { touched() }
            }
    }
}

/// A button that squares off while it is pressed.
struct MaterialButton: ButtonStyle {
    enum Look { case filled, tonal, plain }

    var look = Look.tonal
    var height: CGFloat = 44
    /// As wide as high, for a single icon.
    var icon = false
    /// Something that is switched on is a rounded square all the time.
    var isOn = false
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let radius = configuration.isPressed ? height * 0.22 : isOn ? height * 0.34 : height / 2
        configuration.label
            .font(.label)
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .padding(.horizontal, icon ? 0 : height * 0.42)
            .frame(width: icon ? height : nil, height: height)
            .foregroundStyle(ink)
            .modifier(Surface(paper: look == .plain ? nil : paper, isStrong: look == .filled || isOn, radius: radius))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Rectangle())
            .animation(Motion.spatialFast, value: configuration.isPressed)
            .animation(Motion.spatialFast, value: isOn)
    }

    /// A plain one is only its letters, also with glass.
    private struct Surface: ViewModifier {
        var paper: Color?
        var isStrong: Bool
        var radius: CGFloat

        func body(content: Content) -> some View {
            if let paper {
                content.paper(paper, in: RoundedRectangle(cornerRadius: radius, style: .continuous), tint: isStrong ? 0.85 : 0.25, presses: true)
            } else {
                content
            }
        }
    }

    private var ink: Color {
        switch look {
        case .filled: palette[.onPrimary]
        case .tonal: isOn ? palette[.onPrimary] : palette[.onSecondaryContainer]
        case .plain: isOn ? palette[.primary] : palette[.onSurface]
        }
    }

    private var paper: Color {
        switch look {
        case .filled: palette[.primary]
        case .tonal: isOn ? palette[.primary] : palette[.secondaryContainer]
        case .plain: .clear
        }
    }
}

/// The button look of the app. In the native look it is one of the system's glass buttons,
/// prominent for the main action and for what is switched on. Otherwise it is `MaterialButton`.
/// Where `.buttonStyle(MaterialButton(...))` stood, this stands now.
extension View {
    func rtButton(look: MaterialButton.Look = .tonal, height: CGFloat = 44, icon: Bool = false, isOn: Bool = false) -> some View {
        modifier(ButtonLook(look: look, height: height, icon: icon, isOn: isOn))
    }

    /// The switch of a setting: the system's own in the native look, `MaterialSwitch` otherwise.
    func rtSwitch() -> some View { modifier(SwitchLook()) }
}

private struct ButtonLook: ViewModifier {
    var look: MaterialButton.Look
    var height: CGFloat
    var icon: Bool
    var isOn: Bool
    @Environment(\.isNative) private var isNative

    func body(content: Content) -> some View {
        if isNative, #available(iOS 26, *) {
            native(content)
        } else {
            content.buttonStyle(MaterialButton(look: look, height: height, icon: icon, isOn: isOn))
        }
    }

    @available(iOS 26, *)
    @ViewBuilder
    private func native(_ content: Content) -> some View {
        let isProminent = look == .filled || (look == .tonal && isOn)
        let shape: ButtonBorderShape = icon ? .circle : .capsule
        let size: ControlSize = height < 40 ? .small : height < 48 ? .regular : .large
        if look == .plain {
            content.buttonStyle(.plain)
        } else if isProminent {
            content.buttonStyle(.glassProminent).buttonBorderShape(shape).controlSize(size)
        } else {
            content.buttonStyle(.glass).buttonBorderShape(shape).controlSize(size)
        }
    }
}

private struct SwitchLook: ViewModifier {
    @Environment(\.isNative) private var isNative

    func body(content: Content) -> some View {
        if isNative {
            content.toggleStyle(.switch)
        } else {
            content.toggleStyle(MaterialSwitch())
        }
    }
}

struct Chip: View {
    /// Shown as they are: they can be the name of a folder or a chapter.
    var words: String
    var isOn: Bool
    var action: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.isNative) private var isNative

    var body: some View {
        if isNative {
            Button(action: action) {
                Text(words)
                    .font(.label)
                    .lineLimit(1)
                    .fixedSize()
            }
            .rtButton(look: .tonal, height: 36, isOn: isOn)
            .accessibilityAddTraits(isOn ? .isSelected : [])
        } else {
            material
        }
    }

    private var material: some View {
        Button(action: action) {
            Text(words)
                .font(.label)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isOn ? palette[.onPrimary] : palette[.onSurface])
                .padding(.horizontal, isOn ? 18 : 14)
                .frame(height: 36)
        }
        .buttonStyle(ChipStyle(isOn: isOn))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private struct ChipStyle: ButtonStyle {
        var isOn: Bool
        @Environment(\.palette) private var palette

        func makeBody(configuration: Configuration) -> some View {
            let radius: CGFloat = configuration.isPressed ? 6 : isOn ? 18 : 10
            configuration.label
                .paper(
                    isOn ? palette[.primary] : palette[.surfaceHigh],
                    in: RoundedRectangle(cornerRadius: radius, style: .continuous),
                    tint: isOn ? 0.85 : 0, presses: true
                )
                .animation(Motion.spatialFast, value: configuration.isPressed)
                .animation(Motion.spatial, value: isOn)
        }
    }
}

/// Material's switch: the knob grows when it is on and swells under a finger.
struct MaterialSwitch: ToggleStyle {
    @Environment(\.palette) private var palette
    @Environment(\.isGlass) private var isGlass

    func makeBody(configuration: Configuration) -> some View {
        if isGlass {
            // The iPhone's own one is made of glass already. The whole row counts, as with the other.
            HStack(spacing: 16) {
                Button { configuration.isOn.toggle() } label: {
                    configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(Soft(scale: 0.985))
                Toggle("", isOn: configuration.$isOn).labelsHidden().toggleStyle(.switch).tint(palette[.primary])
            }
            .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
        } else {
            material(configuration)
        }
    }

    private func material(_ configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 16) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                Knob(isOn: configuration.isOn)
            }
        }
        .buttonStyle(Soft(scale: 0.985))
        .sensoryFeedback(.selection, trigger: configuration.isOn)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }

    private struct Knob: View {
        var isOn: Bool
        @Environment(\.palette) private var palette

        var body: some View {
            Capsule()
                .fill(isOn ? palette[.primary] : palette[.surfaceHighest])
                .strokeBorder(isOn ? .clear : palette[.outline], lineWidth: 2)
                .frame(width: 52, height: 32)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(isOn ? palette[.onPrimary] : palette[.outline])
                        .overlay {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(palette[.primary])
                                .opacity(isOn ? 1 : 0)
                                .scaleEffect(isOn ? 1 : 0.3)
                        }
                        .frame(width: isOn ? 24 : 16, height: isOn ? 24 : 16)
                        .padding(.horizontal, isOn ? 4 : 8)
                }
                .animation(Motion.spatialFast, value: isOn)
        }
    }
}

// MARK: Loader

/// Material's waiting sign: one shape turns into the next, and each change
/// gives it a little spin.
struct Loader: View {
    var size: CGFloat = 48
    @Environment(\.palette) private var palette
    @Environment(\.isNative) private var isNative
    @State private var start = Date()

    var body: some View {
        if isNative {
            // The system's own spinner, in the native look.
            ProgressView()
                .controlSize(size >= 40 ? .large : .regular)
                .frame(width: size, height: size)
                .accessibilityLabel("Loading")
        } else {
            material
        }
    }

    private var material: some View {
        TimelineView(.animation(paused: Motion.isOff)) { time in
            Canvas { canvas, area in
                // The clock can be set back while it turns.
                let beat = max(time.date.timeIntervalSince(start) / 0.65, 0)
                let step = Int(beat)
                let part = Self.spring((beat - Double(step)) * 0.65)
                let from = Self.shapes[step % Self.shapes.count]
                let to = Self.shapes[(step + 1) % Self.shapes.count]
                let turn = (Double(step) + part) * 0.8 + beat * 0.25
                let radius = min(area.width, area.height) / 2 * 0.92
                var path = Path()
                for i in from.indices {
                    let angle = Double(i) / Double(from.count) * 2 * .pi + turn
                    let r = radius * (from[i] + (to[i] - from[i]) * part)
                    let point = CGPoint(x: area.width / 2 + r * cos(angle), y: area.height / 2 + r * sin(angle))
                    if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
                path.closeSubpath()
                canvas.fill(path, with: .color(palette[.primary]))
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Loading")
    }

    /// Where Material's expressive spring is after some seconds.
    private static func spring(_ seconds: Double) -> Double {
        let (damping, speed) = (0.6, 200.0.squareRoot())
        let swing = speed * (1 - damping * damping).squareRoot()
        let fade = exp(-damping * speed * seconds)
        return 1 - fade * (cos(swing * seconds) + damping * speed / swing * sin(swing * seconds))
    }

    /// Each shape is how far its edge is from the middle, all the way round.
    private static let shapes: [[Double]] = {
        func round(_ edge: (Double) -> Double) -> [Double] {
            (0..<120).map { edge(Double($0) / 120 * 2 * .pi) }
        }
        func corners(_ n: Double, soft: Double) -> [Double] {
            round { angle in
                let part = 2 * Double.pi / n
                let inside = angle.truncatingRemainder(dividingBy: part) - part / 2
                let sharp = cos(part / 2) / cos(inside)
                return sharp * (1 - soft) + soft * 0.9
            }
        }
        func oval(_ flat: Double) -> [Double] {
            round { 1 / (cos($0) * cos($0) + sin($0) * sin($0) / (flat * flat)).squareRoot() }
        }
        return [
            round { 0.86 + 0.12 * cos(10 * $0) },
            round { 0.92 + 0.07 * cos(9 * $0) },
            corners(5, soft: 0.45),
            oval(0.62),
            round { 0.88 + 0.11 * cos(8 * $0) },
            round { 0.86 + 0.13 * cos(4 * $0) },
            oval(0.8),
        ]
    }()
}

/// A loader for a whole page, or the reason why there is nothing.
struct Waiting: View {
    var problem: String?
    var retry: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.isNative) private var isNative

    var body: some View {
        if isNative {
            // The system's own page for an empty place, with the crab and the button to try again.
            Group {
                if let problem {
                    ContentUnavailableView {
                        Image("Crab").resizable().scaledToFit().frame(width: 96).accessibilityHidden(true)
                    } description: {
                        Text(said(problem))
                    } actions: {
                        Button("Try again", action: retry).rtButton(look: .filled)
                    }
                } else {
                    Loader()
                }
            }
            .frame(maxWidth: .infinity, minHeight: 280)
            .transition(.opacity)
        } else {
            material
        }
    }

    private var material: some View {
        VStack(spacing: 20) {
            if let problem {
                Image("Crab").resizable().scaledToFit().frame(width: 96).accessibilityHidden(true)
                Text(said(problem))
                    .font(.words)
                    .foregroundStyle(palette[.onSurfaceVariant])
                    .multilineTextAlignment(.center)
                Button("Try again", action: retry).rtButton(look: .filled)
            } else {
                Loader()
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, minHeight: 280)
        .transition(.opacity)
    }
}

// MARK: The wavy line

/// How far a video is. The played part is a wave that rolls while the video
/// plays and lies flat while it doesn't. A finger can move it.
struct WavyBar: View {
    /// From 0 to 1.
    var value: Double
    var isPlaying: Bool
    /// Colored stretches below the line, and places where it is parted, from 0 to 1.
    var marks: [Mark] = []
    var gaps: [Double] = []
    /// Called when the finger lifts.
    var seek: (Double) -> Void
    /// Called while it moves, and with nothing at the end.
    var dragged: (Double?) -> Void = { _ in }
    @State private var finger: Double?
    /// Also ends when iOS takes the finger away, which `onEnded` doesn't hear of.
    @GestureState private var isTouched = false

    struct Mark: Equatable {
        var start: Double
        var end: Double
        var color: Color
    }

    var body: some View {
        GeometryReader { area in
            Wave(value: finger ?? value, marks: marks, gaps: gaps, height: isPlaying && finger == nil ? 3.2 : 0, thumb: finger == nil ? 16 : 28)
                .animation(Motion.spatial, value: isPlaying)
                .animation(Motion.spatialFast, value: finger == nil)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($isTouched) { _, isTouched, _ in isTouched = true }
                        .onChanged { touch in
                            let place = min(max(touch.location.x / max(area.size.width, 1), 0), 1)
                            finger = place
                            dragged(place)
                        }
                        .onEnded { touch in
                            // Whoever pulls the player down from here doesn't want to jump.
                            let isPulled = touch.translation.height > 60 && touch.translation.height > abs(touch.translation.width)
                            // From the touch itself: a quick tap ends before the state is set.
                            if !isPulled { seek(min(max(touch.location.x / max(area.size.width, 1), 0), 1)) }
                            finger = nil
                            dragged(nil)
                        }
                )
        }
        .frame(height: 32)
        .onChange(of: isTouched) { _, isOn in
            guard !isOn, finger != nil else { return }
            finger = nil
            dragged(nil)
        }
        .sensoryFeedback(.selection, trigger: finger == nil)
        .accessibilityElement()
        .accessibilityLabel("Position")
        .accessibilityValue("\(Int(value * 100)) percent")
        .accessibilityAdjustableAction { direction in
            seek(min(max(value + (direction == .increment ? 0.05 : -0.05), 0), 1))
        }
    }

    private struct Wave: View, Animatable {
        var value: Double
        var marks: [Mark]
        var gaps: [Double]
        var height: Double
        var thumb: Double
        @Environment(\.palette) private var palette

        var animatableData: AnimatablePair<Double, Double> {
            get { AnimatablePair(height, thumb) }
            set { (height, thumb) = (newValue.first, newValue.second) }
        }

        var body: some View {
            TimelineView(.animation(paused: height < 0.05 || Motion.isOff)) { time in
                Canvas { canvas, area in
                    let middle = area.height / 2
                    let place = 3 + (area.width - 6) * value
                    let line = StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
                    let phase = time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60) * 5

                    if place + 8 < area.width {
                        var rest = Path()
                        rest.move(to: CGPoint(x: place + 8, y: middle))
                        rest.addLine(to: CGPoint(x: area.width - 3, y: middle))
                        canvas.stroke(rest, with: .color(.white.opacity(0.35)), style: line)
                    }
                    if place > 11 {
                        var played = Path()
                        played.move(to: CGPoint(x: 3, y: middle + height * sin(phase)))
                        for x in stride(from: 5.0, through: place - 8, by: 2) {
                            // Flat towards the thumb, so that the two meet nicely.
                            let calm = min(1, (place - 8 - x) / 16)
                            played.addLine(to: CGPoint(x: x, y: middle + height * calm * sin(x / 6.4 + phase)))
                        }
                        canvas.stroke(played, with: .color(palette[.primary]), style: line)
                    }
                    for mark in marks {
                        var line = Path()
                        line.move(to: CGPoint(x: 3 + (area.width - 6) * mark.start, y: middle + 8))
                        line.addLine(to: CGPoint(x: 3 + (area.width - 6) * min(mark.end, 1), y: middle + 8))
                        canvas.stroke(line, with: .color(mark.color), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    }
                    for gap in gaps where abs(gap - value) > 0.01 {
                        let dot = CGRect(x: 3 + (area.width - 6) * gap - 1.5, y: middle - 1.5, width: 3, height: 3)
                        canvas.fill(Path(ellipseIn: dot), with: .color(.black.opacity(0.7)))
                    }
                    let knob = CGRect(x: place - 2, y: middle - thumb / 2, width: 4, height: thumb)
                    canvas.fill(Path(roundedRect: knob, cornerRadius: 2), with: .color(palette[.primary]))
                }
            }
        }
    }
}

// MARK: Rows

/// Rows that belong together: round outside, nearly square where they meet.
extension View {
    /// For a sheet about the video: it stays below it, so that both can be used at once.
    func belowVideo(_ room: CGFloat) -> some View { modifier(BelowVideo(room: room)) }
}

private struct BelowVideo: ViewModifier {
    var room: CGFloat

    func body(content: Content) -> some View {
        let place: PresentationDetent = room > 240 ? .height(room) : .fraction(0.66)
        content
            .presentationDetents([place, .large])
            // Scrolling would pull the sheet over the video first. Its upper edge still can.
            .presentationContentInteraction(.scrolls)
            .presentationBackgroundInteraction(room > 240 ? .enabled(upThrough: place) : .automatic)
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(32)
    }
}

struct Rows<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content
    @Environment(\.palette) private var palette
    @Environment(\.isGlass) private var isGlass
    @Environment(\.isNative) private var isNative
    @Environment(\.inForm) private var inForm

    var body: some View {
        if isNative, inForm {
            // A section of the system's own list, drawn by the Form it is in.
            if let title {
                Section {
                    content
                } header: {
                    Text(said(title))
                }
            } else {
                Section { content }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if let title {
                    Text(said(title)).font(.label).foregroundStyle(palette[.primary]).padding(.leading, 16)
                }
                // One sheet of glass for all of them: single ones would cost speed, and glass
                // next to glass looks broken. Outside a Form the native look has a plain surface.
                VStack(spacing: isGlass ? 0 : 2) { content }
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .modifier(Board(color: palette[.surfaceContainer]))
            }
        }
    }
}

/// The sheet behind the rows of a `Rows` that is not in a Form: glass in the other looks, a plain
/// surface in the native one, where glass is for controls only.
private struct Board: ViewModifier {
    var color: Color
    @Environment(\.isNative) private var isNative

    func body(content: Content) -> some View {
        if isNative {
            content.card(color, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        } else {
            content.paper(.clear, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }
}

extension View {
    /// The paper of one row in [Rows]. In the native look the Form draws the row.
    func row(_ palette: Palette) -> some View {
        modifier(RowLook(palette: palette))
    }

    /// Comes up from below, a moment after the one before it. Only the first few
    /// do: moving every card that scrolls in would cost speed.
    @ViewBuilder
    func rises(_ place: Int) -> some View {
        if place < 5 { modifier(Rise(place: place)) } else { self }
    }
}

private struct RowLook: ViewModifier {
    var palette: Palette
    @Environment(\.isNative) private var isNative
    @Environment(\.inForm) private var inForm

    func body(content: Content) -> some View {
        if isNative, inForm {
            // The Form draws the row. All of it answers a finger, not only the words.
            content.contentShape(Rectangle())
        } else {
            content
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                .modifier(RowPaper(color: palette[.surfaceContainer]))
        }
    }
}

private struct RowPaper: ViewModifier {
    var color: Color
    @Environment(\.isGlass) private var isGlass

    func body(content: Content) -> some View {
        content
            .background(isGlass ? .clear : color, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(alignment: .bottom) { if isGlass { Rectangle().fill(.primary.opacity(0.07)).frame(height: 0.7).padding(.leading, 18) } }
    }
}

private struct Rise: ViewModifier {
    var place: Int
    @State private var isThere = false

    func body(content: Content) -> some View {
        content
            .opacity(isThere ? 1 : 0)
            .offset(y: isThere || Motion.isOff ? 0 : 28)
            .scaleEffect(isThere || Motion.isOff ? 1 : 0.97)
            .onAppear {
                // Never more than a tenth of a second behind, or it feels slow.
                withAnimation(Motion.spatial.delay(Double(place) * 0.025)) { isThere = true }
            }
    }
}

/// A thumb that jumps up where someone liked a video with two taps.
struct LikeBurst: View {
    struct Burst: Equatable {
        /// Nothing means the middle.
        var place: CGPoint?
        var turn = Double.random(in: -14...14)
        var id = UUID()
    }

    var burst: Burst?
    @State private var shown: Burst?
    @Environment(\.palette) private var palette

    var body: some View {
        GeometryReader { area in
            if let shown {
                Image(systemName: "hand.thumbsup.fill")
                    .font(.system(size: 76, weight: .semibold))
                    .foregroundStyle(palette[.primary])
                    .shadow(color: .black.opacity(0.35), radius: 14, y: 4)
                    .rotationEffect(.degrees(shown.turn))
                    .position(shown.place ?? CGPoint(x: area.size.width / 2, y: area.size.height / 2))
                    .id(shown.id)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.3).combined(with: .opacity),
                        removal: .offset(y: -36).combined(with: .opacity)
                    ))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .sensoryFeedback(.success, trigger: burst) { $1 != nil }
        .onChange(of: burst) { _, new in
            guard let new else { return }
            Smooth.shared.keep()
            withAnimation(Motion.spatialFast) { shown = new }
            Task {
                try? await Task.sleep(for: .seconds(0.75))
                if shown == new { withAnimation(Motion.effect) { shown = nil } }
            }
        }
    }
}
