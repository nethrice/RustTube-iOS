// A break from Shorts: after as many as someone chose the app asks whether to go on. Whoever
// takes the break finds the app covered until it is over. Off until someone turns it on.

import Observation
import SwiftUI

@MainActor @Observable
final class ShortsBreak {
    static let shared = ShortsBreak()

    /// After how many Shorts, 0 for never.
    var after: Int {
        didSet {
            UserDefaults.standard.set(after, forKey: "breakAfter")
            count = 0
        }
    }
    /// The switch. It remembers the number for the next time.
    var isOn: Bool {
        get { after > 0 }
        set {
            if after > 0 { UserDefaults.standard.set(after, forKey: "breakLast") }
            let last = UserDefaults.standard.integer(forKey: "breakLast")
            after = newValue ? (last > 0 ? last : 20) : 0
        }
    }
    /// How long a break is, in minutes.
    var minutes: Int { didSet { UserDefaults.standard.set(minutes, forKey: "breakMinutes") } }

    /// The question is on the screen.
    private(set) var asks = false
    /// The break, from when to when.
    private(set) var time: ClosedRange<Date>?
    /// Swipes since the last question.
    private(set) var count = 0
    @ObservationIgnored private var last = Date.distantPast
    @ObservationIgnored private var ending: Task<Void, Never>?

    var isInTheWay: Bool { asks || time != nil }

    private init() {
        let saved = UserDefaults.standard
        after = saved.integer(forKey: "breakAfter")
        minutes = max(saved.object(forKey: "breakMinutes") as? Int ?? 5, 1)
        // Ending the app doesn't end the break.
        if let from = saved.object(forKey: "breakFrom") as? Date, let to = saved.object(forKey: "breakTo") as? Date, from < to { time = from...to }
        look()
    }

    /// Another Short was swiped to.
    func swiped() {
        guard after > 0, !isInTheWay else { return }
        // Half an hour without any was a break already.
        if -last.timeIntervalSinceNow > 1800 { count = 0 }
        (count, last) = (count + 1, Date())
        guard count >= after else { return }
        Smooth.shared.keep()
        withAnimation(Motion.spatial) { asks = true }
    }

    func goOn() {
        count = 0
        withAnimation(Motion.effect) { asks = false }
        ShortsModel.shared.goOn()
    }

    func rest() {
        count = 0
        let router = Router.shared
        // Home is what someone comes back to, and not the next Short.
        for tab in router.paths.keys { router.paths[tab]?.removeAll { $0 == .shorts } }
        router.tab = router.has(.home) ? .home : router.tabs.first { $0 != .shorts } ?? .you
        PlayerModel.shared.makeRoom()
        let new = Date()...Date().addingTimeInterval(Double(minutes) * 60)
        UserDefaults.standard.set(new.lowerBound, forKey: "breakFrom")
        UserDefaults.standard.set(new.upperBound, forKey: "breakTo")
        Smooth.shared.keep()
        withAnimation(Motion.spatial) { (asks, time) = (false, new) }
        look()
    }

    func end() {
        ending?.cancel()
        UserDefaults.standard.removeObject(forKey: "breakFrom")
        UserDefaults.standard.removeObject(forKey: "breakTo")
        Smooth.shared.keep()
        withAnimation(Motion.spatial) { time = nil }
    }

    /// Also when the app comes back: it can be over since a while.
    func look() {
        ending?.cancel()
        guard let time else { return }
        // Someone set the clock back.
        guard Date() < time.upperBound, Date() >= time.lowerBound.addingTimeInterval(-60) else { return end() }
        ending = Task {
            try? await Task.sleep(for: .seconds(time.upperBound.timeIntervalSinceNow))
            if !Task.isCancelled { end() }
        }
    }
}

/// Lies over the whole app while it asks and while the break lasts.
struct BreakCover: View {
    @State private var rest = ShortsBreak.shared
    @Environment(\.palette) private var palette
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            if rest.isInTheWay {
                Rectangle().fill(.ultraThinMaterial)
                    .overlay { palette[.surface].opacity(0.45) }
                    .ignoresSafeArea()
                    // Nothing below it can be touched.
                    .contentShape(Rectangle())
                    .onTapGesture {}
                    .transition(.opacity)
                Group {
                    if let time = rest.time { Resting(time: time) } else { question }
                }
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(rest.isInTheWay ? .isModal : [])
        .sensoryFeedback(.warning, trigger: rest.asks) { $1 }
        .onChange(of: phase) { if phase == .active { rest.look() } }
    }

