// Home, search, subscriptions, a channel and a playlist.

import Observation
import SwiftUI

/// Where the person is in the app.
@MainActor @Observable
final class Router {
    static let shared = Router()

    enum Tab: String, CaseIterable {
        case home, shorts, search, subscriptions, you

        var name: String { rawValue.capitalized }
        var icon: String {
            switch self {
            case .home: "house"
            case .shorts: "bolt"
            case .search: "magnifyingglass"
            case .subscriptions: "play.square.stack"
            case .you: "person.crop.circle"
            }
        }
        /// The icon while the tab is open. The magnifying glass has no filled one.
        var filled: String { self == .search ? icon : icon + ".fill" }
    }

    enum Place: Hashable {
        case channel(Channel)
        case playlist(Item)
        case history
        case channels
        case playlists
        case watching
        case lists
        case habits
        case look
        case privacy
        case about
        case updates
        case shorts
        case sponsor
        case shortsRules

        /// The folders under You. They grow out of their tile.
        static let folders: Set<Place> = [.look, .watching, .sponsor, .shortsRules, .lists, .privacy]
    }

    var tab = Router.first {
        didSet {
            showDock()
            if tab != oldValue { opened = Date() }
        }
    }
    /// When the tab was changed last.
    @ObservationIgnored private(set) var opened = Date.distantPast
    var paths: [Tab: [Place]] = [:] { didSet { showDock() } }

    // MARK: The dock

    /// Out of the way while someone scrolls down.
    private(set) var isDockHidden = false
    var hidesDock = UserDefaults.standard.object(forKey: "hidesDock") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(hidesDock, forKey: "hidesDock")
            showDock()
        }
    }
    /// Grows when someone taps the tab they are on already: its list goes to the top.
    private(set) var tops: [Tab: Int] = [:]
    /// Where the scrolling turned around last.
    @ObservationIgnored private var turn = 0.0
    @ObservationIgnored private var goesDown = false

    func showDock() { setDock(hidden: false) }

    private func setDock(hidden: Bool) {
        guard hidden != isDockHidden else { return }
        Smooth.shared.keep()
        withAnimation(Motion.spatial) { isDockHidden = hidden }
    }

    /// `end` is how far the list can be scrolled. Past both ends it only bounces.
    func scrolled(from old: Double, to new: Double, end: Double) {
        guard hidesDock, !UIAccessibility.isVoiceOverRunning else { return }
        if new < 40 { return showDock() }
        guard new < end, new != old else { return }
        if (new > old) != goesDown {
            goesDown = new > old
            turn = old
        }
        // A bit of a way first, so that a resting finger does nothing.
        if goesDown, new - turn > 36 { setDock(hidden: true) } else if !goesDown, turn - new > 24 { showDock() }
    }

    /// Shorts have a tab only for people who want one.
    var hasShorts = UserDefaults.standard.bool(forKey: "shortsTab") {
        didSet {
            UserDefaults.standard.set(hasShorts, forKey: "shortsTab")
            if !hasShorts, tab == .shorts { tab = tabs[0] }
        }
    }

    /// The ones someone doesn't want in the dock. Never "You": the way back is in there.
    private(set) var hiddenTabs = Router.savedHidden {
        didSet {
            UserDefaults.standard.set(hiddenTabs.map(\.rawValue).sorted(), forKey: "hiddenTabs")
            showDock()
        }
    }

    private static var savedHidden: Set<Tab> {
        Set((UserDefaults.standard.stringArray(forKey: "hiddenTabs") ?? []).compactMap(Tab.init)).subtracting([.you])
    }

    /// What the app opens with.
    private static var first: Tab {
        let hidden = savedHidden
        return Tab.allCases.first { !hidden.contains($0) && ($0 != .shorts || UserDefaults.standard.bool(forKey: "shortsTab")) } ?? .you
    }

    var tabs: [Tab] { Tab.allCases.filter { has($0) } }

    func has(_ tab: Tab) -> Bool { tab == .shorts ? hasShorts : !hiddenTabs.contains(tab) }

    func set(_ tab: Tab, isThere: Bool) {
        Smooth.shared.keep()
        withAnimation(Motion.spatial) {
            switch tab {
            case .you: break
            case .shorts: hasShorts = isThere
            default: if isThere { hiddenTabs.remove(tab) } else { hiddenTabs.insert(tab) }
            }
        }
    }

    func show(_ place: Place) {
        // Two quick taps on the same row
        guard paths[tab]?.last != place else { return }
        Smooth.shared.keep()
        paths[tab, default: []].append(place)
    }

    /// A second tap on a tab goes back to its start.
    func open(_ tab: Tab) {
        Smooth.shared.keep()
        guard self.tab == tab else { return self.tab = tab }
        showDock()
        if paths[tab]?.isEmpty ?? true { tops[tab, default: 0] += 1 } else {
            paths[tab] = []
            // The second of two quick taps goes to the top, and doesn't load anything yet.
            opened = Date()
        }
    }
}

