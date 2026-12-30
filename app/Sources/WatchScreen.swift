// The video, its controls and the page below. Pulled down, all of it shrinks into
// a small player above the bar at the bottom and keeps playing.

import AVFoundation
import CoreMotion
import MediaPlayer
import SwiftUI

struct WatchScreen: View {
    /// How much room the bar at the bottom takes.
    var below: CGFloat
    /// The whole screen, and what the camera and the home bar take of it.
    var size: CGSize
    var insets: EdgeInsets

    @State private var model = PlayerModel.shared
    /// 1 is the large player, 0 the small one.
    @State private var openness = 0.0
    @State private var isThere = false
    @Environment(\.palette) private var palette
    @Environment(\.isGlass) private var isGlass

    private let small: CGFloat = 64
    /// An unfolded iPhone or an iPad: there is room for more than the video. A small window on
    /// an iPad counts, too, because it doesn't turn along.
    private var isLarge: Bool { min(size.width, size.height) >= 560 || UIDevice.current.userInterfaceIdiom == .pad }
    /// The video fills the screen.
    private var isWide: Bool { isLarge ? model.fillsScreen : size.width > size.height }
    /// What comes next stands beside the video.
    private var isBeside: Bool { isLarge && !isWide && size.width > size.height * 1.05 }
    /// On an iPhone Duo the clock and the camera are at a side, and nothing may lie below them.
    private var room: CGFloat { size.width - insets.leading - insets.trailing }
    private var videoWidth: CGFloat { isBeside ? (room * 0.62).rounded() : room }

