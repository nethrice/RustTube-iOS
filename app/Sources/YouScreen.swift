// Account, look, privacy and what RustTube is made of. Each topic has a page of
// its own, so nothing turns into one long list.

import SwiftUI

struct YouScreen: View {
    @State private var account = Account.shared
    @Environment(\.palette) private var palette
    @Environment(\.bottomRoom) private var bottomRoom
    @Environment(\.isNative) private var isNative

    var body: some View {
        if isNative {
            Form { sections }
                .pageTitle(said(Router.Tab.you.name))
                .environment(\.inForm, true)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("You").font(.headline1).foregroundStyle(palette[.onSurface]).accessibilityAddTraits(.isHeader)
                    sections
                }
                .padding(16)
                .padding(.bottom, bottomRoom)
            }
            .movesDock()
            .background { Ground().ignoresSafeArea() }
        }
    }

    /// What the page holds: the account, the settings and the app. The native look shows them as
    /// the sections of a Form, the others as a scroll of cards.
    @ViewBuilder
    private var sections: some View {
        if account.isSignedIn {
            Rows(title: "YouTube account") {
                row("History", "clock.arrow.circlepath", .history)
                row("Subscribed channels", "person.2", .channels)
                row("Playlists", "list.bullet.rectangle", .playlists)
                row(Item.watchLater.title, "clock", .playlist(.watchLater))
                row(Item.liked.title, "hand.thumbsup", .playlist(.liked))
            }
        } else {
            SignInCard()
        }
        if isNative {
            Rows(title: "Settings") {
                ForEach(Folder.all, id: \.name) { row($0.name, $0.icons[0], $0.place, $0.words) }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Settings").font(.label).foregroundStyle(palette[.primary]).padding(.leading, 16)
                folders
            }
        }
        Rows(title: "App") {
            row("Updates", "arrow.down.circle", .updates, String(localized: "Version \(Updates.mine)"))
            row("About RustTube", "info.circle", .about, "Code and thanks")
        }
        if account.isSignedIn {
            Button("Sign out") { account.signOut() }.rtButton()
        }
    }

    private var folders: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 156), spacing: 12, alignment: .top)], spacing: 12) {
            ForEach(Array(Folder.all.enumerated()), id: \.element.name) { place, folder in FolderTile(folder: folder).rises(place) }
        }
    }

    private func row(_ name: String, _ icon: String, _ place: Router.Place, _ words: String? = nil) -> some View {
        Button { Router.shared.show(place) } label: {
            HStack(spacing: 16) {
                Image(systemName: icon).font(.system(size: 19)).foregroundStyle(palette[.primary]).frame(width: 28)
                if let words { Explained(name: name, words: words) } else { Text(said(name)).font(.title2).foregroundStyle(palette[.onSurface]) }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(palette[.outline])
            }
            .row(palette)
        }
        .buttonStyle(Soft(scale: 0.985))
    }
}

/// A part of the settings, with some of what is in it.
private struct Folder {
    var name: String
    var words: String
    var place: Router.Place
    var icons: [String]

    static let all = [
        Folder(name: "Customization", words: "Theme, colors, icon, dock", place: .look, icons: ["paintpalette.fill", "moon.fill", "app.fill", "sparkles"]),
        Folder(name: "Watching", words: "Gestures, PiP, speed, quality", place: .watching, icons: ["play.fill", "pip.fill", "hand.tap.fill", "speedometer"]),
        Folder(name: "SponsorBlock", words: "Skips paid parts and more", place: .sponsor, icons: ["forward.end.fill", "megaphone.fill", "bell.fill", "music.note"]),
        Folder(name: "Shorts", words: "Tab, hiding, breaks", place: .shortsRules, icons: ["bolt.fill", "eye.slash.fill", "hourglass", "cup.and.saucer.fill"]),
        Folder(name: "Home and search", words: "Suggestions, folders, hidden words", place: .lists, icons: ["house.fill", "magnifyingglass", "folder.fill", "clock.fill"]),
        Folder(name: "Privacy", words: "History, and who gets to know what", place: .privacy, icons: ["hand.raised.fill", "lock.fill", "clock.arrow.circlepath", "person.fill"]),
    ]
}