// MARK: Home

struct HomeScreen: View {
    @State private var store = HomeStore.shared
    @State private var account = Account.shared
    @State private var features = Features.shared
    @State private var router = Router.shared
    @State private var hasTime = false
    /// The search of the native look when Search is not one of the tabs: it opens over the page.
    @State private var showsSearch = false
    /// The tab to go back to when that search closes.
    @State private var backTo = Router.Tab.home
    @Environment(\.scenePhase) private var phase
    @Environment(\.palette) private var palette
    @Environment(\.isNative) private var isNative

    var body: some View {
        FeedList(
            // Loading from the first moment on, so that the page is never just empty.
            feed: store.list.feed, isLoading: store.list.problem == nil, problem: store.list.problem, filters: true, hasStopped: store.list.hasStopped,
            retry: { store.load() }, more: { store.more() }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                if !isNative { bar }
                chips
                if !account.isSignedIn { SignInCard().padding(.horizontal, 16) }
                Unfinished()
            }
        }
        .refreshable {
            store.load(keeps: true)
            await store.list.wait()
        }
        .task { store.begin() }
        .pageTitle(said(Router.Tab.home.name))
        .toolbar {
            if isNative {
                ToolbarItem(placement: .topBarLeading) {
                    DancingCrab(size: 36, isSeen: router.paths[.home]?.isEmpty ?? true)
                }
                if features.isOn(.time) {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { hasTime = true } label: { Label("I have some minutes", systemImage: "clock") }
                    }
                }
                // Search is one of the tabs, unless someone took it away: then it opens over this page.
                if !router.has(.search) {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            backTo = router.tab
                            router.tab = .search
                            showsSearch = true
                        } label: { Label("Search YouTube", systemImage: "magnifyingglass") }
                    }
                }
            }
        }
        .sheet(isPresented: $hasTime) {
            TimeSheet().themed().presentationDetents([.fraction(0.7), .large]).presentationDragIndicator(.visible).presentationCornerRadius(32)
        }
        .sheet(isPresented: $showsSearch, onDismiss: { router.tab = backTo }) {
            NavigationStack { SearchScreen() }.themed().presentationDetents([.large]).presentationDragIndicator(.visible).presentationCornerRadius(32)
        }
        .onChange(of: account.isSignedIn) {
            store.open(nil)
            store.load()
            Places.shared.askYouTube()
            PlayerModel.shared.accountChanged()
            ShortsModel.shared.startAnew()
        }
        // iOS keeps an app for days, and yesterday's list is old.
        .onChange(of: phase) {
            guard phase == .active, store.asked != .distantPast else { return }
            if store.list.problem != nil || -store.asked.timeIntervalSinceNow > 3600 { store.load(keeps: true) }
        }
    }

    private var bar: some View {
        HStack(spacing: 12) {
            DancingCrab(isSeen: router.paths[.home]?.isEmpty ?? true)
            Button { Router.shared.open(.search) } label: {
                Label("Search YouTube", systemImage: "magnifyingglass")
                    .font(.words)
                    .foregroundStyle(palette[.onSurfaceVariant])
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    .paper(palette[.surfaceHigh], in: Capsule(), presses: true)
            }
            .buttonStyle(Soft())
            if features.isOn(.time) {
                Button { hasTime = true } label: { Image(systemName: "clock").font(.system(size: 18, weight: .semibold)) }
                    .rtButton(height: 50, icon: true)
                    .accessibilityLabel("I have some minutes")
            }
        }
        .glassGroup(12)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if store.hasOwn { Chip(words: said("For you"), isOn: store.topic == nil) { store.open(nil) } }
                ForEach(HomeStore.topics, id: \.self) { topic in
                    Chip(words: said(topic), isOn: store.topic == topic) { store.open(topic) }
                }
            }
            .glassGroup(8)
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: Search