    var body: some View {
        let width = between(room - 24, size.width)
        let height = between(small, size.height)
        let video = videoSize
        ZStack(alignment: .topLeading) {
            Ground().opacity(openness)
            if !isGlass { palette[.surfaceHigh].opacity(1 - openness) }

            // Gone when small: even invisible, it would take the touches of what is below.
            if openness > 0 {
                // In full screen it stays, out of sight and as if upright, so that it keeps its place.
                let isTurned = isWide && !isLarge
                // Also in full screen, or the list beside the video would start anew.
                let hasTwo = isLarge && size.width > size.height * 1.05
                let wide = isTurned ? size.height : hasTwo ? (room * 0.62).rounded() : room
                let high = isTurned ? size.width : size.height
                ZStack(alignment: .topLeading) {
                    WatchPage(part: hasTwo ? .about : .all)
                        .frame(width: wide, height: max(high - insets.top - wide * 9 / 16, 0))
                        .offset(x: isTurned ? 0 : insets.leading, y: insets.top + wide * 9 / 16)
                    if hasTwo {
                        WatchPage(part: .next)
                            .frame(width: max(room - wide, 0), height: max(size.height - insets.top, 0))
                            .offset(x: insets.leading + wide, y: insets.top)
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                // A large screen shows sheets in its middle, whatever they ask for.
                .environment(\.roomBelow, isLarge ? 0 : size.height - insets.top - insets.bottom - videoWidth * 9 / 16)
                .opacity(isWide ? 0 : openness * openness)
                .allowsHitTesting(openness == 1 && !isWide)
                .accessibilityHidden(openness < 1 || isWide)
            }

            SmallControls()
                .frame(width: max(width - small * 16 / 9, 0), height: small)
                .offset(x: small * 16 / 9)
                .opacity(1 - openness * 3)
                .allowsHitTesting(openness == 0)
                .accessibilityHidden(openness > 0)

            ZStack {
                Color.black
                // Known already, so there is something to see at once.
                if !model.hasPicture, !model.hadPicture, let item = model.item, let picture = item.thumbnail {
                    Picture(address: picture, width: size.width - 32).hidden(from: item)
                }
                PlayerPicture()
                if openness == 1 {
                    // A video is dark in light mode, too, so it always gets the bright colors.
                    Controls(isWide: isWide, width: isWide ? size.width : videoWidth, insets: insets, minimize: { set(false) })
                        .environment(\.palette, ThemeStore.shared.dark)
                        .environment(\.colorScheme, .dark)
                }
            }
            .frame(width: video.width, height: video.height)
            .clipShape(RoundedRectangle(cornerRadius: between(14, 0), style: .continuous))
            .padding(between(4, 0))
            // Before the offset: what comes after it would only feel touches at the old place.
            .contentShape(Rectangle())
            .onTapGesture { if openness < 1 { set(true) } }
            .gesture(pull)
            .offset(x: isWide ? 0 : between(0, insets.leading), y: isWide ? 0 : between(0, insets.top))

            // Behind the clock the page stays black, like the video.
            Color.black.frame(width: size.width, height: insets.top).opacity(isWide ? 0 : openness)
            HStack(spacing: 0) {
                Color.black.frame(width: insets.leading)
                Spacer(minLength: 0)
                Color.black.frame(width: insets.trailing)
            }
            .frame(width: size.width, height: size.height)
            .opacity(isWide ? 0 : openness)
            .allowsHitTesting(false)
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: between(20, 0), style: .continuous))
        .contentShape(Rectangle())
        // The shadow of a plain shape. One of the whole player would be drawn anew for
        // every picture of the video.
        .background {
            if isGlass {
                if openness < 1 {
                    Color.clear.paper(.clear, in: RoundedRectangle(cornerRadius: between(20, 0), style: .continuous)).opacity(1 - openness)
                }
            } else {
            RoundedRectangle(cornerRadius: between(20, 0), style: .continuous)
                .fill(palette[.surfaceHigh])
                .shadow(color: .black.opacity(0.25 * (1 - openness)), radius: 12, y: 4)
            }
        }
        .offset(x: between(insets.leading + 12, 0), y: between(size.height - below - small - 8, 0))
        .offset(y: isThere ? 0 : 160)
        .onAppear {
            withAnimation(Motion.spatial) {
                isThere = true
                openness = model.isOpen ? 1 : 0
            }
        }
        .onChange(of: model.isOpen, initial: true) {
            Smooth.shared.keep()
            Turning.askAgain()
            Turning.follow(model.isOpen)
        }
        // Folding and unfolding changes it while a video plays.
        .onChange(of: size, initial: true) { old, _ in
            guard isLarge != Turning.isLarge else { return }
            Turning.isLarge = isLarge
            // Full screen stays full screen.
            model.fillsScreen = isLarge && UIDevice.current.userInterfaceIdiom == .phone && model.isOpen && old.width > old.height && min(old.width, old.height) < 560
            Turning.follow(model.isOpen)
        }
        .onChange(of: model.isOpen) { _, open in
            withAnimation(Motion.spatial) {
                openness = open ? 1 : 0
                // The next video starts with the page around it.
                if !open { model.fillsScreen = false }
            }
        }
        .onDisappear {
            Turning.askAgain()
            Turning.follow(false)
        }
        // Here and not on the controls: those go away while the player is small.
        .modifier(Translating())
        .statusBarHidden(isWide && openness == 1)
        .persistentSystemOverlays(isWide && openness == 1 ? .hidden : .automatic)
    }

    private var videoSize: CGSize {
        if isWide, openness == 1 { return size }
        let height = small - 8
        let width = between(height * 16 / 9, videoWidth)
        return CGSize(width: width, height: width * 9 / 16)
    }

    private func between(_ closed: CGFloat, _ open: CGFloat) -> CGFloat { closed + (open - closed) * openness }

    private func set(_ open: Bool) {
        Smooth.shared.keep()
        if !open, isWide { Turning.fill(false) }
        model.isOpen = open
        withAnimation(Motion.spatial) { openness = open ? 1 : 0 }
    }

    private var pull: some Gesture {
        // Measured on the screen, because the video itself moves along with the finger.
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { touch in
                guard !isWide else { return }
                Smooth.shared.keep()
                let way = touch.translation.height / (size.height * 0.75)
                // Lets the animation at the end go on with the speed of the finger
                var move = Transaction()
                move.tracksVelocity = true
                withTransaction(move) { openness = min(max((model.isOpen ? 1 : 0) - way, 0), 1) }
            }
            .onEnded { touch in
                if isWide {
                    guard touch.translation.height > 60 else { return }
                    // Without the swipes at the sides one pull does all of it.
                    if Watching.shared.slides { Turning.fill(false) } else { set(false) }
                    return
                }
                // Where the finger was going counts more than where it stopped.
                let end = touch.predictedEndTranslation.height
                set(model.isOpen ? end < size.height * 0.25 : end < -40)
            }
    }
}

/// Turns the screen without anyone turning the phone.
@MainActor
enum Turning {
    private static var scene: UIWindowScene? { UIApplication.shared.connectedScenes.first as? UIWindowScene }

    /// The one the app is on. An iPhone Duo has two.
    static var screen: UIScreen { scene?.screen ?? .main }

    private static let motion = CMMotionManager()
    /// There is room for the video and the page around it, so nothing has to turn.
    static var isLarge = false
    /// How the phone was held last.
    private static var held: UIInterfaceOrientationMask?

    /// Turns along with the phone while a video is open. iOS does that too, but not with
    /// the rotation lock on.
    static func follow(_ on: Bool) {
        motion.stopDeviceMotionUpdates()
        held = nil
        guard on, !isLarge, Watching.shared.turnsAlong, UIDevice.current.userInterfaceIdiom == .phone, motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 0.2
        motion.startDeviceMotionUpdates(to: .main) { data, _ in
            guard let gravity = data?.gravity else { return }
            MainActor.assumeIsolated {
                // Clearly one way. In between, or flat on a table, everything stays.
                let way: UIInterfaceOrientationMask
                if gravity.x < -0.8 { way = .landscapeRight } else if gravity.x > 0.8 { way = .landscapeLeft } else if gravity.y < -0.8 { way = .portrait } else { return }
                defer { held = way }
                // Only a turn counts, so the full screen button keeps its word.
                guard let held, held != way, UIApplication.shared.applicationState == .active else { return }
                to(way)
            }
        }
    }