/// Looks like a folder on the home screen of an iPhone: small icons in a frame, and the name.
private struct FolderTile: View {
    var folder: Folder
    @Environment(\.palette) private var palette
    @Environment(\.folders) private var folders

    var body: some View {
        if let folders {
            tile.matchedTransitionSource(id: folder.place, in: folders) { $0.clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous)) }
        } else {
            tile
        }
    }

    private var tile: some View {
        Button {
            Smooth.shared.keep()
            Router.shared.show(folder.place)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(28), spacing: 6), count: 2), spacing: 6) {
                    ForEach(Array(folder.icons.enumerated()), id: \.element) { number, icon in
                        Image(systemName: icon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette[number == 0 ? .onPrimary : .onPrimaryContainer])
                            .frame(width: 28, height: 28)
                            .background(palette[number == 0 ? .primary : .primaryContainer], in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }
                .frame(width: 62)
                .padding(9)
                .background(palette[.surfaceHighest].opacity(0.7), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(said(folder.name)).font(.title2).foregroundStyle(palette[.onSurface]).lineLimit(1).minimumScaleFactor(0.8)
                    Text(said(folder.words)).font(.small).foregroundStyle(palette[.onSurfaceVariant]).lineLimit(2, reservesSpace: true)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(palette[.surfaceContainer], in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(Soft(scale: 0.95))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: Signing in

struct SignInCard: View {
    @State private var isOpen = false
    @State private var account = Account.shared
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Your own YouTube").font(.title1)
            Text("Sign in for your recommendations, subscriptions, likes and history.").font(.words)
            Button("Sign in") {
                isOpen = true
                account.signIn()
            }
            .rtButton(look: .filled)
        }
        .foregroundStyle(palette[.onSecondaryContainer])
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(palette[.secondaryContainer], in: RoundedRectangle(cornerRadius: 28, style: .continuous), tint: 0.3)
        .sheet(isPresented: $isOpen, onDismiss: { account.stopSigningIn() }) {
            SignInSheet().themed().presentationDetents([.medium, .large]).presentationCornerRadius(32)
        }
        .onChange(of: account.isSignedIn) { _, isIn in if isIn { isOpen = false } }
    }
}

private struct SignInSheet: View {
    @State private var account = Account.shared
    @State private var wasCopied = false
    @Environment(\.palette) private var palette
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 20) {
            Text("Sign in with Google").font(.headline1).foregroundStyle(palette[.onSurface])
            switch account.state {
            case .code(let code): show(code)
            case .failed(let problem): Waiting(problem: problem) { account.signIn() }
            default: Waiting(problem: nil) {}
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sheetPaper(palette[.surfaceContainer])
    }

    private func show(_ code: SignInCode) -> some View {
        VStack(spacing: 20) {
            Text("Type this code in on Google's page. RustTube never sees your password.")
                .font(.words)
                .foregroundStyle(palette[.onSurfaceVariant])
                .multilineTextAlignment(.center)
            Text(code.user)
                .font(.google(34, .bold, like: .largeTitle).monospaced())
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .foregroundStyle(palette[.onPrimaryContainer])
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, minHeight: 84)
                .card(palette[.primaryContainer], in: RoundedRectangle(cornerRadius: 28, style: .continuous), tint: 0.35)
                .textSelection(.enabled)
            Button(wasCopied ? "Copied, opening Google" : "Copy code and open Google") {
                UIPasteboard.general.string = code.user
                wasCopied = true
                if let url = URL(string: code.address) { openURL(url) }
            }
            .rtButton(look: .filled, height: 52)
            HStack(spacing: 10) {
                Loader(size: 24)
                Text("Waiting for Google").font(.small).foregroundStyle(palette[.onSurfaceVariant])
            }
            Text("Google will say that a TV wants access. That is this app: YouTube has no other sign-in for apps like it.")
                .font(.small)
                .foregroundStyle(palette[.onSurfaceVariant])
                .multilineTextAlignment(.center)
        }
        // A new code was not copied yet.
        .onChange(of: code.user) { wasCopied = false }
    }
}

// MARK: Settings

/// A settings page with its title.
struct Page<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content
    @Environment(\.palette) private var palette
    @Environment(\.bottomRoom) private var bottomRoom
    @Environment(\.isNative) private var isNative

    var body: some View {
        if isNative {
            // A Form of the system's own: its sections are the rows of the page, and the title is in the bar.
            Form { content }
                .pageTitle(said(title))
                .environment(\.inForm, true)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(said(title)).font(.headline1).foregroundStyle(palette[.onSurface]).accessibilityAddTraits(.isHeader)
                    content
                }
                .padding(16)
                .padding(.bottom, bottomRoom)
            }
            .movesDock()
            .background { Ground().ignoresSafeArea() }
        }
    }
}