struct SearchScreen: View {
    @State private var list = ListModel()
    @State private var words = ""
    @State private var asked = ""
    @State private var suggestions: [String] = []
    @AppStorage("searches") private var saved = ""
    @AppStorage("suggests") private var suggests = true
    @AppStorage("keepsSearches") private var keepsSearches = true
    @FocusState private var isTyping: Bool
    @State private var router = Router.shared
    @Environment(\.palette) private var palette
    @Environment(\.bottomRoom) private var bottomRoom
    @Environment(\.isNative) private var isNative

    /// The last searches, on this phone only.
    private var recent: [String] { saved.split(separator: "\n").map(String.init) }
    /// Suggestions stay without the keyboard, until something is searched for.
    private var proposes: Bool { isTyping || asked.isEmpty || words != asked }

    var body: some View {
        VStack(spacing: 0) {
            if !isNative { field }
            ZStack {
                // Stays there, or it would start at the top again.
                if !asked.isEmpty { results.opacity(proposes ? 0 : 1).allowsHitTesting(!proposes).accessibilityHidden(proposes) }
                if proposes { proposals }
            }
        }
        .background { Ground().ignoresSafeArea() }
        .modifier(NativeSearch(words: $words, isFocused: $isTyping) { search($0) })
        .pageTitle(said(Router.Tab.search.name))
        .onAppear { if asked.isEmpty, router.tab == .search { isTyping = true } }
        // The keyboard comes a moment after the tab. Whoever is on another one by then must not get it there.
        .onChange(of: router.tab) {
            guard router.tab == .search else { return isTyping = false }
            guard asked.isEmpty else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(80))
                if router.tab == .search { isTyping = true }
            }
        }
        .onChange(of: isTyping) { if isTyping, router.tab != .search { isTyping = false } }
        .task(id: "\(proposes) \(words)") {
            guard suggests, proposes, !words.isEmpty else {
                suggestions = []
                return
            }
            // Wait for a short pause between two letters.
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            let new = await YouTube.shared.suggestions(for: words)
            if !Task.isCancelled { withAnimation(Motion.spatialFast) { suggestions = new } }
        }
    }

    private var field: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").foregroundStyle(palette[.onSurfaceVariant])
            TextField("Search YouTube", text: $words)
                .font(.words)
                .foregroundStyle(palette[.onSurface])
                .focused($isTyping)
                .disabled(router.tab != .search)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .onSubmit { search(words) }
            if !words.isEmpty {
                Button {
                    words = ""
                    isTyping = true
                } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 36, height: 36)
                }
                .foregroundStyle(palette[.onSurfaceVariant])
                .buttonStyle(Soft(scale: 0.8))
                .accessibilityLabel("Empty the search")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .frame(height: 54)
        .paper(isTyping ? palette[.surfaceHighest] : palette[.surfaceHigh], in: Capsule())
        .overlay { Capsule().strokeBorder(palette[.primary], lineWidth: 2).opacity(isTyping ? 1 : 0) }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .animation(Motion.effect, value: isTyping)
        .animation(Motion.spatialFast, value: words.isEmpty)
    }

    private var proposals: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(words.isEmpty ? recent : suggests ? suggestions : recent.filter { $0.localizedCaseInsensitiveContains(words) }, id: \.self) { proposal in
                    Button { search(proposal) } label: {
                        HStack(spacing: 16) {
                            Image(systemName: words.isEmpty ? "clock.arrow.circlepath" : "magnifyingglass")
                                .foregroundStyle(palette[.onSurfaceVariant])
                            Text(proposal).font(.words).foregroundStyle(palette[.onSurface]).lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 24)
                        .frame(minHeight: 50)
                    }
                    .buttonStyle(Soft())
                }
                if words.isEmpty, !recent.isEmpty {
                    Button("Clear searches") { withAnimation(Motion.spatial) { saved = "" } }
                        .rtButton()
                        .padding(.top, 12)
                }
            }
            .padding(.bottom, bottomRoom)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var results: some View {
        FeedList(
            feed: list.feed, isLoading: list.isLoading, problem: list.problem, hasStopped: list.hasStopped,
            retry: { search(asked) }, more: { list.more(kind: "searchmore") }
        ) { Color.clear.frame(height: 0) }
    }

    private func search(_ query: String) {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        words = query
        asked = query
        isTyping = false
        if keepsSearches { saved = ([query] + recent.filter { $0 != query }).prefix(12).joined(separator: "\n") }
        list.load { try await YouTube.shared.search(query) }
    }
}

