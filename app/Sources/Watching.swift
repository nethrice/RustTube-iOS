// What happens while a video plays: where it goes on, what comes next, when to stop.
// The person decides about each of them.

import Network
import Observation
import SwiftUI

@MainActor @Observable
final class Watching {
    static let shared = Watching()

    var showsDislikes: Bool { didSet { save(showsDislikes, "showsDislikes") } }
    var autoplays: Bool { didSet { save(autoplays, "autoplays") } }
    var goesOn: Bool {
        didSet {
            save(goesOn, "goesOn")
            if !goesOn { Places.shared.forget() }
        }
    }
    /// Full screen follows how the phone is held.
    var turnsAlong: Bool {
        didSet {
            save(turnsAlong, "turnsAlong")
            Turning.follow(PlayerModel.shared.item != nil && PlayerModel.shared.isOpen)
        }
    }
    /// "original", "phone" or a language, see `Voice.wish`.
    var voice: String {
        didSet {
            save(voice, "voice")
            Task { await YouTube.shared.forgetPlayers() }
        }
    }
    static let languages = ["en", "fr", "es", "de", "pt", "it", "nl", "pl", "ru", "uk", "tr", "ar", "hi", "id", "ja", "ko", "zh"]
    static let voices = ["original", "phone"] + languages
    var usualSpeed: Double { didSet { save(usualSpeed, "usualSpeed") } }
    /// While a finger rests on the video.
    var holdSpeed: Double { didSet { save(holdSpeed, "holdSpeed") } }
    /// Swipes at the sides of full screen change brightness and volume.
    var slides: Bool { didSet { save(slides, "slides") } }
    /// Two taps in the middle of a video, or anywhere on a Short, like it.
    var likesByTap: Bool { didSet { save(likesByTap, "likesByTap") } }
    var likesShortsByTap: Bool { didSet { save(likesShortsByTap, "likesShortsByTap") } }
    /// The buttons and menus that put a video into a playlist.
    var saves: Bool { didSet { save(saves, "saves") } }
    /// On the video itself. The one below it is always there.
    var sharesOnVideo: Bool { didSet { save(sharesOnVideo, "sharesOnVideo") } }
    /// "Automatic" loads no more than the screen can show, and less while nobody looks.
    var fitsScreen: Bool {
        didSet {
            save(fitsScreen, "fitsScreen")
            PlayerModel.shared.fitToScreen()
        }
    }
    /// The tallest picture on Wi-Fi and on mobile data, 0 for automatic.
    var wifiHeight: Int { didSet { save(wifiHeight, "wifiHeight") } }
    var mobileHeight: Int { didSet { save(mobileHeight, "mobileHeight") } }

    fileprivate(set) var isMobile = false { didSet { if isMobile != oldValue { PlayerModel.shared.fitToScreen() } } }
    @ObservationIgnored private let network = NWPathMonitor()

    private init() {
        let saved = UserDefaults.standard
        saved.register(defaults: ["showsDislikes": true, "autoplays": true, "goesOn": true, "turnsAlong": true, "usualSpeed": 1.0, "holdSpeed": 2.0, "slides": true, "likesByTap": true, "likesShortsByTap": true, "saves": true, "sharesOnVideo": true, "fitsScreen": true])
        showsDislikes = saved.bool(forKey: "showsDislikes")
        autoplays = saved.bool(forKey: "autoplays")
        goesOn = saved.bool(forKey: "goesOn")
        turnsAlong = saved.bool(forKey: "turnsAlong")
        voice = saved.string(forKey: "voice") ?? "original"
        usualSpeed = saved.double(forKey: "usualSpeed")
        holdSpeed = saved.double(forKey: "holdSpeed")
        slides = saved.bool(forKey: "slides")
        likesByTap = saved.bool(forKey: "likesByTap")
        likesShortsByTap = saved.bool(forKey: "likesShortsByTap")
        saves = saved.bool(forKey: "saves")
        sharesOnVideo = saved.bool(forKey: "sharesOnVideo")
        fitsScreen = saved.bool(forKey: "fitsScreen")
        wifiHeight = saved.integer(forKey: "wifiHeight")
        mobileHeight = saved.integer(forKey: "mobileHeight")
        network.pathUpdateHandler = { path in
            let isMobile = path.isExpensive
            Task { @MainActor in Watching.shared.isMobile = isMobile }
        }
        network.start(queue: .global(qos: .utility))
    }