    private var question: some View {
        VStack(spacing: 22) {
            Breathing(size: 190, share: { _ in 1 })
            VStack(spacing: 8) {
                Text("Time for a break?").font(.headline1).foregroundStyle(palette[.onSurface])
                Text("You watched \(rest.count) Shorts in a row.").font(.words).foregroundStyle(palette[.onSurfaceVariant])
            }
            .multilineTextAlignment(.center)
            VStack(spacing: 10) {
                Button { rest.rest() } label: {
                    Text("Take a break, \(Self.name(rest.minutes))").frame(maxWidth: .infinity)
                }
                .rtButton(look: .filled, height: 54)
                Button { rest.goOn() } label: { Text("Continue").frame(maxWidth: .infinity) }.rtButton(height: 54)
            }
        }
        .padding(28)
        .frame(maxWidth: 420)
    }

    static func name(_ minutes: Int) -> String { minutes == 1 ? said("1 minute") : String(localized: "\(minutes) minutes") }
}

private struct Resting: View {
    var time: ClosedRange<Date>
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 26) {
            Breathing(size: 250) { now in
                let whole = time.upperBound.timeIntervalSince(time.lowerBound)
                return min(max(time.upperBound.timeIntervalSince(now) / whole, 0), 1)
            }
            VStack(spacing: 8) {
                Text("Take a breath").font(.headline1).foregroundStyle(palette[.onSurface])
                // iOS counts it down by itself.
                Text(timerInterval: time, countsDown: true)
                    .font(.google(34, .semibold, like: .largeTitle).monospacedDigit())
                    .foregroundStyle(palette[.primary])
                Text("Look away from the screen for a while. RustTube is back when the ring is empty.")
                    .font(.words)
                    .foregroundStyle(palette[.onSurfaceVariant])
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HoldToEnd()
        }
        .padding(28)
        .frame(maxWidth: 420)
    }
}

/// The way out for whoever really needs it. Holding takes long enough to think again.
private struct HoldToEnd: View {
    @State private var isHeld = false
    @Environment(\.palette) private var palette

    var body: some View {
        Text("Hold to end the break")
            .font(.label)
            .foregroundStyle(palette[.onSurfaceVariant])
            .padding(.horizontal, 22)
            .frame(height: 44)
            .background(alignment: .leading) {
                GeometryReader { area in palette[.primaryContainer].frame(width: isHeld ? area.size.width : 0) }
            }
            .background(palette[.surfaceHigh])
            .clipShape(Capsule())
            .contentShape(Capsule())
            .onLongPressGesture(minimumDuration: 3, maximumDistance: 60) {
                ShortsBreak.shared.end()
            } onPressingChanged: { isPressed in
                withAnimation(isPressed ? .linear(duration: 3) : .easeOut(duration: 0.25)) { isHeld = isPressed }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { ShortsBreak.shared.end() }
    }
}

/// The crab breathes, slowly, and a wavy ring rolls around it. `share` is how much of the ring
/// is there.
private struct Breathing: View {
    var size: CGFloat
    var share: (Date) -> Double
    @Environment(\.palette) private var palette

    var body: some View {
        TimelineView(.animation(paused: Motion.isOff)) { time in
            let now = time.date.timeIntervalSinceReferenceDate
            // In and out take four seconds each.
            let breath = Motion.isOff ? 0.5 : (1 - cos(now / 8 * 2 * .pi)) / 2
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [palette[.primary].opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: size * 0.62))
                    .scaleEffect(0.8 + breath * 0.35)
                Canvas { canvas, area in
                    let rest = share(time.date)
                    let middle = CGPoint(x: area.width / 2, y: area.height / 2)
                    let radius = Double(size) * (0.4 + breath * 0.035)
                    let line = StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round)
                    canvas.stroke(Self.wave(middle, radius, 0, 1), with: .color(palette[.primary].opacity(0.18)), style: line)
                    if rest > 0.002 {
                        canvas.stroke(Self.wave(middle, radius, now.truncatingRemainder(dividingBy: 60 * .pi) * 0.8, rest), with: .color(palette[.primary]), style: line)
                    }
                }
                Image("Crab").resizable().scaledToFit()
                    .frame(width: size * 0.42)
                    .scaleEffect(0.94 + breath * 0.12)
                    .rotationEffect(.degrees(sin(now / 8 * 2 * .pi) * 3))
            }
            .frame(width: size * 1.25, height: size * 1.25)
        }
        .accessibilityHidden(true)
    }

    private static func wave(_ middle: CGPoint, _ radius: Double, _ phase: Double, _ share: Double) -> Path {
        var path = Path()
        let steps = max(Int(share * 240), 2)
        for step in 0...steps {
            let turn = Double(step) / Double(steps) * share * 2 * .pi
            let r = radius + sin(turn * 14 + phase) * radius * 0.035
            // From the top, like a clock
            let point = CGPoint(x: middle.x + r * sin(turn), y: middle.y - r * cos(turn))
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}
