// "I have 20 minutes": a mix from recommendations and subscriptions that fits the time.

import RustTubeCore
import SwiftUI

@MainActor @Observable
final class TimeModel {
    var minutes = UserDefaults.standard.object(forKey: "mixMinutes") as? Int ?? 20 {
        didSet {
            UserDefaults.standard.set(minutes, forKey: "mixMinutes")
            turn = 0
            mix()
        }
    }
    private(set) var items: [Item] = []
    private(set) var isLoading = true
    @ObservationIgnored private var all: [Item] = []
    @ObservationIgnored private var turn = 0

    static let choices = [10, 15, 20, 30, 45, 60, 90]

    /// How long it really takes.
    var length: Double { items.compactMap(Self.time).reduce(0, +) }

    /// How long it takes at the speed its channel is played with.
    private static func time(_ item: Item) -> Double? {
        // One that was begun goes on where it was left.
        let left = 1 - (Watching.shared.goesOn ? Places.shared.share(of: item.id) ?? 0 : 0)
        return item.seconds.map { $0 * left / (Features.shared.habit(for: item.channel)?.speed ?? Watching.shared.usualSpeed) }
    }

    func load() async {
        let home = videos(HomeStore.shared.list.feed)
        all = home
        mix()
        var mine: [Item] = []
        if Account.shared.isSignedIn, let key = try? await Account.shared.key(), let feed = try? await YouTube.shared.mine("subscriptions", key: key) {
            mine = videos(feed)
        }
        if home.isEmpty, mine.isEmpty, let feed = try? await YouTube.shared.search(HomeStore.topics[0]) { mine = videos(feed) }
        guard !Task.isCancelled else { return }
        // In turns, so that both are in the mix.
        var seen = Set<String>()
        all = (0..<max(home.count, mine.count)).flatMap { place in
            [mine, home].compactMap { place < $0.count ? $0[place] : nil }
        }.filter { seen.insert($0.id).inserted }
        isLoading = false
        mix()
    }

    func another() {
        turn += 1
        mix()
    }

    private func videos(_ feed: Feed) -> [Item] {
        feed.blocks.flatMap(\.items).filter {
            $0.kind == .video && !$0.live && $0.seconds != nil && !Features.shared.hides($0) && Places.shared.share(of: $0.id) ?? 0 < 0.9
        }
    }

    private func mix() {
        struct Wish: Encodable {
            struct Candidate: Encodable {
                var id: String
                var seconds: Double
            }
            var minutes: Double
            var speed: Double
            var turn: Int
            var items: [Candidate]
        }
        let wish = Wish(
            minutes: Double(minutes), speed: 1, turn: turn,
            items: all.compactMap { item in Self.time(item).map { Wish.Candidate(id: item.id, seconds: $0) } }
        )
        guard let input = try? JSONEncoder().encode(wish) else { return }
        let ids: [String] = Core.value(rt_plan, input) ?? []
        withAnimation(Motion.spatial) { items = ids.compactMap { id in all.first { $0.id == id } } }
    }
}

struct TimeSheet: View {
    @State private var model = TimeModel()
    @State private var features = Features.shared
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("How much time do you have?")
                .font(.headline1)
                .foregroundStyle(palette[.onSurface])
                .padding(.horizontal, 20)
                .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(TimeModel.choices, id: \.self) { minutes in
                        Chip(words: String(localized: "\(minutes) min"), isOn: model.minutes == minutes) { model.minutes = minutes }
                    }
                }
                .glassGroup(8)
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            if model.items.isEmpty {
                Group {
                    if model.isLoading { Loader() } else {
                        Text("Nothing fits right now. Try more time.").font(.words).foregroundStyle(palette[.onSurfaceVariant])
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(verbatim: "\(model.items.count == 1 ? said("1 video") : String(localized: "\(model.items.count) videos")) · \(clock(model.length))")
                            .font(.label)
                            .foregroundStyle(palette[.primary])
                            .contentTransition(.numericText())
                        ForEach(model.items) { item in row(item) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                }
            }
            HStack(spacing: 10) {
                Button("Another mix") { model.another() }.rtButton(height: 52)
                Button {
                    dismiss()
                    PlayerModel.shared.play(mix: model.items)
                } label: {
                    Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .rtButton(look: .filled, height: 52)
            }
            .glassGroup(10)
            .disabled(model.items.isEmpty)
            .padding(.horizontal, 20)
        }
        .padding(.top, 28)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sheetPaper(palette[.surfaceContainer])
        .task { await model.load() }
    }

    private func row(_ item: Item) -> some View {
        HStack(spacing: 12) {
            Picture(address: item.thumbnail, width: 104)
                .frame(width: 104, height: 58)
                .hidden(from: item)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(features.title(of: item)).font(.google(14, .semibold)).foregroundStyle(palette[.onSurface]).lineLimit(2)
                Text([item.channel?.name, features.isSecret(item) ? nil : item.length].compactMap { $0 }.joined(separator: " · "))
                    .font(.small)
                    .foregroundStyle(palette[.onSurfaceVariant])
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Blurs a picture that could give something away.
    func hidden(from item: Item) -> some View { modifier(Blurred(item: item)) }
}

private struct Blurred: ViewModifier {
    var item: Item
    @State private var features = Features.shared

    func body(content: Content) -> some View {
        if features.isSecret(item) {
            content.blur(radius: 26, opaque: true).overlay { Image(systemName: "eye.slash").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white) }
        } else {
            content
        }
    }
}