/// The title of a page in the bar of the native look. The other looks draw the title in the page
/// itself, so the bar stays empty there.
extension View {
    func pageTitle(_ title: String, inline: Bool = false) -> some View { modifier(PageTitle(title: title, inline: inline)) }
}

private struct PageTitle: ViewModifier {
    var title: String
    var inline: Bool
    @Environment(\.isNative) private var isNative

    func body(content: Content) -> some View {
        if isNative {
            content.navigationTitle(title).navigationBarTitleDisplayMode(inline ? .inline : .large)
        } else {
            content
        }
    }
}

/// The search of the native look: the system's own field in the bar of the page, doing the same
/// search. The other looks keep their own field.
private struct NativeSearch: ViewModifier {
    @Binding var words: String
    var isFocused: FocusState<Bool>.Binding
    var submit: (String) -> Void
    @Environment(\.isNative) private var isNative

    func body(content: Content) -> some View {
        if isNative {
            content
                .searchable(text: $words, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search YouTube")
                .searchFocused(isFocused)
                .onSubmit(of: .search) { submit(words) }
        } else {
            content
        }
    }
}

// MARK: Pages of the account

/// Subscriptions, history or the channels someone subscribed to.
struct MineScreen: View {
    var page: String
    var title: String
    @State private var list = ListModel()
    @State private var account = Account.shared
    @State private var features = Features.shared
    @State private var folder: UUID?
    /// How often it looked further for a folder without finding enough.
    @State private var looked = 0
    /// Someone wants to see only this channel.
    @State private var channel: Channel?
    @State private var single = ListModel()
    /// When YouTube was asked last.
    @State private var asked = Date.distantPast
    @Environment(\.scenePhase) private var phase
    @Environment(\.palette) private var palette
    @Environment(\.isNative) private var isNative

    private var hasChannels: Bool { page == "subscriptions" && account.isSignedIn }
    private var hasFolders: Bool { page == "subscriptions" && account.isSignedIn && features.isOn(.folders) }
    private var chosen: Features.Folder? { hasFolders ? features.folders.first { $0.id == folder } : nil }

    private var feed: Feed {
        guard let chosen else { return list.feed }
        var feed = list.feed
        feed.blocks = feed.blocks.compactMap { block in
            var block = block
            block.items.removeAll { !chosen.has($0) }
            return block.items.isEmpty ? nil : block
        }
        // Twelve parts without a single one: the rest would be the same.
        if looked >= 12 { feed.more = nil }
        return feed
    }

    /// Channels of a folder can be rare in the list, so it reads on until there are some.
    private func lookFurther() {
        guard chosen != nil, looked < 12, list.feed.more != nil, feed.blocks.flatMap(\.items).count < 8 else { return }
        looked += 1
        more()
    }

    private func more() { list.more(kind: "minemore", account: true) { [page] in page == "playlists" ? $0.playlists : $0 } }

    private var problem: String? {
        guard account.isSignedIn else { return nil }
        if let problem = list.problem { return problem }
        if chosen != nil, feed.isEmpty, list.hasStopped { return "No connection to YouTube. Check your internet and try again." }
        return chosen != nil && !list.feed.isEmpty && feed.isEmpty && (list.feed.more == nil || looked >= 12) ? "No new videos in this folder." : nil
    }

