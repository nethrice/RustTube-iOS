// What can be changed while a video plays: every row shows what is chosen, and every choice
// says what it means. In full screen it lies at the right, otherwise it comes from below.

import SwiftUI

/// From below. The sheet takes its color in here, where it is light or dark like the rest of
/// the app. Over the video everything is dark.
struct PlaybackSheet: View {
    var close: () -> Void
    @Environment(\.palette) private var palette

    var body: some View { PlaybackPanel(close: close).padding(.top, 10).sheetPaper(palette[.surface]) }
}

struct PlaybackPanel: View {
    var close: () -> Void
    @State private var model = PlayerModel.shared
    @State private var features = Features.shared
    @State private var page: Topic?
    @Namespace private var chosen
    @Environment(\.palette) private var palette

    enum Topic: String { case quality = "Quality", speed = "Speed", language = "Language", captions = "Captions", second = "Second captions", sleep = "Sleep timer" }

    /// One line in a list to choose from.
    private struct Choice: Identifiable {
        var id: String
        var name: String
        var words: String?
        var tag: String?
        var isOn: Bool
        var choose: () -> Void
    }

    var body: some View {
        VStack(spacing: 0) {
            head
            ScrollView {
                // What is on the screen and the time left change by themselves.
                TimelineView(.periodic(from: .now, by: 2)) { _ in
                    ZStack(alignment: .top) {
                        if let page {
                            list(page).transition(.move(edge: .trailing).combined(with: .opacity))
                        } else {
                            overview.transition(.move(edge: .leading).combined(with: .opacity))
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 18)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .clipped()
    }

    private var head: some View {
        HStack(spacing: 10) {
            if let page {
                Button { go(page == .second ? .captions : nil) } label: { Image(systemName: "chevron.left") }
                    .rtButton(height: 40, icon: true)
                    .accessibilityLabel("Back")
                    .transition(.scale.combined(with: .opacity))
            }
            Text(said(page?.rawValue ?? "Playback"))
                .font(.title1)
                .foregroundStyle(palette[.onSurface])
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: close) { Image(systemName: "xmark") }.rtButton(height: 40, icon: true).accessibilityLabel("Close")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    private func go(_ new: Topic?) {
        Smooth.shared.keep()
        withAnimation(Motion.spatial) { page = new }
    }

    // MARK: Everything at a glance

    private var overview: some View {
        VStack(spacing: 12) {
            Rows(title: nil) {
                if !model.heights.isEmpty { row(.quality, "slider.horizontal.3", quality) }
                row(.speed, "speedometer", Speeds.name(model.speed))
                if model.voices.count > 1 { row(.language, "waveform", model.voice.map(name) ?? said("Original")) }
                if !model.captions.isEmpty { row(.captions, "captions.bubble", model.caption?.name ?? said("Off")) }
                row(.sleep, "moon.zzz", sleep)
            }
            Rows(title: nil) {
                if !model.captions.isEmpty { toggle("Skip silence", "Plays faster while nobody talks.", "hare", $features.skipsSilence) }
                toggle("Loop", "Starts again at the end.", "repeat", $model.loops)
            }
        }
    }

    private func row(_ topic: Topic, _ icon: String, _ value: String) -> some View {
        Button { go(topic) } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 17, weight: .medium)).foregroundStyle(palette[.primary]).frame(width: 26)
                Text(said(topic.rawValue)).font(.title2).foregroundStyle(palette[.onSurface]).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 8)
                Text(value).font(.label).foregroundStyle(palette[.primary]).lineLimit(1).contentTransition(.numericText())
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(palette[.outline])
            }
            .row(palette)
        }
        .buttonStyle(Soft(scale: 0.985))
        .accessibilityElement(children: .combine)
    }