    /// iOS remembers which ways are allowed. With a video open there are more.
    static func askAgain() {
        scene?.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }

    /// Full screen, in the way that fits to the screen.
    static func fill(_ isOn: Bool) {
        guard isLarge else { return to(isOn ? .landscapeRight : .portrait) }
        Smooth.shared.keep()
        withAnimation(Motion.spatial) { PlayerModel.shared.fillsScreen = isOn }
    }

    static func to(_ way: UIInterfaceOrientationMask) {
        askAgain()
        scene?.requestGeometryUpdate(.iOS(interfaceOrientations: way))
    }
}

private struct SmallControls: View {
    @State private var model = PlayerModel.shared
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.item.map(Features.shared.title) ?? "").font(.label).foregroundStyle(palette[.onSurface])
                Text(model.item?.channel?.name ?? "").font(.small).foregroundStyle(palette[.onSurfaceVariant])
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { model.isOpen = true }
            .accessibilityAddTraits(.isButton)
            Button { model.toggle() } label: {
                icon(model.isPlaying ? "pause.fill" : "play.fill").contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(Soft(scale: 0.8))
            .accessibilityLabel(model.isPlaying ? "Pause" : "Play")
            Button { withAnimation(Motion.spatial) { model.close() } } label: { icon("xmark") }
                .buttonStyle(Soft(scale: 0.8))
                .accessibilityLabel("Close")
        }
        .padding(.leading, 12)
        .padding(.trailing, 2)
        .overlay(alignment: .bottomLeading) { SmallProgress().allowsHitTesting(false) }
    }

    /// The whole height of the small player can be pressed.
    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(palette[.onSurface])
            .frame(width: 52, height: 64)
            .contentShape(Rectangle())
    }
}

/// Changes four times a second, so it is a view of its own: nothing else has to be
/// made again with it.
private struct SmallProgress: View {
    @State private var model = PlayerModel.shared
    @Environment(\.palette) private var palette

