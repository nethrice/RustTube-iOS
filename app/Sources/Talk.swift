// What is said in a video: finding a word in it, second captions in another language, and
// a short recap for whoever comes back later.

import SwiftUI
import Translation
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: Second captions

/// Translates on the phone, with what iOS brings along. YouTube refuses to do it for apps.
struct Translating: ViewModifier {
    @State private var model = PlayerModel.shared

    func body(content: Content) -> some View {
        content.translationTask(model.translation) { session in
            let lines = await MainActor.run { model.toTranslate }
            guard !lines.isEmpty else { return }
            let wishes = lines.enumerated().map { TranslationSession.Request(sourceText: $1.words, clientIdentifier: String($0)) }
            do {
                // They come one after the other, so the first ones are there at once.
                for try await answer in session.translate(batch: wishes) {
                    guard let place = answer.clientIdentifier.flatMap({ Int($0) }), lines.indices.contains(place) else { continue }
                    let old = lines[place]
                    let line = Line(start: old.start, end: old.end, spoken: old.spoken, words: answer.targetText)
                    await MainActor.run { model.hear(translated: line) }
                }
            } catch {
                if !Task.isCancelled { await MainActor.run { model.failTranslating() } }
            }
        }
    }
}

// MARK: Finding a word

/// Opens the search inside the video.
struct TalkCard: View {
    @State private var isOpen = false
    @Environment(\.roomBelow) private var room
    @Environment(\.palette) private var palette

    var body: some View {
        Button { isOpen = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "text.magnifyingglass").font(.system(size: 18, weight: .semibold)).foregroundStyle(palette[.primary])
                Text("Search inside this video").font(.label).foregroundStyle(palette[.onSurface])
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(palette[.outline])
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(palette[.surfaceContainer], in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(Soft(scale: 0.985))
        .onChange(of: PlayerModel.shared.hasPanel) { _, hasPanel in if hasPanel { isOpen = false } }
        .sheet(isPresented: $isOpen) {
            TalkSheet()
                .themed()
                .belowVideo(room)
        }
        // Full screen
        .onChange(of: room) { if room < 0 { isOpen = false } }
        // The video can be made small while it is open.
        .onChange(of: PlayerModel.shared.isOpen) { _, isBig in if !isBig { isOpen = false } }
    }
}

private struct TalkSheet: View {
    @State private var model = PlayerModel.shared
    @State private var lines: [Line] = []
    @State private var isLoading = true
    @State private var wanted = ""
    @Environment(\.palette) private var palette
    @Environment(\.isGlass) private var isGlass

    private var found: [Line] { wanted.isEmpty ? lines : lines.filter { $0.words.replacingOccurrences(of: "\n", with: " ").localizedStandardContains(wanted) } }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").foregroundStyle(palette[.onSurfaceVariant])
                TextField("Find a word", text: $wanted)
                    .font(.words)
                    .foregroundStyle(palette[.onSurface])
                    .autocorrectionDisabled()
                if !wanted.isEmpty {
                    Text("\(found.count)").font(.label.monospacedDigit()).foregroundStyle(palette[.primary])
                    Button { wanted = "" } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 36, height: 36) }
                        .foregroundStyle(palette[.onSurfaceVariant])
                        .buttonStyle(Soft(scale: 0.8))
                        .accessibilityLabel("Empty the search")
                }
            }
            .padding(.leading, 18)
            .padding(.trailing, 8)
            .frame(height: 50)
            .background(isGlass ? Color.primary.opacity(0.08) : palette[.surfaceHighest], in: Capsule())
            .padding(.horizontal, 20)
            if lines.isEmpty {
                Group {
                    if isLoading { Loader() } else { Text("This video has no captions to search in.").font(.words).foregroundStyle(palette[.onSurfaceVariant]) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(found, id: \.start) { line in row(line) }
                        if found.isEmpty { Text("Nobody says that.").font(.words).foregroundStyle(palette[.onSurfaceVariant]).padding(20) }
                    }
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.immediately)
            }
        }
        .padding(.top, 28)
        .sheetPaper(palette[.surfaceContainer])
        .task(id: model.item?.id) {
            // The words of the video before this one lead to wrong places.
            (lines, isLoading) = ([], true)
            let new = await model.talk()
            guard !Task.isCancelled else { return }
            (lines, isLoading) = (new, false)
        }
    }

    private func row(_ line: Line) -> some View {
        Button { model.seek(to: line.start) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(clock(line.start)).font(.small.monospacedDigit()).foregroundStyle(palette[.primary]).frame(width: 56, alignment: .leading)
                Text(marked(line.words)).font(.words).foregroundStyle(palette[.onSurface]).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .buttonStyle(Soft(scale: 0.985))
    }

    private func marked(_ words: String) -> AttributedString {
        var text = AttributedString(words.replacingOccurrences(of: "\n", with: " "))
        if !wanted.isEmpty, let place = text.range(of: wanted, options: [.caseInsensitive, .diacriticInsensitive]) {
            text[place].foregroundColor = palette[.primary]
            text[place].font = .google(15, .bold)
        }
        return text
    }
}

