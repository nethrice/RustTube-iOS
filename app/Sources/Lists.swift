// Video cards and the lists they are in.

import SwiftUI

/// Opens whatever a card stands for.
@MainActor
private func open(_ item: Item) {
    // Below a large video the page would open behind it.
    if item.kind != .video { PlayerModel.shared.isOpen = false }
    switch item.kind {
    case .video: PlayerModel.shared.open(item)
    case .short:
        ShortsModel.shared.begin(with: item)
        Router.shared.show(.shorts)
    case .playlist: Router.shared.show(.playlist(item))
    case .channel: Router.shared.show(.channel(item.channel ?? Channel(name: item.title, id: item.id, avatar: item.thumbnail, verified: false)))
    }
}

/// Asks YouTube as soon as a finger comes down.
@MainActor
private func prepare(_ item: Item) {
    guard item.kind == .video || item.kind == .short else { return }
    Task { await YouTube.shared.prepare(item.id) }
}

private struct Length: View {
    var item: Item
    @Environment(\.palette) private var palette

    var body: some View {
        if let words = item.live ? "Live" : item.length, item.live || !Features.shared.isSecret(item) {
            Text(said(words))
                .font(.google(12, .semibold, like: .caption).monospacedDigit())
                .foregroundStyle(item.live ? palette[.onPrimary] : .white)
                .padding(.horizontal, 7)
                .frame(height: 22)
                .background(item.live ? palette[.primary] : .black.opacity(0.72), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .padding(8)
        }
    }
}

/// A video over the whole width.
struct LargeCard: View {
    var item: Item
    var width: CGFloat
    @Environment(\.palette) private var palette

    var body: some View {
        Button { open(item) } label: {
            VStack(alignment: .leading, spacing: 12) {
                Picture(address: item.thumbnail, width: width)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .hidden(from: item)
                    .overlay(alignment: .bottomTrailing) { Length(item: item) }
                    .overlay(alignment: .bottom) { if !Features.shared.isSecret(item) { Progress(video: item.id) } }
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                HStack(alignment: .top, spacing: 12) {
                    Avatar(channel: item.channel)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(Features.shared.title(of: item)).font(.title2).foregroundStyle(palette[.onSurface]).lineLimit(2)
                        Text([item.channel?.name, item.details].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.small)
                            .foregroundStyle(palette[.onSurfaceVariant])
                            .lineLimit(2)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 4)
            }
        }
        .buttonStyle(Soft(touched: { prepare(item) }))
        .modifier(ToQueue(item: item))
        .accessibilityElement(children: .combine)
    }
}

/// A video with its picture on the left.
struct SmallCard: View {
    var item: Item
    @Environment(\.palette) private var palette

    var body: some View {
        Button { open(item) } label: {
            HStack(alignment: .top, spacing: 12) {
                if item.kind == .channel {
                    Avatar(channel: item.channel, size: 64).padding(.horizontal, 8)
                } else {
                    Picture(address: item.thumbnail, width: 156)
                        .frame(width: 156, height: 88)
                        .hidden(from: item)
                        .overlay(alignment: .bottomTrailing) { Length(item: item) }
                        .overlay(alignment: .bottom) { if !Features.shared.isSecret(item) { Progress(video: item.id) } }
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(Features.shared.title(of: item)).font(.google(15, .semibold)).foregroundStyle(palette[.onSurface]).lineLimit(2)
                    if item.kind != .channel, let name = item.channel?.name {
                        Text(name).font(.small).foregroundStyle(palette[.onSurfaceVariant]).lineLimit(1)
                    }
                    if !item.details.isEmpty {
                        Text(item.details).font(.small).foregroundStyle(palette[.onSurfaceVariant]).lineLimit(1)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: item.kind == .channel ? 64 : 0)
            }
        }
        .buttonStyle(Soft(touched: { prepare(item) }))
        .modifier(ToQueue(item: item))
        .accessibilityElement(children: .combine)
    }
}

/// A Short in a row to swipe through.
private struct ShortCard: View {
    var item: Item
    @Environment(\.palette) private var palette

