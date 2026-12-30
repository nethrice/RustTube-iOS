// Looks whether there is a newer RustTube: when someone asks, and once a day by itself,
// which can be turned off. The answer is the list that Feather reads, too. Installing
// stays with the app that signs.

import SwiftUI

@MainActor @Observable
final class Updates {
    static let shared = Updates()

    struct Version: Equatable, Identifiable {
        var number: String
        var news: String
        var id: String { number }
    }

    enum State: Equatable {
        case unknown, asking, newest, failed
        case there(Version)
    }

    private(set) var state = State.unknown
    /// What the popup is about, while there is one.
    var offer: Version?
    /// Look once a day, and say so when there is something new.
    var tells = UserDefaults.standard.object(forKey: "tellsUpdates") as? Bool ?? true {
        didSet { UserDefaults.standard.set(tells, forKey: "tellsUpdates") }
    }

    static let mine = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    static let page = URL(string: "https://github.com/TrapNewz/RustTube-Mobile/releases/tag/feather")
    private static let list = URL(string: "https://raw.githubusercontent.com/TrapNewz/RustTube-Mobile/main/feather.json")

    func check() async {
        guard state != .asking, let list = Self.list else { return }
        withAnimation(Motion.spatial) { state = .asking }
        let answer = await Self.ask(list)
        withAnimation(Motion.spatial) {
            guard let answer else { return state = .failed }
            state = Self.isNewer(answer) ? .there(answer) : .newest
        }
    }

    /// Each version is offered once. After that it can be found under Updates.
    func look() async {
        let saved = UserDefaults.standard
        let last = saved.double(forKey: "lookedForUpdates")
        let now = Date.now.timeIntervalSince1970
        // A clock that was set back must not stop it for good.
        guard tells, offer == nil, now - last > 86400 || last > now, let list = Self.list else { return }
        guard let answer = await Self.ask(list) else { return }
        saved.set(now, forKey: "lookedForUpdates")
        guard tells, Self.isNewer(answer), saved.string(forKey: "offeredUpdate") != answer.number else { return }
        state = .there(answer)
        offer = answer
    }

    func wasShown(_ version: Version) { UserDefaults.standard.set(version.number, forKey: "offeredUpdate") }

    /// By numbers, so that 0.3.10 is newer than 0.3.9.
    private static func isNewer(_ version: Version) -> Bool {
        version.number.compare(mine, options: .numeric) == .orderedDescending
    }

    /// Without cookies and without anything kept, like everything else in the app.
    nonisolated private static func ask(_ list: URL) async -> Version? {
        struct Source: Decodable {
            struct App: Decodable {
                struct Version: Decodable {
                    var version: String
                    var localizedDescription: String?
                }
                var versions: [Version]
            }
            var apps: [App]
        }
        let setup = URLSessionConfiguration.ephemeral
        setup.httpShouldSetCookies = false
        setup.urlCache = nil
        setup.timeoutIntervalForRequest = 15
        let session = URLSession(configuration: setup)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, reply) = try? await session.data(from: list), (reply as? HTTPURLResponse)?.statusCode == 200,
              let version = (try? JSONDecoder().decode(Source.self, from: data))?.apps.first?.versions.first
        else { return nil }
        return Version(number: version.version, news: version.localizedDescription ?? "")
    }
}

/// The popup.
struct UpdateSheet: View {
    var version: Updates.Version
    @State private var height: CGFloat = 380
    @Environment(\.palette) private var palette
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // Scrolls on small phones and with large letters.
        ScrollView {
            inside
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .sheetPaper(palette[.surfaceContainer])
        .presentationDetents([.height(height)])
        .presentationCornerRadius(32)
        .onAppear { Updates.shared.wasShown(version) }
    }

    private var inside: some View {
        VStack(spacing: 18) {
            Image("Crab").resizable().scaledToFit().frame(width: 72).accessibilityHidden(true)
            Text("RustTube \(version.number) is here")
                .font(.headline1)
                .foregroundStyle(palette[.onSurface])
                .accessibilityAddTraits(.isHeader)
            if !version.news.isEmpty {
                Text(version.news).font(.words).foregroundStyle(palette[.onSurface])
            }
            Text("Get it in Feather or from GitHub, and install it over this one.")
                .font(.small)
                .foregroundStyle(palette[.onSurfaceVariant])
            HStack(spacing: 10) {
                Button("Later") { dismiss() }.rtButton(height: 52)
                Button("Open GitHub") {
                    if let page = Updates.page { openURL(page) }
                    dismiss()
                }
                .rtButton(look: .filled, height: 52)
            }
            .glassGroup(10)
            Button("Don't tell me about updates") {
                Updates.shared.tells = false
                dismiss()
            }
            .rtButton(look: .plain)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .padding(.top, 32)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
    }
}

struct UpdatesPage: View {
    @State private var updates = Updates.shared
    @Environment(\.palette) private var palette

    var body: some View {
        Page(title: "Updates") {
            Rows(title: nil) {
                HStack(spacing: 16) {
                    Explained(name: "RustTube \(Updates.mine)", words: words)
                    Spacer(minLength: 8)
                    if updates.state == .asking {
                        Loader(size: 32)
                    } else if updates.state == .newest {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(palette[.primary])
                            .transition(.scale.combined(with: .opacity))
                            .accessibilityHidden(true)
                    }
                }
                .row(palette)
            }
            if case .there(let version) = updates.state {
                Rows(title: String(localized: "New: \(version.number)")) {
                    if !version.news.isEmpty {
                        Text(version.news).font(.words).foregroundStyle(palette[.onSurface]).row(palette)
                    }
                    Text("Get it in Feather or from GitHub, and install it over this one.")
                        .font(.small)
                        .foregroundStyle(palette[.onSurfaceVariant])
                        .row(palette)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
                if let page = Updates.page {
                    Link("Open GitHub", destination: page).rtButton(look: .filled, height: 52)
                }
            }
            Button("Check for updates") { Task { await updates.check() } }
                .rtButton(look: isThere ? .tonal : .filled, height: 52)
                .disabled(updates.state == .asking)
            Rows(title: nil) {
                Toggle(isOn: $updates.tells) {
                    Explained(name: "Tell me about updates", words: "Looks once a day and shows each new version once.")
                }
                .rtSwitch()
                .row(palette)
            }
        }
    }

    private var isThere: Bool { if case .there = updates.state { true } else { false } }

    private var words: String {
        switch updates.state {
        case .unknown: "The version on this iPhone."
        case .asking: "Asking GitHub"
        case .newest: "This is the newest version."
        case .failed: "GitHub did not answer. Try again in a moment."
        case .there: "There is a newer version."
        }
    }
}
