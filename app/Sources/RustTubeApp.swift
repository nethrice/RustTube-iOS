// Where the app starts: the tabs, the dock at the bottom and the player above
// them. In the native look the system's own tab bar does that, see `NativeShell`.

import AVFoundation
import SwiftUI

@main
struct RustTubeApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            Main().modifier(Themed(isWindow: true)).modifier(Turned())
            #else
            Main().modifier(Themed(isWindow: true))
            #endif
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ app: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        #if DEBUG
        // For trying the tweak in a simulator, where nobody can sign it into the app
        if let extra = Bundle.main.path(forResource: "RustTubeExtra", ofType: "dylib") { Trying.load(extra) }
        #endif
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        PiP.shared.prepare()
        // Shakes hands with YouTube now, so the first video does not wait for it.
        Task { _ = await YouTube.shared.visitorCode() }
        Places.shared.askYouTube()
        return true
    }

    /// Only a video turns with the phone, lists stay upright.
    func application(_ app: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        // An unfolded iPhone has room for everything in every direction.
        let size = window?.bounds.size ?? .zero
        if UIDevice.current.userInterfaceIdiom == .pad || min(size.width, size.height) >= 560 { return .all }
        return PlayerModel.shared.isOpen ? [.portrait, .landscape] : .portrait
    }
}

private struct Themed: ViewModifier {
    /// Not one of the sheets.
    var isWindow = false
    @State private var theme = ThemeStore.shared
    @State private var model = PlayerModel.shared
    @State private var router = Router.shared
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let isDark = theme.mode == .system ? scheme == .dark : theme.mode == .dark
        let palette = isDark ? theme.dark : theme.light
        // The clock is above a black video then, so its letters have to be bright.
        // Left to itself, iOS sees to that on its own.
        let isBright = isWindow && theme.mode == .light && (model.item != nil && model.isOpen || router.tab == .shorts || router.paths[router.tab]?.last == .shorts)
        content
            .environment(\.palette, palette)
            // Glass and icons go by this, and it has to fit to the colors.
            .environment(\.colorScheme, isDark ? .dark : .light)
            .environment(\.isGlass, theme.style == .glass)
            .environment(\.isNative, theme.isNative)
            .environment(\.frost, theme.frost)
            .tint(palette[.primary])
            .preferredColorScheme(theme.mode == .system ? nil : theme.mode == .dark || isBright ? .dark : .light)
    }
}

extension View {
    /// Sheets need this again: they do not take the colors along.
    func themed() -> some View { modifier(Themed()) }
}

private struct Main: View {
    @State private var model = PlayerModel.shared
    @State private var updates = Updates.shared
    @State private var saving = Saving.shared
    @Environment(\.isNative) private var isNative
    @Environment(\.scenePhase) private var phase

    private let dock: CGFloat = 64
    private var isLarge: Bool { model.item != nil && model.isOpen }

    var body: some View {
        Group {
            if isNative, #available(iOS 26, *) {
                NativeShell()
            } else {
                DockShell()
            }
        }
        // Above the tabs in the native look, and above the dock in the others.
        .overlay(alignment: isNative ? .top : .bottom) {
            SaveNotice().padding(isNative ? .top : .bottom, isNative ? 60 : dock + 28)
        }
        .overlay { BreakCover() }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .sheet(item: $saving.item) {
            SaveSheet(item: $0).themed().presentationDetents([.medium, .large]).presentationDragIndicator(.visible).presentationCornerRadius(32)
        }
        // Never over a large video: it waits until that is small or closed.
        .sheet(item: Binding(get: { isLarge ? nil : updates.offer }, set: { updates.offer = $0 })) {
            UpdateSheet(version: $0).themed()
        }
        .task(id: phase) {
            guard phase == .active else { return }
            // The first page comes first.
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { await updates.look() }
        }
        #if DEBUG
        .onAppear { Trying.start() }
        #endif
    }
}

/// The look with the app's own tabs at the bottom, a floating dock. The other looks have it.
private struct DockShell: View {
    @State private var router = Router.shared
    @State private var model = PlayerModel.shared

    private let dock: CGFloat = 64
    private var isLarge: Bool { model.item != nil && model.isOpen }