    var body: some View {
        Button { open(item) } label: {
            // The longer side counts, and Shorts are tall.
            Picture(address: item.thumbnail, width: 270)
                .frame(width: 150, height: 252)
                .hidden(from: item)
                .overlay {
                    LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Features.shared.title(of: item)).font(.google(14, .semibold)).lineLimit(2)
                        if let views = item.views { Text(views).font(.google(12, like: .caption)).opacity(0.85) }
                    }
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .padding(12)
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(Soft(touched: { prepare(item) }))
        .modifier(ToQueue(item: item))
        .accessibilityElement(children: .combine)
    }
}

/// How far a video was watched.
private struct Progress: View {
    var video: String
    @State private var places = Places.shared
    @Environment(\.palette) private var palette

    var body: some View {
        if let share = places.share(of: video), share > 0 {
            let isDone = share >= 0.95
            GeometryReader { area in
                Rectangle().fill(.black.opacity(0.45))
                    .overlay(alignment: .leading) {
                        Rectangle().fill(palette[.primary]).frame(width: area.size.width * (isDone ? 1 : share))
                    }
            }
            .frame(height: 5)
            .accessibilityElement()
            .accessibilityLabel(isDone ? "Watched" : "\(Int(share * 100)) percent watched")
        }
    }
}

/// Videos to go on with.
struct Unfinished: View {
    @State private var places = Places.shared
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 92
    @Environment(\.palette) private var palette

    var body: some View {
        let items = places.unfinished
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Continue watching")
                    .font(.title1)
                    .foregroundStyle(palette[.onSurface])
                    .padding(.horizontal, 20)
                    .accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 10) {
                        ForEach(items) { item in SmallCard(item: item).frame(width: 320) }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
                .frame(height: height)
            }
        }
    }
}

private struct ToQueue: ViewModifier {
    var item: Item

    func body(content: Content) -> some View {
        if item.kind == .video || item.kind == .short {
            content.contextMenu {
                Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") { PlayerModel.shared.add(item, first: true) }
                Button("Add to queue", systemImage: "text.badge.plus") { PlayerModel.shared.add(item, first: false) }
                if Account.shared.isSignedIn, Watching.shared.saves {
                    Button("Save to Watch later", systemImage: "clock") { Saving.shared.later(item) }
                    Button("Save to playlist", systemImage: "bookmark") { Saving.shared.open(item) }
                }
                if let url = URL(string: "https://youtu.be/\(item.id)") { ShareLink(item: url) }
                if let channel = item.channel, Features.shared.isOn(.spoilers) {
                    let isSecret = Features.shared.isSecret(channel)
                    Button(isSecret ? "Show titles of \(channel.name)" : "No spoilers from \(channel.name)", systemImage: isSecret ? "eye" : "eye.slash") {
                        withAnimation(Motion.spatial) { Features.shared.setSecret(channel, !isSecret) }
                    }
                }
            }
        } else {
            content
        }
    }
}

/// A list that loads more by itself, with room for something on top.
struct FeedList<Top: View>: View {
    var feed: Feed
    var isLoading: Bool
    var problem: String?
    /// Leaves out videos with the words someone hides.
    var filters = false
    /// The next part didn't come.
    var hasStopped = false
    var retry: () -> Void
    var more: () -> Void
    @ViewBuilder var top: Top
    @Environment(\.palette) private var palette
    @Environment(\.bottomRoom) private var bottomRoom
    @AppStorage("hidesShorts") private var hidesShorts = false

    /// With more than one beside each other a list can end in the middle of a row. The next
    /// list helps out, or there would be a hole above the Shorts.
    private func filled(_ blocks: [Block], _ count: Int) -> [Block] {
        guard count > 1 else { return blocks }
        var all = blocks
        for place in all.indices where all[place].layout == .list {
            while all[place].items.count % count != 0,
                  let next = all.indices.first(where: { $0 > place && all[$0].layout == .list && all[$0].title == nil && !all[$0].items.isEmpty }) {
                all[place].items.append(all[next].items.removeFirst())
            }
        }
        return all.filter { !$0.items.isEmpty }
    }