    var body: some View {
        GeometryReader { area in
            Capsule().fill(palette[.primary])
                .frame(width: area.size.width * (model.length > 0 && !Features.shared.isSecret(model.item) ? min(model.seconds / model.length, 1) : 0), height: 3)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

/// What is being said. A view of its own for the same reason.
private struct CaptionLine: View {
    var isWide: Bool
    var isRaised: Bool
    @State private var model = PlayerModel.shared

    var body: some View {
        let (first, second) = (model.line, model.secondLine)
        if let start = (first ?? second)?.start {
            let hasTwo = !Features.shared.second.isEmpty
            VStack(spacing: 3) {
                if let first { Text(first.words).font(.google(isWide ? 20 : 15, .medium)) }
                if model.secondFailed, isRaised { Text("Couldn't translate the captions").font(.google(12, .medium)).foregroundStyle(.white.opacity(0.75)) }
                if let second { Text(second.words).font(.google(isWide ? 17 : 13, .medium)).foregroundStyle(.white.opacity(0.75)) }
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            // Whoever learns a language wants to hear it again.
            .onTapGesture { model.seek(to: start) }
            .allowsHitTesting(hasTwo)
            .accessibilityHint(hasTwo ? "Plays it again" : "")
            .padding(.horizontal, 40)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, isRaised ? 70 : 12)
        }
    }
}

func clock(_ seconds: Double) -> String {
    let all = Int(max(seconds, 0))
    let (hours, minutes, rest) = (all / 3600, all / 60 % 60, all % 60)
    return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
}

/// The time and the bar.
private struct Timeline: View {
    var isWide: Bool
    var isVisible: Bool
    @Binding var dragged: Double?
    var touched: () -> Void
    @State private var model = PlayerModel.shared
    @State private var sponsor = Sponsor.shared

    private var isSecret: Bool { Features.shared.isSecret(model.item) }

    private var gaps: [Double] {
        guard model.length > 0, let chapters = model.page?.chapters else { return [] }
        return chapters.dropFirst().map { $0.start / model.length }
    }

    private var marks: [WavyBar.Mark] {
        guard model.length > 0 else { return [] }
        return sponsor.parts.map { WavyBar.Mark(start: $0.start / model.length, end: $0.end / model.length, color: Sponsor.color(of: $0.kind)) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(model.isLive ? said("Live") : clock(dragged.map { $0 * model.length } ?? model.seconds) + (isSecret ? "" : " / " + clock(model.length)))
                    .font(.small.monospacedDigit())
                    .padding(.leading, 10)
                if let chapter = model.chapter, !isSecret { Text("· " + chapter.title).font(.small).lineLimit(1) }
                Spacer()
                Button {
                    Turning.fill(!isWide)
                    touched()
                } label: {
                    Image(systemName: isWide ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(Soft(scale: 0.82))
                .accessibilityLabel("Full screen")
            }
            // How far the bar is would tell how a match ends.
            if !model.isLive, !isSecret {
                WavyBar(
                    value: model.length > 0 ? min(model.seconds / model.length, 1) : 0,
                    // No waves nobody sees
                    isPlaying: model.isPlaying && !model.isWaiting && isVisible,
                    marks: marks,
                    gaps: gaps,
                    seek: { model.seek(to: $0 * model.length) },
                    dragged: {
                        dragged = $0
                        touched()
                    }
                )
                .padding(.horizontal, 10)
            }
        }
    }
}

// MARK: Controls over the video

private struct Controls: View {
    var isWide: Bool
    var width: CGFloat
    var insets: EdgeInsets
    var minimize: () -> Void
    @State private var model = PlayerModel.shared
    @State private var sponsor = Sponsor.shared
    @State private var features = Features.shared
    @State private var pip = PiP.shared
    @State private var isShown = true
    @State private var hiding: Task<Void, Never>?
    @State private var dragged: Double?
    @State private var jump: Jump?
    /// Set when two taps liked the video.
    @State private var liked: LikeBurst.Burst?
    @State private var wantsAccount = false
    /// The controls came with a tap a moment ago. A second tap is meant for the video, and not
    /// for a button that is under the finger now.
    @State private var isFresh = false
    @State private var lastTap: Tap?
    @State private var level: Level?
    @State private var levelBefore = 0.0
    /// Goes back by itself, also when iOS interrupts the touch.
    @GestureState private var isHolding = false
    @GestureState private var isSliding = false
    @Environment(\.palette) private var palette

    /// A double tap on one side, and how many seconds came together there.
    private struct Jump: Equatable {
        var isForward: Bool
        var seconds: Int
        var id = UUID()
    }

    /// Where two taps do what.
    private enum Zone { case back, middle, forward }

    private struct Tap {
        var zone: Zone
        var time: Date
        var wasShown: Bool
    }

    /// Brightness or volume while a finger changes it.
    private struct Level: Equatable {
        var icon: String
        var value: Double
    }

    private func pill(_ words: String, _ icon: String) -> some View {
        Label(said(words), systemImage: icon)
            .font(.label.monospacedDigit())
            .foregroundStyle(palette[.onPrimaryContainer])
            .padding(.horizontal, 14)
            .frame(height: 36)
            .paper(palette[.primaryContainer], in: Capsule(), tint: 0.3)
            .transition(.scale(scale: 0.7).combined(with: .opacity))
            .allowsHitTesting(false)
    }

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                // Jumping belongs to the sides, everything between them is the middle.
                zone(.back).frame(width: width * 0.27)
                zone(.middle)
                zone(.forward).frame(width: width * 0.27)
            }
            if isWide, Watching.shared.slides {
                HStack(spacing: 0) {
                    edge(isVolume: false)
                    Spacer(minLength: 0)
                    edge(isVolume: true)
                }
            }
            // Only made invisible: an open menu would close together with its button.
            shown
                .opacity(isVisible ? 1 : 0)
                .allowsHitTesting(isVisible && !isFresh)
                .accessibilityHidden(!isVisible)
            if model.isWaiting, model.problem == nil { Loader(size: 60).allowsHitTesting(false) }
            if let jump { ring(jump) }
            LikeBurst(burst: liked)
            if wantsAccount { pill("Sign in to like", "person.crop.circle").frame(maxHeight: .infinity, alignment: .top).padding(.top, 14) }
            CaptionLine(isWide: isWide, isRaised: isVisible)
            if model.isQuiet, !model.isHeld { pill("Silence", "hare.fill").frame(maxHeight: .infinity, alignment: .top).padding(.top, 14) }
            if model.isHeld { pill(Speeds.name(model.heldSpeed), "forward.fill").frame(maxHeight: .infinity, alignment: .top).padding(.top, 14) }
            if let level { pill("\(Int(level.value * 100)) %", level.icon) }
            if let next = model.upNext { UpNext(item: next) } else if let offer = sponsor.offer { show(offer) }
            if model.hasPanel, isWide { panel }
        }
        .sheet(isPresented: Binding(get: { model.hasPanel && !isWide }, set: { if !$0, !isWide { model.hasPanel = false } })) {
            PlaybackSheet { model.hasPanel = false }
                .themed()
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
        }
        .onAppear(perform: hideLater)
        .onDisappear {
            hiding?.cancel()
            model.hold(false)
            model.hasPanel = false
        }
        .onChange(of: isHolding) { model.hold(isHolding) }
        // Also when iOS takes the finger away, which `onEnded` doesn't hear of.
        .onChange(of: isSliding) { if !isSliding, level != nil { withAnimation(Motion.effect) { level = nil } } }
        .onChange(of: model.isPlaying) { hideLater() }
    }

    private var isVisible: Bool { isShown || model.problem != nil }

    /// Beside the picture, so that a new quality can be seen at once.
    private var panel: some View {
        ZStack(alignment: .trailing) {
            Color.black.opacity(0.25)
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(Motion.spatial) { model.hasPanel = false } }
                .transition(.opacity)
                .accessibilityHidden(true)
            PlaybackPanel { withAnimation(Motion.spatial) { model.hasPanel = false } }
                .frame(width: min(380, width * 0.5))
                .card(palette[.surface].opacity(0.96), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .padding(.vertical, 12)
                .padding(.trailing, max(insets.trailing, 12))
                .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }

    /// Skips a part, or brings back one that was skipped.
    private func show(_ offer: Sponsor.Offer) -> some View {
        let name = sponsor.name(of: offer.part.kind)
        return Button { sponsor.answer() } label: {
            Label(offer.isSkipped ? String(localized: "Skipped: \(name)") : String(localized: "Skip: \(name)"), systemImage: offer.isSkipped ? "arrow.uturn.backward" : "forward.end.fill")
        }
            .rtButton()
            .lineLimit(1)
            .transition(.move(edge: .trailing).combined(with: .opacity))
            // Upright there is little room: with the controls it goes between the buttons at the top.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isShown && !isWide ? .top : .bottomTrailing)
            .padding(.horizontal, isWide ? max(insets.trailing, 16) : isShown ? 96 : 12)
            .padding(.top, 2)
            .padding(.bottom, isShown ? 76 : 16)
    }

    /// The first tap does something at once. Waiting for a second one would make the
    /// app feel slow, so a second one takes the first back and jumps instead.
    private func tap(_ touched: Zone) {
        var zone = touched
        // Quick taps at a side can slip into the middle, and still mean the jump.
        if zone == .middle, let jump { zone = jump.isForward ? .forward : .back }
        let isSecond = lastTap.map { $0.zone == zone && Date().timeIntervalSince($0.time) < 0.32 } ?? false
            && (zone != .middle || Watching.shared.likesByTap)
        guard isSecond, let last = lastTap else {
            lastTap = Tap(zone: zone, time: Date(), wasShown: isShown)
            withAnimation(Motion.effect) { isShown.toggle() }
            hideLater()
            isFresh = isShown
            if isFresh {
                Task {
                    try? await Task.sleep(for: .seconds(0.32))
                    isFresh = false
                }
            }
            return
        }
        lastTap = Tap(zone: zone, time: Date(), wasShown: last.wasShown)
        guard zone != .middle else {
            withAnimation(Motion.spatialFast) { isShown = last.wasShown }
            hideLater()
            return like()
        }
        let isForward = zone == .forward
        let before = jump?.isForward == isForward ? jump?.seconds ?? 0 : 0
        model.skip(isForward ? 10 : -10)
        let new = Jump(isForward: isForward, seconds: before + 10)
        withAnimation(Motion.spatialFast) {
            jump = new
            isShown = last.wasShown
        }
        hideLater()
        Task {
            try? await Task.sleep(for: .seconds(0.7))
            if jump == new { withAnimation(Motion.effect) { jump = nil } }
        }
    }

    private func like() {
        guard Account.shared.isSignedIn else {
            withAnimation(Motion.spatialFast) { wantsAccount = true }
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                withAnimation(Motion.effect) { wantsAccount = false }
            }
            return
        }
        // Again on a liked one only shows it. Taking it back is up to the button.
        if model.standing?.opinion != "like" { model.think("like") }
        liked = LikeBurst.Burst()
    }

    /// A part of the picture. One tap shows the controls. Two jump ten seconds at the sides,
    /// and like the video in the middle.
    private func zone(_ zone: Zone) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture { tap(zone) }
            .gesture(
                LongPressGesture(minimumDuration: 0.5)
                    .sequenced(before: DragGesture(minimumDistance: 0))
                    .updating($isHolding) { touch, isHolding, _ in
                        if case .second(true, _) = touch { isHolding = true }
                    }
            )
            .accessibilityHidden(true)
    }