    var body: some View {
        GeometryReader { area in
            let insets = area.safeAreaInsets
            // Between the dock and the edge of the screen. The home bar fits in there.
            let gap = max(insets.bottom - 12, 10)
            let size = CGSize(
                width: area.size.width + insets.leading + insets.trailing,
                height: area.size.height + insets.top + insets.bottom
            )
            ZStack(alignment: .bottom) {
                Ground().ignoresSafeArea()
                ForEach(Router.Tab.allCases, id: \.self) { tab in
                    TabPage(tab: tab, isOpen: router.tab == tab)
                }
                .accessibilityHidden(isLarge)
                .environment(\.bottomRoom, dock + gap - insets.bottom + 16 + (model.item == nil ? 0 : 80))
            }
            .overlay(alignment: .topLeading) {
                if model.item != nil {
                    // Measured from the corner of the screen, not of the safe area.
                    // It takes the place of the dock when that is gone.
                    WatchScreen(below: router.isDockHidden ? gap : dock + gap, size: size, insets: insets)
                        .offset(x: -insets.leading, y: -insets.top)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            // Above the player, so that nothing of it can ever lie over the tabs. It
            // slides away under a large video.
            .overlay(alignment: .bottom) {
                Dock()
                    .frame(height: dock)
                    // With fewer tabs it gets shorter, and stays in the middle.
                    .frame(maxWidth: min(CGFloat(router.tabs.count) * 105, 420))
                    .padding(.horizontal, 16)
                    .animation(Motion.spatial, value: router.tabs)
                    .offset(y: insets.bottom - gap + (isLarge || router.isDockHidden ? dock + gap + 24 : 0))
                    .animation(Motion.spatial, value: isLarge)
                    .allowsHitTesting(!isLarge && !router.isDockHidden)
                    .accessibilityHidden(isLarge)
            }
        }
    }
}

/// The look of Liquid Glass on iOS 26: the system's own tab bar, which leaves the screen under
/// a large video. The mini player sits in its bottom accessory, and the large player lies over
/// the tabs.
@available(iOS 26, *)
private struct NativeShell: View {
    @State private var router = Router.shared
    @State private var model = PlayerModel.shared
    private var isLarge: Bool { model.item != nil && model.isOpen }
    /// iOS 26.0 cannot take the accessory away again without building all tabs anew. The app's own
    /// small player floats above the tab bar there.
    private var hasAccessory: Bool { if #available(iOS 26.1, *) { true } else { false } }

    var body: some View {
        GeometryReader { area in
            let insets = area.safeAreaInsets
            let size = CGSize(
                width: area.size.width + insets.leading + insets.trailing,
                height: area.size.height + insets.top + insets.bottom
            )
            ZStack {
                Ground().ignoresSafeArea()
                TabView(selection: Binding(get: { router.tab }, set: { router.open($0) })) {
                    if router.tabs.contains(.home) {
                        Tab(said(Router.Tab.home.name), systemImage: Router.Tab.home.icon, value: Router.Tab.home) {
                            TabPage(tab: .home, isOpen: true)
                        }
                    }
                    if router.tabs.contains(.shorts) {
                        Tab(said(Router.Tab.shorts.name), systemImage: Router.Tab.shorts.icon, value: Router.Tab.shorts) {
                            TabPage(tab: .shorts, isOpen: true)
                        }
                    }
                    if router.tabs.contains(.search) || router.tab == .search {
                        // The system gives search its own round button, apart from the others.
                        Tab(said(Router.Tab.search.name), systemImage: Router.Tab.search.icon, value: Router.Tab.search, role: .search) {
                            TabPage(tab: .search, isOpen: true)
                        }
                    }
                    if router.tabs.contains(.subscriptions) {
                        Tab(said(Router.Tab.subscriptions.name), systemImage: Router.Tab.subscriptions.icon, value: Router.Tab.subscriptions) {
                            TabPage(tab: .subscriptions, isOpen: true)
                        }
                    }
                    if router.tabs.contains(.you) {
                        Tab(said(Router.Tab.you.name), systemImage: Router.Tab.you.icon, value: Router.Tab.you) {
                            TabPage(tab: .you, isOpen: true)
                        }
                    }
                }
                // "Hide it while scrolling" in the settings: the system's bar shrinks down then.
                .tabBarMinimizeBehavior(router.hidesDock ? .onScrollDown : .never)
                .toolbarVisibility(isLarge ? .hidden : .visible, for: .tabBar)
                .modifier(MiniBar(isThere: model.item != nil && !model.isOpen))
                .environment(\.bottomRoom, hasAccessory || model.item == nil ? 0 : 80)
            }
            // A tab that someone hid in the settings cannot stay open: the first one that is there does.
            .onChange(of: router.tabs) {
                if !router.tabs.contains(router.tab) { router.tab = router.tabs.first ?? .you }
            }
            .overlay(alignment: .topLeading) {
                if isLarge || (!hasAccessory && model.item != nil) {
                    WatchScreen(below: insets.bottom + 52, size: size, insets: insets)
                        .offset(x: -insets.leading, y: -insets.top)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }
}

@available(iOS 26, *)
private struct MiniBar: ViewModifier {
    var isThere: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: isThere) { MiniPlayer() }
        } else {
            content
        }
    }
}

/// The player while it is small: the title and the buttons, without the picture. A tap on it
/// opens the large player.
@available(iOS 26, *)
private struct MiniPlayer: View {
    @State private var model = PlayerModel.shared

    var body: some View {
        if let item = model.item {
            HStack(spacing: 12) {
                Picture(address: item.thumbnail, width: 56)
                    .hidden(from: item)
                    .frame(width: 56, height: 36)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(Features.shared.title(of: item))
                        .font(.label)
                        .lineLimit(1)
                    if let channel = item.channel {
                        Text(channel.name)
                            .font(.small)
                            .lineLimit(1)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Button { model.toggle() } label: {
                    Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 20, weight: .medium))
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .rtButton(look: .plain, height: 40, icon: true)
                .accessibilityLabel(said(model.isPlaying ? "Pause" : "Play"))
                Button { model.close() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .rtButton(look: .plain, height: 40, icon: true)
                .accessibilityLabel(said("Close"))
            }
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
            .onTapGesture { model.isOpen = true }
        }
    }
}

/// A page that grows out of its folder. Whether it does is decided once: animations can be
/// turned off on such a page, and that must not build it anew.
private struct Growing<Page: View>: View {
    var place: Router.Place
    var folders: Namespace.ID
    @ViewBuilder var page: Page
    @State private var grows = !Motion.isOff

    var body: some View {
        if grows, Router.Place.folders.contains(place) { page.navigationTransition(.zoom(sourceID: place, in: folders)) } else { page }
    }
}

/// One tab with the pages opened in it. A tab is built when it is first opened
/// and then stays, so coming back costs nothing.
private struct TabPage: View {
    var tab: Router.Tab
    var isOpen: Bool
    @State private var router = Router.shared
    @State private var wasOpened = false
    @Namespace private var folders
    @Environment(\.isNative) private var isNative

    var body: some View {
        ZStack {
            if isOpen || wasOpened {
                NavigationStack(path: Binding(get: { router.paths[tab] ?? [] }, set: { router.paths[tab] = $0 })) {
                    start
                        // In the native look the system's bar shows the title of the page, except on Shorts.
                        .toolbarVisibility((isNative && tab != .shorts) ? .visible : .hidden, for: .navigationBar)
                        .navigationDestination(for: Router.Place.self) { place in
                            Growing(place: place, folders: folders) { page(place).toolbarBackground(isNative ? Visibility.automatic : Visibility.hidden, for: .navigationBar) }
                        }
                }
            }
        }
        .environment(\.tab, tab)
        .environment(\.folders, folders)
        .opacity(isOpen ? 1 : 0)
        .scaleEffect(isOpen || Motion.isOff ? 1 : 0.97)
        .animation(isOpen ? Motion.spatial : Motion.effect, value: isOpen)
        .allowsHitTesting(isOpen)
        .accessibilityHidden(!isOpen)
        .onChange(of: isOpen, initial: true) { if isOpen { wasOpened = true } }
    }

    @ViewBuilder
    private var start: some View {
        switch tab {
        case .home: HomeScreen()
        case .shorts: ShortsScreen(tab: tab)
        case .search: SearchScreen()
        case .subscriptions: MineScreen(page: "subscriptions", title: "Subscriptions")
        case .you: YouScreen()
        }
    }

    @ViewBuilder
    private func page(_ place: Router.Place) -> some View {
        switch place {
        case .channel(let channel): ChannelScreen(channel: channel)
        case .playlist(let item): PlaylistScreen(item: item)
        case .history: MineScreen(page: "history", title: "History")
        case .channels: MineScreen(page: "channels", title: "Subscribed channels")
        case .playlists: MineScreen(page: "playlists", title: "Playlists")
        case .watching: WatchingPage()
        case .lists: ListsPage()
        case .habits: HabitsPage()
        case .look: LookPage()
        case .privacy: PrivacyPage()
        case .about: AboutPage()
        case .updates: UpdatesPage()
        case .shorts: ShortsScreen(tab: tab, isPushed: true)
        case .sponsor: SponsorPage()
        case .shortsRules: ShortsPage()
        }
    }
}

/// The tabs, floating above the page. The pill slides to the open one, and the icons
/// grow under a finger that moves along them.
private struct Dock: View {
    @State private var router = Router.shared
    @GestureState private var finger: CGFloat?
    @Environment(\.palette) private var palette
    @Environment(\.isGlass) private var isGlass

    private var tabs: [Router.Tab] { router.tabs }

    var body: some View {
        GeometryReader { area in
            let slot = area.size.width / CGFloat(tabs.count)
            let place = finger.map { index(at: $0, slot) } ?? tabs.firstIndex(of: router.tab) ?? 0
            HStack(spacing: 0) {
                ForEach(Array(tabs.enumerated()), id: \.element) { number, tab in
                    icon(tab, isOn: number == place && (finger != nil || tabs.contains(router.tab)), lift: lift(number, slot)).frame(width: slot, height: area.size.height)
                }
            }
            .background(alignment: .leading) {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(isGlass ? palette[.primary].opacity(0.24) : palette[.secondaryContainer])
                    .frame(width: slot - 12, height: area.size.height - 12)
                    .offset(x: slot * CGFloat(place) + 6)
                    // Search can be opened from Home without being in the dock.
                    .opacity(finger != nil || tabs.contains(router.tab) ? 1 : 0)
            }
            // Also just beside it: thumbs are not that exact.
            .contentShape(Rectangle().inset(by: -8))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($finger) { touch, finger, _ in finger = touch.location.x }
                    .onEnded { touch in
                        // Pulled away from the dock: changed their mind.
                        guard touch.location.y > -50 else { return }
                        router.open(tabs[index(at: touch.location.x, slot)])
                    }
            )
            .animation(Motion.spatialFast, value: finger)
            .animation(Motion.spatial, value: place)
            .animation(Motion.spatial, value: tabs)
            .sensoryFeedback(.selection, trigger: place)
            .sensoryFeedback(.impact(weight: .light), trigger: router.tops)
        }
        .background {
            if isGlass {
                Color.clear.paper(.clear, in: RoundedRectangle(cornerRadius: 30, style: .continuous), presses: true)
            } else {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).fill(palette[.surfaceContainer].opacity(0.8)) }
                .shadow(color: .black.opacity(0.22), radius: 14, y: 5)
            }
        }
    }

    private func index(at x: CGFloat, _ slot: CGFloat) -> Int { min(max(Int(x / max(slot, 1)), 0), tabs.count - 1) }

    /// How much an icon grows, from 0 to 1: most right under the finger, a bit beside it.
    private func lift(_ number: Int, _ slot: CGFloat) -> CGFloat {
        guard let finger, !Motion.isOff else { return 0 }
        return max(0, 1 - abs(finger - slot * (CGFloat(number) + 0.5)) / (slot * 1.3))
    }

    private func icon(_ tab: Router.Tab, isOn: Bool, lift: CGFloat) -> some View {
        VStack(spacing: 3) {
            Image(systemName: isOn ? tab.filled : tab.icon)
                .font(.system(size: 20, weight: .medium))
                .symbolEffect(.bounce, options: .speed(1.6), value: router.tab == tab)
                .frame(height: 24)
                .scaleEffect(1 + 0.4 * lift, anchor: .bottom)
                .offset(y: -8 * lift)
            if isOn {
                Text(said(tab.name))
                    .font(.google(11, .bold, like: .caption))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 4)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .foregroundStyle(isOn ? palette[.onSecondaryContainer] : palette[.onSurfaceVariant])
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(said(tab.name))
        .accessibilityAddTraits(router.tab == tab ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { router.open(tab) }
    }
}