// MARK: Recap

/// "Where was I?", written by the model that is on newer iPhones. Nothing leaves the phone.
@MainActor
enum Recap {
    static var isPossible: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    static func write(_ lines: [Line], until seconds: Double, title: String) async -> String? {
        #if canImport(FoundationModels)
        guard #available(iOS 26, *) else { return nil }
        let said = lines.filter { $0.start < seconds }.map { $0.words.replacingOccurrences(of: "\n", with: " ") }.joined(separator: " ")
        // The model only takes a few pages, and what came last matters most.
        // Japanese, Chinese and Korean take about three times the room for each letter.
        let isDense = said.unicodeScalars.suffix(400).filter { $0.value > 0x2E80 }.count > 120
        let part = String(said.suffix(isDense ? 2300 : 7000))
        guard part.count > (isDense ? 70 : 200) else { return nil }
        let language = Locale.current.localizedString(forLanguageCode: Locale.preferredLanguages.first ?? "en") ?? "English"
        let session = LanguageModelSession(instructions: """
            You help someone go on with a video they stopped. From the captions, say what it was about so far, \
            in at most three short sentences, in \(language). Only use what the captions say. No introduction.
            """)
        return try? await session.respond(to: "Title: \(title)\nCaptions until they stopped:\n\(part)").content
        #else
        return nil
        #endif
    }
}

struct RecapCard: View {
    @State private var model = PlayerModel.shared
    @State private var isWriting = false
    @Environment(\.palette) private var palette

    var body: some View {
        if let place = model.resumed, !model.isRecapClosed {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Where was I?", systemImage: "sparkles").font(.label).foregroundStyle(palette[.primary])
                    Spacer()
                    Button { withAnimation(Motion.spatial) { model.isRecapClosed = true } } label: { Image(systemName: "xmark") }
                        .rtButton(look: .plain, height: 32, icon: true)
                        .accessibilityLabel("Close")
                }
                if let words = model.recap {
                    Text(words).font(.words).foregroundStyle(palette[.onSurface]).textSelection(.enabled)
                } else {
                    Text("You stopped at \(clock(place)). Get a short recap of what came before.")
                        .font(.words)
                        .foregroundStyle(palette[.onSurfaceVariant])
                    Button { write(until: place) } label: { if isWriting { Loader(size: 24) } else { Text("Recap") } }
                        .rtButton()
                        .disabled(isWriting)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(palette[.surfaceContainer], in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func write(until place: Double) {
        guard let item = model.item else { return }
        isWriting = true
        Task {
            let lines = await model.talk()
            let recap = await Recap.write(lines, until: place, title: item.title)
            withAnimation(Motion.spatial) {
                guard model.item?.id == item.id else { return isWriting = false }
                model.recap = recap ?? said("That didn't work for this video. It may have no captions, or your iPhone's model is busy.")
                isWriting = false
            }
        }
    }
}