    private func save(_ value: Any, _ key: String) { UserDefaults.standard.set(value, forKey: key) }

    var usualLimit: Int? {
        let height = isMobile ? mobileHeight : wifiHeight
        return height > 0 ? height : nil
    }
}

/// When the video should stop by itself.
enum Sleep: Hashable {
    case never
    case minutes(Int)
    case end

    var name: String {
        switch self {
        case .never: "Off"
        case .minutes(let minutes): String(localized: "\(minutes) minutes")
        case .end: "End of the video"
        }
    }

    static let all: [Sleep] = [.never, .minutes(15), .minutes(30), .minutes(45), .minutes(60), .end]
}

struct WatchingPage: View {
    @State private var watching = Watching.shared
    @State private var pip = PiP.shared
    @State private var features = Features.shared
    @Environment(\.palette) private var palette
    @Environment(\.isGlass) private var isGlass

    var body: some View {
        Page(title: "Watching") {
            Rows(title: "Playing") {
                toggle("Autoplay", "The next video starts by itself.", $watching.autoplays)
                toggle("Go on where you stopped", "Also after watching in YouTube's own app, with your account. Turning it off forgets all places on this iPhone.", $watching.goesOn)
                toggle("Full screen when you turn the phone", "Also with the iPhone's rotation lock on.", $watching.turnsAlong)
                toggle("Swipe for brightness and volume", "In full screen, at the left and the right side. Turned off, a swipe down makes the video small.", $watching.slides)
                toggle("Double tap to like", "In the middle of a video. Needs your account.", $watching.likesByTap)
                toggle("Skip silence", "Plays faster while nobody talks. Works with videos that have captions.", $features.skipsSilence)
            }
            Rows(title: "Share and save") {
                toggle("Share button on the video", "Also in full screen. The one below the video stays.", $watching.sharesOnVideo)
                toggle("Save to playlists", "A button at the video, and in the menu when you hold one in a list. Needs your account.", $watching.saves)
            }
            if PiP.isSupported {
                Rows(title: "PiP") {
                    toggle("PiP button", "A button over the video. The video then plays above your other apps.", $pip.hasButton)
                    toggle("Open PiP by itself", "When you leave the app while a video plays.", $pip.opensItself)
                }
            }
            Rows(title: "Speed and quality") {
                choice("Speed", $watching.usualSpeed, Speeds.all.map(Double.init)) { Speeds.name(Float($0)) }
                choice("Speed while you hold the video", $watching.holdSpeed, [1.25, 1.5, 1.75, 2, 2.5, 3, 4, 5]) { Speeds.name(Float($0)) }
                choice("Quality on Wi-Fi", $watching.wifiHeight, [0, 2160, 1440, 1080, 720, 480, 360], height)
                choice("Quality on mobile data", $watching.mobileHeight, [0, 1080, 720, 480, 360, 240, 144], height)
                toggle("Save internet", "With automatic quality: as sharp as the screen can show and not more, and less with the screen off. A quality you choose yourself is always loaded.", $watching.fitsScreen)
                toggle("Remember for each channel", "A channel keeps the speed and captions you choose while watching it.", features.toggle(.habits))
                if features.isOn(.habits), !features.habits.isEmpty {
                    Button { Router.shared.show(.habits) } label: {
                        HStack {
                            Text("Remembered channels").font(.title2).foregroundStyle(palette[.onSurface])
                            Spacer()
                            Text("\(features.habits.count)").font(.label).foregroundStyle(palette[.primary])
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(palette[.outline])
                        }
                        .row(palette)
                    }
                    .buttonStyle(Soft(scale: 0.985))
                }
            }
            Rows(title: "Language") {
                choice("Sound", $watching.voice, Watching.voices) { voice in
                    switch voice {
                    case "original": "Original"
                    case "phone": "Like iPhone"
                    default: languageName(voice)
                    }
                }
                choice("Second captions", $features.second, [""] + Watching.languages) { $0.isEmpty ? "Off" : languageName($0) }
            }
            Text("Many videos have dubs made by a computer. Original always plays the language the video was made in, also when a video doesn't have the language you choose here. Second captions show up below the normal ones once you turn those on in the player. Tap them to hear a sentence again.")
                .font(.small)
                .foregroundStyle(palette[.onSurfaceVariant])
                .padding(.horizontal, 16)
            Rows(title: "Below the video") {
                toggle("Search inside videos", "Finds the moment where a word is said.", features.toggle(.find))
                toggle("Where was I?", Recap.isPossible ? "Offers a short recap when you go on with a video." : "A short recap when you go on with a video. Needs Apple Intelligence, which this iPhone doesn't have or hasn't turned on.", features.toggle(.recap))
                toggle("Dislikes", "From Return YouTube Dislike, which gets to know the video.", $watching.showsDislikes)
            }
        }
    }