    private func toggle(_ name: String, _ words: String, _ icon: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 17, weight: .medium)).foregroundStyle(palette[.primary]).frame(width: 26)
                Explained(name: name, words: words)
            }
        }
        .rtSwitch()
        .row(palette)
    }

    private var quality: String {
        if let limit = model.limit { return "\(limit)p" }
        return model.shownHeight.map { said("Automatic") + " · \($0)p" } ?? said("Automatic")
    }

    private var sleep: String {
        guard let end = model.sleepsAt else { return said(model.sleep.name) }
        return String(localized: "\(max(Int((end.timeIntervalSinceNow / 60).rounded(.up)), 1)) min left")
    }

    private func name(_ voice: Voice) -> String { voice.name.isEmpty ? languageName(voice.language) : voice.name }

    // MARK: One topic

    private func list(_ topic: Topic) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            let all = choices(topic)
            Rows(title: nil) { ForEach(Array(all.enumerated()), id: \.element.id) { place, choice in line(choice).rises(place) } }
                .animation(Motion.spatial, value: all.first { $0.isOn }?.id)
            if topic == .captions, model.caption != nil {
                Rows(title: nil) { row(.second, "text.bubble", features.second.isEmpty ? said("Off") : languageName(features.second)) }
            }
            if topic == .speed {
                Text("Above 2× the sound stays whole, but Apple's player only shows a few pictures a second.")
                    .font(.small).foregroundStyle(palette[.onSurfaceVariant]).padding(.horizontal, 16)
            }
        }
    }

    private func line(_ choice: Choice) -> some View {
        Button {
            choice.choose()
            // Back to where the new value can be seen.
            Task {
                try? await Task.sleep(for: .seconds(0.32))
                go(page == .second ? .captions : nil)
            }
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(choice.name).font(.title2).foregroundStyle(palette[choice.isOn ? .primary : .onSurface]).lineLimit(1)
                        if let tag = choice.tag {
                            Text(tag)
                                .font(.google(11, .bold, like: .caption2))
                                .foregroundStyle(palette[.onPrimaryContainer])
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(palette[.primaryContainer], in: Capsule())
                        }
                    }
                    if let words = choice.words { Text(words).font(.small).foregroundStyle(palette[.onSurfaceVariant]) }
                }
                Spacer(minLength: 8)
                Image(systemName: choice.isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(palette[choice.isOn ? .primary : .outlineVariant])
                    .contentTransition(.symbolEffect(.replace))
            }
            .row(palette)
            .overlay {
                // Slides to what is chosen.
                if choice.isOn {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette[.primary].opacity(0.16)).padding(4)
                        .matchedGeometryEffect(id: "chosen", in: chosen)
                        .allowsHitTesting(false)
                }
            }
        }
        .buttonStyle(Soft(scale: 0.97))
        .sensoryFeedback(.selection, trigger: choice.isOn)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(choice.isOn ? .isSelected : [])
    }

    private func choices(_ topic: Topic) -> [Choice] {
        switch topic {
        case .quality:
            let now = model.shownHeight.map { String(localized: "Fits your internet, \(String($0))p right now") } ?? said("Fits your internet")
            return [Choice(id: "0", name: said("Automatic"), words: now, isOn: model.limit == nil) { model.choose(Int?.none) }]
                + model.heights.map { height in
                    let cost = model.cost(of: height)
                    let words = cost.map { cost in
                        let data = String(localized: "About \(cost.megabytes) MB a minute")
                        return cost.fps > 30 ? data + " · \(cost.fps) fps" : data
                    }
                    return Choice(id: "\(height)", name: "\(height)p", words: words, tag: Self.tag(height), isOn: model.limit == height) { model.choose(Int?.some(height)) }
                }
        case .speed:
            return Speeds.all.map { speed in
                Choice(id: "\(speed)", name: Speeds.name(speed), words: time(at: speed), isOn: model.speed == speed) { model.choose(speed: speed) }
            }
        case .language:
            return model.voices.enumerated().map { place, voice in
                Choice(id: "\(place) \(voice.id)", name: name(voice), words: place == 0 ? said("Original") : nil, isOn: model.voice == voice) { model.choose(voice) }
            }
        case .captions:
            return [Choice(id: "off", name: said("Off"), isOn: model.caption == nil) { model.choose(Caption?.none) }]
                + model.captionChoices.enumerated().map { place, caption in
                    Choice(
                        id: "\(place) \(caption.language)", name: caption.name, words: caption.automatic ? said("Made by YouTube, with mistakes") : nil,
                        isOn: model.caption == caption
                    ) { model.choose(caption) }
                }
        case .second:
            return [Choice(id: "off", name: said("Off"), isOn: features.second.isEmpty) { features.second = "" }]
                + Watching.languages.map { code in
                    Choice(id: code, name: languageName(code), isOn: features.second == code) { features.second = code }
                }
        case .sleep:
            return Sleep.all.map { sleep in
                var words: String?
                if case .minutes(let minutes) = sleep {
                    let end = model.sleep == sleep ? model.sleepsAt ?? .now : Date().addingTimeInterval(Double(minutes) * 60)
                    words = String(localized: "Stops at \(end.formatted(date: .omitted, time: .shortened))")
                }
                return Choice(id: "\(sleep)", name: said(sleep.name), words: words, isOn: model.sleep == sleep) { model.set(sleep) }
            }
        }
    }

    /// What people call it
    private static func tag(_ height: Int) -> String? {
        switch height {
        case 4320...: "8K"
        case 2160...: "4K"
        case 1440...: "2K"
        case 1080...: "Full HD"
        case 720...: "HD"
        default: nil
        }
    }

    /// How long the rest takes at that speed.
    private func time(at speed: Float) -> String? {
        guard !model.isLive, model.length > 0, !features.isSecret(model.item) else { return nil }
        let rest = Int((model.length - model.seconds) / Double(speed))
        let (hours, minutes, seconds) = (rest / 3600, rest / 60 % 60, rest % 60)
        let clock = hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, seconds) : String(format: "%d:%02d", minutes, seconds)
        return String(localized: "\(clock) left")
    }
}