    var body: some View {
        FeedList(
            feed: channel == nil ? feed : single.feed,
            isLoading: channel == nil ? list.isLoading || chosen != nil : single.isLoading,
            problem: channel == nil ? problem : single.problem,
            filters: page == "subscriptions",
            hasStopped: channel == nil ? list.hasStopped : single.hasStopped,
            retry: { if let channel { open(channel) } else { load() } },
            more: {
                if let channel { return single.more(kind: "browsemore") { $0.named(channel) } }
                looked += 1
                more()
            }
        ) {
            VStack(alignment: .leading, spacing: 16) {
                if !isNative {
                    Text(said(title)).font(.headline1).foregroundStyle(palette[.onSurface]).accessibilityAddTraits(.isHeader)
                }
                if !account.isSignedIn { SignInCard() }
                if hasChannels { ChannelRow(chosen: $channel).padding(.horizontal, -16) }
                if let channel {
                    Button { Router.shared.show(.channel(channel)) } label: { Label("Go to \(channel.name)", systemImage: "person.crop.circle") }
                        .rtButton(height: 36)
                } else if hasFolders {
                    FolderChips(chosen: $folder).padding(.horizontal, -16)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .refreshable {
            if let channel {
                open(channel, keeps: true)
                await single.wait()
            } else {
                load(keeps: true)
                await list.wait()
            }
        }
        .onChange(of: feed.blocks.flatMap(\.items).count) { looked = 0 }
        .onChange(of: chosen) {
            looked = 0
            lookFurther()
        }
        .onChange(of: list.feed.more) { lookFurther() }
        .onChange(of: channel) { if let channel { open(channel) } else { single.clear() } }
        .onChange(of: account.isSignedIn) { channel = nil }
        .onChange(of: phase) {
            guard phase == .active, account.isSignedIn, channel == nil, asked != .distantPast else { return }
            if list.problem != nil || -asked.timeIntervalSinceNow > 3600 { load(keeps: true) }
        }
        .task(id: account.isSignedIn) { if account.isSignedIn, list.feed.isEmpty { load() } else if !account.isSignedIn { list.clear() } }
        .pageTitle(said(title))
    }

    private func load(keeps: Bool = false) {
        looked = 0
        asked = Date()
        if page == "subscriptions" { Subscribed.shared.load(again: keeps) }
        list.load(keeps: keeps) { [page] in
            let key = try await Account.shared.key()
            return page == "playlists" ? try await YouTube.shared.playlists(key: key) : try await YouTube.shared.mine(page, key: key)
        }
    }

    private func open(_ channel: Channel, keeps: Bool = false) {
        guard let id = channel.id else { return }
        single.load(keeps: keeps) { try await YouTube.shared.channel(id).named(channel) }
    }
}

/// The channels someone subscribed to. A tap shows only the videos of that one, a second
/// tap all of them again.
private struct ChannelRow: View {
    @Binding var chosen: Channel?
    @State private var subscribed = Subscribed.shared
    /// The line with the name grows with the size of the text.
    @ScaledMetric(relativeTo: .caption) private var line: CGFloat = 22
    @Environment(\.palette) private var palette

    var body: some View {
        // The task needs something to belong to, also before there are channels.
        VStack(spacing: 0) {
            if !subscribed.channels.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) { ForEach(subscribed.channels, id: \.self) { button($0) } }.padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
                .frame(height: 70 + line)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .task { subscribed.load() }
        // Without its picture nothing could turn the choice off.
        .onChange(of: subscribed.channels) { if let chosen, !subscribed.channels.contains(where: chosen.isSame) { self.chosen = nil } }
    }

    private func button(_ channel: Channel) -> some View {
        let isOn = chosen.map(channel.isSame) ?? false
        return Button { withAnimation(Motion.spatialFast) { chosen = isOn ? nil : channel } } label: {
            VStack(spacing: 6) {
                Avatar(channel: channel, size: 56)
                    .padding(4)
                    .overlay { Circle().strokeBorder(palette[.primary], lineWidth: 3).opacity(isOn ? 1 : 0) }
                    .opacity(chosen == nil || isOn ? 1 : 0.5)
                Text(channel.name)
                    .font(.google(12, isOn ? .semibold : .regular, like: .caption))
                    .foregroundStyle(palette[isOn ? .primary : .onSurfaceVariant])
                    .lineLimit(1)
            }
            .frame(width: 68)
        }
        .buttonStyle(Soft(scale: 0.92))
        .accessibilityLabel(channel.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct ChannelScreen: View {
    var channel: Channel
    @State private var list = ListModel()
    @State private var account = Account.shared
    /// Nothing until YouTube has told.
    @State private var isSubscribed: Bool?
    @State private var features = Features.shared
    @Environment(\.palette) private var palette

    var body: some View {
        FeedList(
            feed: list.feed, isLoading: list.isLoading, problem: list.problem, hasStopped: list.hasStopped,
            retry: { load() }, more: { list.more(kind: "browsemore") { [channel] in $0.named(channel) } }
        ) {
            VStack(spacing: 12) {
                Avatar(channel: channel, size: 96)
                HStack(spacing: 6) {
                    Text(channel.name).font(.headline1).multilineTextAlignment(.center)
                    if channel.verified { Image(systemName: "checkmark.seal.fill").foregroundStyle(palette[.primary]) }
                }
                .foregroundStyle(palette[.onSurface])
                if let about = list.feed.about, !about.isEmpty {
                    Text(about.joined(separator: " · ")).font(.words).foregroundStyle(palette[.onSurfaceVariant]).multilineTextAlignment(.center)
                }
                if account.isSignedIn, channel.id != nil {
                    let isOn = isSubscribed ?? false
                    Button { subscribe(!isOn) } label: { Label(isOn ? "Subscribed" : "Subscribe", systemImage: isOn ? "checkmark" : "plus") }
                        .rtButton(look: isOn ? .tonal : .filled)
                        // Better nothing for a moment than something wrong
                        .opacity(isSubscribed == nil ? 0 : 1)
                        .disabled(isSubscribed == nil)
                        .animation(Motion.spatialFast, value: isOn)
                        .sensoryFeedback(.success, trigger: isOn)
                }
                if features.isOn(.spoilers) {
                    let isSecret = features.isSecret(channel)
                    Button { withAnimation(Motion.spatial) { features.setSecret(channel, !isSecret) } } label: {
                        Label("No spoilers", systemImage: isSecret ? "eye.slash.fill" : "eye.slash")
                    }
                    .rtButton(height: 36, isOn: isSecret)
                    .accessibilityAddTraits(isSecret ? .isSelected : [])
                }
            }
            .frame(maxWidth: .infinity)
            .padding(16)
        }
        .task { if list.feed.isEmpty { load() } }
        .task(id: account.isSignedIn) { await learn() }
        .pageTitle(channel.name, inline: true)
        // Below a video or in a Short someone changed it, too.
        .onChange(of: channel.id.flatMap { Subscribed.shared.told[$0] }) { _, new in if let new, isSubscribed != nil { isSubscribed = new } }
    }

    private func learn() async {
        isSubscribed = nil
        guard account.isSignedIn, let id = channel.id, let key = try? await account.key() else { return }
        let found = await YouTube.shared.standing(nil, channel: id, key: key)
        if !Task.isCancelled { withAnimation(Motion.effect) { isSubscribed = found?.subscribed } }
    }

    private func subscribe(_ on: Bool) {
        guard let id = channel.id else { return }
        let before = isSubscribed
        isSubscribed = on
        Task {
            do {
                try await YouTube.shared.subscribe(to: id, on, key: account.key())
                PlayerModel.shared.heard(id, isSubscribed: on)
                ShortsModel.shared.heard(id, isSubscribed: on)
                Subscribed.shared.changed(channel, isSubscribed: on)
            } catch {
                isSubscribed = before
            }
        }
    }

    private func load() {
        guard let id = channel.id else { return }
        list.load { [channel] in try await YouTube.shared.channel(id).named(channel) }
    }
}

struct PlaylistScreen: View {
    var item: Item
    @State private var list = ListModel()
    @Environment(\.palette) private var palette

    var body: some View {
        FeedList(
            feed: list.feed, isLoading: list.isLoading, problem: list.problem, hasStopped: list.hasStopped,
            retry: { load() }, more: { list.morePlaylist() }
        ) {
            VStack(alignment: .leading, spacing: 6) {
                Text(Features.shared.title(of: item)).font(.headline1).foregroundStyle(palette[.onSurface])
                Text(about.joined(separator: " · "))
                    .font(.words)
                    .foregroundStyle(palette[.onSurfaceVariant])
            }
            .padding(16)
        }
        .task { if list.feed.isEmpty { load() } }
        .pageTitle(Features.shared.title(of: item), inline: true)
        .onChange(of: Account.shared.isSignedIn) {
            list.clear()
            load()
        }
    }

    /// The page itself knows more than the card did.
    private var about: [String] {
        let name = [item.channel?.name].compactMap { $0 }
        if Features.shared.isSecret(item) { return name }
        if let about = list.feed.about, !about.isEmpty { return name + about }
        return name + [item.length].compactMap { $0 }
    }

    private func load() { list.load(playlist: item.id) }
}