    /// A thin strip at the side of full screen. The gesture belongs to it alone: on a whole
    /// half it would take every pull at the video, also where it does nothing.
    private func edge(isVolume: Bool) -> some View {
        Color.clear
            .frame(width: width * 0.12)
            .contentShape(Rectangle())
            .onTapGesture { tap(isVolume ? .forward : .back) }
            .gesture(slide(isVolume))
            .accessibilityHidden(true)
    }

    /// In full screen: up and down on the left for brightness, on the right for volume.
    private func slide(_ isVolume: Bool) -> some Gesture {
        DragGesture(minimumDistance: 16, coordinateSpace: .global)
            .updating($isSliding) { _, isSliding, _ in isSliding = true }
            .onChanged { touch in
                guard abs(touch.translation.height) > abs(touch.translation.width), !model.isHeld else { return }
                if level == nil { levelBefore = isVolume ? Volume.now : Turning.screen.brightness }
                let value = min(max(levelBefore - touch.translation.height / 220, 0), 1)
                if isVolume { Volume.set(value) } else { Turning.screen.brightness = value }
                withAnimation(Motion.spatialFast) { level = Level(icon: isVolume ? "speaker.wave.2.fill" : "sun.max.fill", value: value) }
            }
            .onEnded { _ in withAnimation(Motion.effect) { level = nil } }
    }