    private func height(_ height: Int) -> String { height == 0 ? said("Automatic") : said("Up to %lldp").replacingOccurrences(of: "%lld", with: String(height)) }

    private func toggle(_ name: String, _ words: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) { Explained(name: name, words: words) }.rtSwitch().row(palette)
    }

    private func choice<Value: Hashable>(
        _ name: String, _ value: Binding<Value>, _ all: [Value], _ words: @escaping (Value) -> String
    ) -> some View {
        ChoiceRow(name: name, value: value, all: all, words: words)
    }
}

/// A row with a name and what is chosen. A tap opens the menu with all of it.
struct ChoiceRow<Value: Hashable>: View {
    var name: String
    @Binding var value: Value
    var all: [Value]
    var words: (Value) -> String
    @Environment(\.palette) private var palette

    var body: some View {
        Menu {
            Picker(said(name), selection: $value) { ForEach(all, id: \.self) { Text(said(words($0))).tag($0) } }
        } label: {
            HStack {
                Text(said(name)).font(.title2).foregroundStyle(palette[.onSurface])
                Spacer()
                Text(said(words(value))).font(.label).foregroundStyle(palette[.primary])
            }
            .row(palette)
        }
    }
}

struct SponsorPage: View {
    @State private var sponsor = Sponsor.shared
    @Environment(\.palette) private var palette
    @Environment(\.isGlass) private var isGlass

    var body: some View {
        Page(title: "SponsorBlock") {
            Rows(title: nil) {
                Toggle(isOn: $sponsor.isOn.animation(Motion.spatial)) { Explained(name: "SponsorBlock", words: "Jumps over parts that other viewers have marked.") }
                    .rtSwitch()
                    .row(palette)
                if sponsor.isOn { ForEach(Sponsor.kinds) { kind($0) } }
            }
            if sponsor.isOn {
                Text("SponsorBlock only gets four letters of a scrambled video id, so it can't tell what you watch.")
                    .font(.small)
                    .foregroundStyle(palette[.onSurfaceVariant])
                    .padding(.horizontal, 16)
            }
        }
    }

    private func kind(_ kind: Sponsor.Kind) -> some View {
        HStack(spacing: 12) {
            Circle().fill(kind.color).frame(width: 12, height: 12).accessibilityHidden(true)
            Explained(name: kind.name, words: kind.words)
            Spacer(minLength: 8)
            Menu {
                Picker(said(kind.name), selection: Binding(get: { sponsor.way(of: kind.id) }, set: { sponsor.set($0, for: kind.id) })) {
                    ForEach(Sponsor.Way.allCases, id: \.self) { Text(said($0.name)).tag($0) }
                }
            } label: {
                Text(said(sponsor.way(of: kind.id).name))
                    .font(.label)
                    .lineLimit(1)
                    .foregroundStyle(palette[.onSecondaryContainer])
                    .padding(.horizontal, 14)
                    .frame(minWidth: 64, minHeight: 36)
                    .background(palette[.secondaryContainer].opacity(isGlass ? 0.6 : 1), in: Capsule())
            }
            .accessibilityLabel(said(kind.name))
            .accessibilityValue(said(sponsor.way(of: kind.id).name))
        }
        .row(palette)
    }
}