    var body: some View {
        GeometryReader { area in
            // One on a phone, two on an unfolded one, more on an iPad.
            let count = area.size.width > 600 ? max(Int((area.size.width - 12) / 340), 2) : 1
            let columns = Array(repeating: GridItem(.flexible(), spacing: 20, alignment: .top), count: count)
            let width = (area.size.width - 32 - CGFloat(count - 1) * 20) / CGFloat(count)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    top
                    // There is still something to see, but it is not new.
                    if let problem, !feed.isEmpty {
                        Text(said(problem)).font(.small).foregroundStyle(palette[.onSurfaceVariant]).padding(.horizontal, 20)
                    }
                    ForEach(filled(blocks, count), id: \.items.first?.id) { block in
                        if block.layout == .list {
                            LazyVGrid(columns: columns, spacing: 24) {
                                ForEach(Array(block.items.enumerated()), id: \.element.id) { place, item in
                                    Group {
                                        if item.kind == .channel { SmallCard(item: item) } else { LargeCard(item: item, width: width) }
                                    }
                                    .rises(place)
                                    .onAppear { if item.id == last { more() } }
                                }
                            }
                            .padding(.horizontal, 16)
                        } else {
                            shelf(block)
                        }
                    }
                    if feed.isEmpty, isLoading || problem != nil {
                        Waiting(problem: problem, retry: retry)
                    } else if feed.more != nil, !feed.isEmpty {
                        if hasStopped {
                            Button("Load more", action: more).rtButton().frame(maxWidth: .infinity).padding(.vertical, 8)
                        } else {
                            // Asks by itself, too: a part can have nothing in it that is shown.
                            Loader(size: 36).frame(maxWidth: .infinity).padding(.vertical, 8).id(feed.more).onAppear(perform: more)
                        }
                    } else if !feed.isEmpty, blocks.isEmpty {
                        let onlyShorts = hidesShorts && feed.blocks.flatMap(\.items).allSatisfy { $0.kind == .short }
                        Text(onlyShorts ? "There are only Shorts here, and they are hidden." : "Nothing here.")
                            .font(.words).foregroundStyle(palette[.onSurfaceVariant])
                            .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(40)
                    }
                }
                .padding(.bottom, bottomRoom + 16)
            }
            .scrollDismissesKeyboard(.immediately)
            .movesDock()
        }
        .background { Ground().ignoresSafeArea() }
    }

    private var blocks: [Block] {
        let features = Features.shared
        guard hidesShorts || filters && !features.words.isEmpty else { return feed.blocks }
        return feed.blocks.compactMap { block in
            var block = block
            block.items.removeAll { hidesShorts && $0.kind == .short || filters && features.hides($0) }
            return block.items.isEmpty ? nil : block
        }
    }

    /// Reaching the third from last card loads the next part, so the end never comes.
    private var last: String? {
        let items = blocks.last { $0.layout == .list }?.items ?? []
        return items.dropLast(min(2, max(items.count - 1, 0))).last?.id
    }

    private func shelf(_ block: Block) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title = block.title ?? (block.items.first?.kind == .short ? "Shorts" : nil) {
                Text(said(title)).font(.title1).foregroundStyle(palette[.onSurface]).padding(.horizontal, 20)
                    .accessibilityAddTraits(.isHeader)
            }
            ScrollView(.horizontal) {
                LazyHStack(spacing: 10) {
                    ForEach(block.items) { item in
                        if item.kind == .short { ShortCard(item: item) } else { SmallCard(item: item).frame(width: 320) }
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 16)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }
    }
}

extension View {
    /// For the scrolling of a whole page: the dock goes away on the way down, and a tap on
    /// the tab goes to the top.
    func movesDock() -> some View { modifier(MovesDock()) }
}

private struct MovesDock: ViewModifier {
    @State private var position = ScrollPosition(idType: String.self)
    @State private var router = Router.shared
    @State private var spot = Spot()
    /// On the way to the top.
    @State private var going: Task<Void, Never>?
    /// Far enough down that a button helps.
    @State private var isFar = false
    @State private var isRefreshing = false
    @AppStorage("tapsRefresh") private var tapsRefresh = true
    @AppStorage("hasTopButton") private var hasTopButton = true
    @Environment(\.tab) private var tab
    @Environment(\.refresh) private var refresh
    @Environment(\.bottomRoom) private var bottomRoom
    @Environment(\.palette) private var palette
    @Environment(\.isNative) private var isNative

    private struct Place: Equatable {
        var now: Double
        var end: Double
    }