    private func ring(_ jump: Jump) -> some View {
        Label("\(jump.seconds) s", systemImage: jump.isForward ? "goforward" : "gobackward")
            .font(.title2)
            .foregroundStyle(palette[.onPrimaryContainer])
            .padding(.horizontal, 18)
            .frame(height: 48)
            .paper(palette[.primaryContainer], in: Capsule(), tint: 0.3)
            .frame(maxWidth: .infinity, alignment: jump.isForward ? .trailing : .leading)
            .padding(.horizontal, 36)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
            .allowsHitTesting(false)
    }

    private var shown: some View {
        ZStack {
            LinearGradient(colors: [.black.opacity(0.55), .black.opacity(0.15), .black.opacity(0.65)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            if let problem = model.problem {
                VStack(spacing: 14) {
                    Text(said(problem)).font(.words).multilineTextAlignment(.center).lineLimit(4)
                    HStack(spacing: 10) {
                        Button("Try again") { model.retry() }.rtButton(look: .filled)
                        if let next = model.next { Button("Play the next video") { model.playNext() }.rtButton().accessibilityHint(next.title) }
                    }
                }
                .padding(.horizontal, 24)
            } else if !model.isWaiting {
                HStack(spacing: 28) {
                    round("gobackward.10", "Back 10 seconds") { model.skip(-10) }
                    PlayButton(like: like)
                    round("goforward.10", "Forward 10 seconds") { model.skip(10) }
                }
                .opacity(dragged == nil ? 1 : 0)
            }
            VStack(spacing: 0) {
                top
                Spacer()
                if model.problem == nil { Timeline(isWide: isWide, isVisible: isVisible, dragged: $dragged, touched: hideLater) }
            }
            .padding(.leading, isWide ? max(insets.leading, 16) : 6)
            .padding(.trailing, isWide ? max(insets.trailing, 16) : 6)
            .padding(.top, isWide ? max(insets.top, 14) : 2)
            .padding(.bottom, isWide ? 14 : 2)
        }
        .foregroundStyle(.white)
    }

    private var top: some View {
        HStack(spacing: 0) {
            round("chevron.down", "Make small", action: minimize)
            if isWide { Text(model.item.map(features.title) ?? "").font(.title2).lineLimit(1) }
            Spacer()
            if let item = model.item {
                // Below the video there are bigger ones, but not in full screen.
                if isWide, Account.shared.isSignedIn, Watching.shared.saves { round("bookmark", "Save") { Saving.shared.open(item) } }
                if Watching.shared.sharesOnVideo, let url = URL(string: "https://youtu.be/\(item.id)") {
                    ShareLink(item: url) { Image(systemName: "square.and.arrow.up").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44) }
                        .buttonStyle(Soft(scale: 0.82))
                        .accessibilityLabel("Share")
                }
            }
            if PiP.isSupported, pip.hasButton { round("pip.enter", "PiP") { pip.open() } }
            Button {
                Smooth.shared.keep()
                withAnimation(Motion.spatial) { model.hasPanel = true }
            } label: {
                Image(systemName: "gearshape.fill").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44)
            }
            .buttonStyle(Soft(scale: 0.82))
            .accessibilityLabel("Playback settings")
        }
    }

    private func round(_ icon: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            hideLater()
        } label: {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44)
        }
        .buttonStyle(Soft(scale: 0.82))
        .accessibilityLabel(said(name))
    }

    private func hideLater() {
        hiding?.cancel()
        guard isShown, dragged == nil, model.isPlaying, !UIAccessibility.isVoiceOverRunning else { return }
        hiding = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { withAnimation(Motion.effect) { isShown = false } }
        }
    }
}