struct Explained: View {
    var name: String
    /// The app's own words. The name of a channel must stay as it is.
    var isOwn = true
    var words: String
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(isOwn ? said(name) : name).font(.title2).foregroundStyle(palette[.onSurface])
            Text(said(words)).font(.small).foregroundStyle(palette[.onSurfaceVariant])
        }
        .multilineTextAlignment(.leading)
    }
}

/// The crab in other clothes.
private struct IconChoice: View {
    /// The name of the icon in the app, and what people read. Nothing is the usual one.
    private static let all: [(id: String?, name: String)] = [
        (nil, "Crab"), ("Night", "Night"), ("Ocean", "Ocean"), ("Coral", "Coral"), ("Mono", "Black and white"), ("Play", "Play button"),
    ]

    @State private var chosen = UIApplication.shared.alternateIconName
    @State private var hasFailed = false
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .top), count: 3), spacing: 16) {
                ForEach(Self.all, id: \.name) { icon in
                    let isOn = icon.id == chosen
                    Button { choose(icon.id) } label: {
                        VStack(spacing: 8) {
                            Image("Icon-\(icon.id ?? "Crab")")
                                .resizable()
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                .padding(4)
                                .overlay { RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(palette[.primary], lineWidth: 3).opacity(isOn ? 1 : 0) }
                            Text(said(icon.name))
                                .font(.google(12, isOn ? .semibold : .regular, like: .caption))
                                .foregroundStyle(palette[.onSurface])
                                .multilineTextAlignment(.center)
                        }
                    }
                    .buttonStyle(Soft(scale: 0.92))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            if hasFailed {
                Text("iOS didn't change the icon. Some tools for signing take the other icons out.")
                    .font(.small)
                    .foregroundStyle(palette[.onSurfaceVariant])
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func choose(_ name: String?) {
        guard name != chosen else { return }
        Task {
            do {
                try await UIApplication.shared.setAlternateIconName(name)
                hasFailed = false
            } catch {
                hasFailed = true
            }
            withAnimation(Motion.spatialFast) { chosen = UIApplication.shared.alternateIconName }
        }
    }
}

struct LookPage: View {
    @AppStorage("tapsRefresh") private var tapsRefresh = true
    @AppStorage("hasTopButton") private var hasTopButton = true
    @AppStorage("crabDances") private var crabDances = true
    @State private var theme = ThemeStore.shared
    @State private var router = Router.shared
    @State private var hue = 0.5
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isGlass) private var isGlass
    @Environment(\.isNative) private var isNative

    var body: some View {
        Page(title: "Customization") {
            Rows(title: "Theme") {
                choices([(.material, "Material"), (.glass, "Liquid Glass")], $theme.style)
                if theme.style == .glass {
                    if isNative {
                        // The system's glass is clear or regular: there is no more to choose from.
                        choices([(0.0, "Clear"), (0.3, "Frosted")], Binding(get: { theme.frost < 0.2 ? 0.0 : 0.3 }, set: { theme.frost = $0 }))
                    } else {
                        HStack(spacing: 14) {
                            Text("Clear").font(.small).foregroundStyle(palette[.onSurfaceVariant])
                            Slider(value: $theme.frost, in: 0...1).tint(palette[.primary]).accessibilityLabel("How frosted the glass is")
                            Text("Frosted").font(.small).foregroundStyle(palette[.onSurfaceVariant])
                        }
                        .row(palette)
                        .transition(.opacity)
                    }
                }
            }
            if #unavailable(iOS 26) {
                Text("Real Liquid Glass needs iOS 26 or newer. This iPhone shows frosted glass.")
                    .font(.small)
                    .foregroundStyle(palette[.onSurfaceVariant])
                    .padding(.horizontal, 16)
            }
            Rows(title: "Color") {
                VStack(spacing: 18) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 16) {
                        ForEach(theme.choices) { swatch($0) }
                    }
                    if theme.color == "custom" { rainbow.transition(.opacity.combined(with: .move(edge: .top))) }
                }
                .row(palette)
            }
            Rows(title: "Light or dark") {
                choices([(.system, "Like iPhone"), (.light, "Light"), (.dark, "Dark")], $theme.mode)
                if theme.mode != .light {
                    Toggle(isOn: $theme.isBlack.animation(Motion.effect)) {
                        Explained(name: "Black", words: "Real black instead of dark grey. Saves battery on screens that turn black pixels off.")
                    }
                    .rtSwitch()
                    .row(palette)
                }
            }
            if UIApplication.shared.supportsAlternateIcons { Rows(title: "App icon") { IconChoice().row(palette) } }
            Rows(title: "Tabs") {
                ForEach(Router.Tab.allCases.filter { $0 != .you }, id: \.self) { tab in
                    Toggle(isOn: Binding { router.has(tab) } set: { router.set(tab, isThere: $0) }) {
                        Label { Text(said(tab.name)).font(.title2).foregroundStyle(palette[.onSurface]) } icon: {
                            Image(systemName: router.has(tab) ? tab.filled : tab.icon)
                                .foregroundStyle(palette[router.has(tab) ? .primary : .outline])
                                .contentTransition(.symbolEffect(.replace))
                                .frame(width: 28)
                        }
                    }
                    .rtSwitch()
                    .row(palette)
                }
            }
            Text("Turn off the tabs you don't need. You always stays, because the settings are in there.")
                .font(.small)
                .foregroundStyle(palette[.onSurfaceVariant])
                .padding(.horizontal, 16)
            Rows(title: isNative ? "Tab bar" : "Dock") {
                Toggle(isOn: $router.hidesDock) { Explained(name: "Hide it while scrolling", words: "It goes away on the way down and comes back on the way up.") }
                    .rtSwitch()
                    .row(palette)
                Toggle(isOn: $tapsRefresh) { Explained(name: "Tap again for new videos", words: "A tap on the open tab goes to the top. At the top already, it loads new videos.") }
                    .rtSwitch()
                    .row(palette)
                Toggle(isOn: $hasTopButton) { Explained(name: "Button to the top", words: "Shows up far down in a list.") }
                    .rtSwitch()
                    .row(palette)
            }
            Rows(title: "Animation") {
                choices([(.expressive, "Expressive"), (.calm, "Calm"), (.off, "Off")], $theme.movement)
                if !Motion.isOff {
                    Toggle(isOn: $crabDances) {
                        HStack(spacing: 14) {
                            DancingCrab(size: 44)
                            Explained(name: "Dancing crab", words: "Next to the search on Home. Tap it and it jumps.")
                        }
                    }
                    .rtSwitch()
                    .row(palette)
                }
            }
        }
    }

    private func swatch(_ choice: ColorChoice) -> some View {
        let colors = scheme == .dark ? choice.dark : choice.light
        let isOn = theme.color == choice.id
        return Button { withAnimation(Motion.spatial) { theme.color = choice.id } } label: {
            VStack(spacing: 6) {
                ZStack {
                    colors[.secondaryContainer]
                    HStack(spacing: 0) {
                        colors[.primary]
                        VStack(spacing: 0) {
                            colors[.tertiary]
                            colors[.secondaryContainer]
                        }
                    }
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(palette[.onPrimary])
                        .frame(width: 30, height: 30)
                        .background(palette[.primary], in: Circle())
                        .scaleEffect(isOn ? 1 : 0.01)
                        .opacity(isOn ? 1 : 0)
                }
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: isOn ? 20 : 30, style: .continuous))
                Text(said(choice.name))
                    .font(.google(12, isOn ? .semibold : .regular, like: .caption))
                    .foregroundStyle(palette[.onSurface])
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
            }
        }
        .buttonStyle(Soft(scale: 0.9))
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var rainbow: some View {
        Slider(value: $hue, in: 0...1) { isMoving in
            if !isMoving { theme.custom = Self.hex(hue) }
        }
        .tint(Color(hue: hue, saturation: 0.75, brightness: 0.8))
        .onAppear {
            var now: CGFloat = 0
            if UIColor(Color(hex: theme.custom)).getHue(&now, saturation: nil, brightness: nil, alpha: nil) { hue = now }
        }
        .accessibilityLabel("Your own color")
    }

    private static func hex(_ hue: Double) -> String {
        var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        UIColor(hue: hue, saturation: 0.75, brightness: 0.8, alpha: 1).getRed(&red, green: &green, blue: &blue, alpha: nil)
        return String(format: "#%02x%02x%02x", Int(red * 255), Int(green * 255), Int(blue * 255))
    }

    /// Choices side by side: the system's segmented picker in the native look, ours otherwise.
    @ViewBuilder
    private func choices<Value: Hashable>(_ all: [(Value, String)], _ choice: Binding<Value>) -> some View {
        if isNative {
            Picker(selection: choice) {
                ForEach(all, id: \.0) { value, name in Text(said(name)).tag(value) }
            } label: {
                EmptyView()
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        } else {
            segments(all, choice)
        }
    }

    private func segments<Value: Hashable>(_ all: [(Value, String)], _ choice: Binding<Value>) -> some View {
        HStack(spacing: 4) {
            ForEach(all, id: \.0) { value, name in
                let isOn = choice.wrappedValue == value
                Button { withAnimation(Motion.spatial) { choice.wrappedValue = value } } label: {
                    Text(said(name))
                        .font(.label)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(isOn ? palette[.onPrimary] : palette[.onSurface])
                        .frame(maxWidth: .infinity, minHeight: 44)
                        // They lie on glass already, so they are only colored.
                        .background(
                            isOn ? palette[.primary] : isGlass ? Color.primary.opacity(0.08) : palette[.surfaceHighest],
                            in: RoundedRectangle(cornerRadius: isOn || isGlass ? 22 : 8, style: .continuous)
                        )
                }
                .buttonStyle(Soft(scale: 0.96))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .row(palette)
    }
}

struct PrivacyPage: View {
    @State private var account = Account.shared
    @State private var keepsWatched = Watched.isKept
    @Environment(\.palette) private var palette

    var body: some View {
        Page(title: "Privacy") {
            Rows(title: "Your choice") {
                Toggle(isOn: $account.keepsHistory) {
                    Explained(name: "Watch history", words: "Videos you watch go into your YouTube history and shape your recommendations, as usual. Only with an account.")
                }
                .rtSwitch()
                .row(palette)
                Toggle(isOn: $keepsWatched) {
                    Explained(name: "Remember on this iPhone", words: "The last 30 videos, for recommendations without an account. They never leave the phone as a list.")
                }
                .rtSwitch()
                .row(palette)
            }
            .onChange(of: keepsWatched) { _, keeps in
                Watched.isKept = keeps
                guard !keeps, !account.isSignedIn else { return }
                // What was recommended because of them goes, too.
                HomeStore.forgetSaved()
                HomeStore.shared.load()
                Task { await Pictures.shared.forget() }
            }
            Rows(title: "Never sent") {
                fact("Reports about how you use the app", "YouTube's own app reports what you tap, scroll past and look at. RustTube has no such reports.")
                fact("Ads and ad tracking", "Ads are never asked for, so nobody measures whether you saw one.")
                fact("Cookies", "None are kept. YouTube gets a new visitor code each time RustTube starts.")
                fact("Your account, where it isn't needed", "Searching and loading videos happen without your name. Only whether you like a video and are subscribed is asked with it, and without a history only for the channel.")
            }
            Rows(title: "Someone else who is asked") {
                fact("Return YouTube Dislike", "Counts the dislikes. It gets the id of each video you open, but not your name. You can turn it off under Watching.")
                fact("SponsorBlock", "Only when you turn it on under You. It gets four letters of a scrambled video id, so it can't tell what you watch, and sees your internet address.")
                fact("GitHub", "Is asked once a day whether there is a new version. It sees your internet address, as every website does. You can turn it off under Updates.")
            }
            Rows(title: "Good to know") {
                fact("Where you stopped", "Kept on this iPhone for up to 100 videos. With an account and a watch history YouTube knows it, too, so that you can go on in either app. You can turn it off under Watching.")
                fact("What stays on this iPhone", "Folders, hidden words, channels without spoilers and what is remembered for a channel. Second captions are translated by iOS, and the recap is written on the iPhone itself.")
                fact("Pictures", "Thumbnails are kept for a while so that lists load quickly. Signing out empties them.")
                fact("What YouTube still sees", "Your internet address, as every website does, and with an account what you like, subscribe to and watch. Return YouTube Dislike sees your internet address, too.")
            }
        }
    }

    private func fact(_ name: String, _ words: String) -> some View { Explained(name: name, words: words).row(palette) }
}

struct AboutPage: View {
    @State private var wasCopied = false
    @Environment(\.palette) private var palette

    var body: some View {
        Page(title: "About RustTube") {
            HStack(spacing: 16) {
                Image("Crab").resizable().scaledToFit().frame(width: 72).accessibilityHidden(true)
                Explained(name: "RustTube \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")", words: "Unofficial. Not connected to YouTube or Google.")
            }
            Rows(title: "On GitHub") {
                link("RustTube", "This app. Open source, GPL-3.0", "https://github.com/TrapNewz/RustTube-Mobile")
            }
            Rows(title: "When a video doesn't play well") {
                Button {
                    UIPasteboard.general.string = "RustTube \(Updates.mine), iOS \(UIDevice.current.systemVersion)\n" + PlayerModel.shared.diary.joined(separator: "\n")
                    withAnimation(Motion.effect) { wasCopied = true }
                } label: {
                    HStack {
                        Explained(name: "Copy the player's log", words: "What the player did last. No titles and no addresses. Helps to find the bug.")
                        Spacer()
                        Image(systemName: wasCopied ? "checkmark" : "doc.on.doc").foregroundStyle(palette[.outline]).contentTransition(.symbolEffect(.replace))
                    }
                    .row(palette)
                }
                .buttonStyle(Soft(scale: 0.985))
                .sensoryFeedback(.success, trigger: wasCopied) { $1 }
            }
            Rows(title: "Thanks to") {
                link("Opaline by verback2308", "Showed how to play videos and sign in. GPL-3.0", "https://github.com/verback2308/Opaline")
                link("SponsorBlock", "Its community marks the parts to skip. CC BY-NC-SA 4.0", "https://sponsor.ajay.app")
                link("YTKACE", "Showed how to reach YouTube's streams. MIT", "https://github.com/itzzace/ytkace")
                link("Google Sans Flex", "The font. SIL Open Font License", "https://fonts.google.com/specimen/Google+Sans+Flex")
            }
        }
    }

    @ViewBuilder
    private func link(_ name: String, _ words: String, _ address: String) -> some View {
        if let url = URL(string: address) {
            Link(destination: url) {
                HStack {
                    Explained(name: name, words: words)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.system(size: 14, weight: .bold)).foregroundStyle(palette[.outline])
                }
                .row(palette)
            }
            .buttonStyle(Soft(scale: 0.985))
        }
    }
}