    /// Not watched by anybody: it changes with every picture while scrolling.
    private final class Spot {
        var now = 0.0
        var arrived = Date.distantPast
    }

    private static let far = 2400.0

    func body(content: Content) -> some View {
        content
        .scrollPosition($position)
        .onChange(of: tab.flatMap { router.tops[$0] }) { tapped() }
        // A finger always wins.
        .onScrollPhaseChange { _, phase in if phase == .interacting { stop() } }
        .onScrollGeometryChange(for: Place.self) { area in
            Place(
                now: area.contentOffset.y + area.contentInsets.top,
                end: area.contentSize.height + area.contentInsets.top + area.contentInsets.bottom - area.containerSize.height
            )
        } action: { old, new in
            spot.now = new.now
            let isFar = new.now > Self.far
            if isFar != self.isFar { withAnimation(Motion.spatial) { self.isFar = isFar } }
            // A list that grows is no scrolling, but another one can start at the top again.
            if new.now < 40 { router.showDock() } else if old.end == new.end { Router.shared.scrolled(from: old.now, to: new.now, end: new.end) }
        }
        .overlay(alignment: .top) {
            if isRefreshing {
                Loader(size: 30)
                    .padding(9)
                    .background(palette[.surfaceHighest], in: Circle())
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.6)))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            // It comes and goes with the dock, so it is never in the way while reading on.
            if !isNative, hasTopButton, !router.isDockHidden, isFar {
                topButton(bottom: bottomRoom + 4)
            }
        }
        // The native look has the system's tab bar at the bottom, so the button goes above that.
        .safeAreaInset(edge: .bottom, alignment: .trailing) {
            if isNative, hasTopButton, !router.isDockHidden, isFar {
                topButton(bottom: 4)
            }
        }
    }

    private func topButton(bottom: CGFloat) -> some View {
        Button(action: toTop) { Image(systemName: "arrow.up") }
            .rtButton(look: .filled, height: 48, icon: true)
            .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
            .accessibilityLabel("To the top")
            .padding(.trailing, 16)
            .padding(.bottom, bottom)
            .transition(.scale(scale: 0.4).combined(with: .opacity))
    }

    /// The tab that is open already was tapped once more.
    private func tapped() {
        // The second of two quick taps wants the same as the first.
        guard going == nil else { return }
        guard spot.now < 40 else { return toTop() }
        guard tapsRefresh, let refresh, !isRefreshing, -spot.arrived.timeIntervalSinceNow > 0.8, -router.opened.timeIntervalSinceNow > 0.8 else { return }
        Smooth.shared.keep()
        withAnimation(Motion.spatial) { isRefreshing = true }
        Task {
            await refresh()
            withAnimation(Motion.spatial) { isRefreshing = false }
        }
    }

    /// A long list only guesses how high the cards above are, so a long way often ended in the
    /// middle. It jumps close to the top first, and looks afterwards if it has arrived.
    private func toTop() {
        guard going == nil else { return }
        Smooth.shared.keep()
        let from = spot.now
        going = Task {
            if from > Self.far {
                position.scrollTo(y: 900)
                try? await Task.sleep(for: .milliseconds(40))
            }
            for step in 0..<3 where !Task.isCancelled && (step == 0 || spot.now > 1) {
                withAnimation(Motion.isOff ? nil : .easeOut(duration: 0.35)) {
                    // The same wish twice counts as none.
                    if step % 2 == 0 { position.scrollTo(edge: .top) } else { position.scrollTo(y: 0) }
                }
                try? await Task.sleep(for: .milliseconds(400))
            }
            guard !Task.isCancelled else { return }
            if spot.now > 1 { position.scrollTo(y: 0) }
            spot.arrived = Date()
            going = nil
        }
    }

    private func stop() {
        going?.cancel()
        going = nil
    }
}

extension EnvironmentValues {
    /// What the bar and the small player cover at the bottom.
    @Entry var bottomRoom: CGFloat = 0
    /// The tab a page is in.
    @Entry var tab: Router.Tab?
    /// How high the page below the video is, or nothing where there is no such place.
    @Entry var roomBelow: CGFloat = 0
    /// Where a folder of the settings grows out of its tile.
    @Entry var folders: Namespace.ID?
}