/// The phone's volume. iOS only lets its own slider change it, so there is one
/// that nobody sees.
@MainActor
private enum Volume {
    private static let view = MPVolumeView(frame: CGRect(x: -2000, y: -2000, width: 1, height: 1))

    static var now: Double { Double(AVAudioSession.sharedInstance().outputVolume) }

    static func set(_ value: Double) {
        if view.superview == nil {
            (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.addSubview(view)
        }
        view.subviews.compactMap { $0 as? UISlider }.first?.value = Float(value)
    }
}

/// The next video, with a moment to say no.
private struct UpNext: View {
    var item: Item
    @State private var isFull = false
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 12) {
            Text("Next: \(Features.shared.title(of: item))").font(.title2).lineLimit(2).multilineTextAlignment(.center)
            Capsule().fill(.white.opacity(0.25)).frame(width: 180, height: 4)
                .overlay(alignment: .leading) { Capsule().fill(palette[.primary]).frame(width: isFull ? 180 : 0) }
            HStack(spacing: 10) {
                Button("Stay here") { PlayerModel.shared.stayHere() }.rtButton()
                Button("Play now") { PlayerModel.shared.playNext() }.rtButton(look: .filled)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.75))
        .transition(.opacity)
        .onAppear { withAnimation(.linear(duration: 5)) { isFull = true } }
    }
}

/// Round while it waits to be pressed, squarer while the video plays.
private struct PlayButton: View {
    var like: () -> Void
    @State private var model = PlayerModel.shared
    @State private var tapped: Date?

    var body: some View {
        Button {
            // It is in the middle of the video, too. The second tap also undoes the first.
            let isSecond = tapped.map { -$0.timeIntervalSinceNow < 0.3 } ?? false
            tapped = isSecond || model.hasEnded ? nil : Date()
            model.toggle()
            if isSecond, Watching.shared.likesByTap { like() }
        } label: {
            Image(systemName: model.hasEnded ? "arrow.counterclockwise" : model.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 28, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(Shape(isPlaying: model.isPlaying && !model.hasEnded))
        .sensoryFeedback(.impact(weight: .light), trigger: model.isPlaying)
        .accessibilityLabel(model.isPlaying ? "Pause" : "Play")
    }

    private struct Shape: ButtonStyle {
        var isPlaying: Bool
        @Environment(\.palette) private var palette

        func makeBody(configuration: Configuration) -> some View {
            let radius: CGFloat = configuration.isPressed ? 14 : isPlaying ? 22 : 36
            configuration.label
                .foregroundStyle(palette[.onPrimaryContainer])
                .frame(width: configuration.isPressed ? 84 : 72, height: 72)
                .paper(palette[.primaryContainer], in: RoundedRectangle(cornerRadius: radius, style: .continuous), tint: 0.3, presses: true)
                .animation(Motion.spatialFast, value: configuration.isPressed)
                .animation(Motion.spatial, value: isPlaying)
        }
    }
}

// MARK: The page

private struct WatchPage: View {
    /// On a large screen what comes next has a place of its own.
    enum Part { case all, about, next }

    var part = Part.all
    @State private var model = PlayerModel.shared
    @State private var features = Features.shared
    @State private var isUnfolded = false
    @AppStorage("hidesShorts") private var hidesShorts = false
    @Environment(\.palette) private var palette

    private var isSecret: Bool { features.isSecret(model.item) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if part != .next {
                    Text(isSecret ? said("Title hidden, no spoilers") : model.page?.title ?? model.item?.title ?? "")
                        .font(.title1)
                        .foregroundStyle(palette[.onSurface])
                        .padding(.top, 16)
                        .accessibilityAddTraits(.isHeader)
                    if let channel = model.item?.channel { ChannelLine(channel: channel, subscribers: model.page?.subscribers) }
                    Actions()
                    if isSecret {
                        Button { if let item = model.item { withAnimation(Motion.spatial) { features.reveal(item) }
                            model.updateLockScreen()
                        } } label: {
                            Label("Show title, length and comments", systemImage: "eye")
                        }
                        .rtButton()
                    } else {
                        if features.isOn(.recap), model.resumed != nil, !model.captions.isEmpty, Recap.isPossible { RecapCard() }
                        about
                        if let video = model.item?.id, let token = model.page?.comments { CommentsCard(video: video, token: token) }
                        if features.isOn(.find), !model.captions.isEmpty { TalkCard() }
                    }
                }
                if part != .about {
                    Coming(isSecret: isSecret)
                    if let page = model.page {
                        ForEach(page.next.blocks.flatMap(\.items).filter { !features.hides($0) && !(hidesShorts && $0.kind == .short) }) { item in SmallCard(item: item) }
                    } else if let problem = model.pageProblem {
                        Text(said(problem)).font(.words).foregroundStyle(palette[.onSurfaceVariant])
                        Button("Try again") { model.retryPage() }.rtButton()
                    } else {
                        Loader().frame(maxWidth: .infinity).padding(24)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .id(model.item?.id)
        .onChange(of: model.item?.id) { isUnfolded = false }
    }

    private var about: some View {
        Button { withAnimation(Motion.spatial) { isUnfolded.toggle() } } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text([model.page?.views ?? model.item?.views, model.page?.date ?? model.item?.age].compactMap { $0 }.joined(separator: " · "))
                    .font(.label)
                    .foregroundStyle(palette[.onSurface])
                if let words = model.page?.description {
                    Text(words)
                        .font(.words)
                        .foregroundStyle(palette[.onSurfaceVariant])
                        .lineLimit(isUnfolded ? nil : 2)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(palette[.surfaceContainer], in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(Soft(scale: 0.985))
    }
}

/// Chapters to jump to, and what waits in the queue.
private struct Coming: View {
    var isSecret: Bool
    @State private var model = PlayerModel.shared
    @Environment(\.palette) private var palette

    var body: some View {
        if !isSecret, let chapters = model.page?.chapters, !chapters.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(chapters, id: \.self) { chapter in
                        Chip(words: chapter.title, isOn: chapter == model.chapter) { model.seek(to: chapter.start) }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        if !model.queue.isEmpty {
            HStack {
                Text(model.endsWithQueue ? "Your mix" : "Queue").font(.title1).foregroundStyle(palette[.onSurface])
                Spacer()
                Button("Empty") { withAnimation(Motion.spatial) { model.queue = [] } }.rtButton(height: 36)
            }
            ForEach(model.queue) { item in
                HStack(spacing: 4) {
                    SmallCard(item: item)
                    Button { withAnimation(Motion.spatial) { model.queue.removeAll { $0.id == item.id } } } label: { Image(systemName: "xmark") }
                        .rtButton(look: .plain, icon: true)
                        .accessibilityLabel("Remove from queue")
                }
            }
            Divider()
        }
    }
}

private struct ChannelLine: View {
    var channel: Channel
    var subscribers: String?
    @State private var account = Account.shared
    @State private var model = PlayerModel.shared
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 12) {
            Button {
                PlayerModel.shared.isOpen = false
                Router.shared.show(.channel(channel))
            } label: {
                HStack(spacing: 12) {
                    Avatar(channel: channel)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(channel.name).font(.title2).foregroundStyle(palette[.onSurface])
                        if let subscribers { Text(subscribers).font(.small).foregroundStyle(palette[.onSurfaceVariant]) }
                    }
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(Soft())
            .disabled(channel.id == nil)
            if channel.id != nil, account.isSignedIn {
                let isSubscribed = model.standing?.subscribed ?? false
                Button(isSubscribed ? "Subscribed" : "Subscribe") { model.subscribe(!isSubscribed) }
                    .rtButton(look: isSubscribed ? .tonal : .filled)
                    // Better nothing for a moment than something wrong
                    .opacity(model.standing?.subscribed == nil ? 0 : 1)
                    .disabled(model.standing?.subscribed == nil)
                    .sensoryFeedback(.success, trigger: isSubscribed)
            }
        }
    }
}

private struct Actions: View {
    @State private var model = PlayerModel.shared
    @State private var account = Account.shared

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if account.isSignedIn {
                    opinionButton("like", "hand.thumbsup", model.page?.likes ?? "Like")
                    opinionButton("dislike", "hand.thumbsdown", model.votes?.dislikes)
                } else {
                    if let likes = model.page?.likes { Label(likes, systemImage: "hand.thumbsup").font(.label).padding(.horizontal, 6) }
                    if let votes = model.votes { Label(votes.dislikes, systemImage: "hand.thumbsdown").font(.label).padding(.horizontal, 6) }
                }
                if let id = model.item?.id, let url = URL(string: "https://youtu.be/\(id)") {
                    // The address of the video and nothing else: no code that tells who shared it.
                    ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
                        .rtButton()
                }
                if account.isSignedIn, Watching.shared.saves, let item = model.item {
                    Button { Saving.shared.open(item) } label: { Label("Save", systemImage: "bookmark") }.rtButton()
                }
            }
            .glassGroup(8)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private func opinionButton(_ name: String, _ icon: String, _ words: String?) -> some View {
        let isOn = model.standing?.opinion == name
        return Button {
            model.think(isOn ? "none" : name)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isOn ? icon + ".fill" : icon).symbolEffect(.bounce, value: isOn)
                if let words { Text(said(words)) }
            }
        }
        .rtButton(isOn: isOn)
        .sensoryFeedback(.impact, trigger: isOn)
        .accessibilityLabel(said(name.capitalized))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
