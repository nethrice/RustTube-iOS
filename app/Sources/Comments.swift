// Comments below a video or a Short: reading, answers, sorting and writing one.

import Observation
import SwiftUI

@MainActor @Observable
final class CommentsModel {
    /// The answers to one comment.
    struct Replies {
        var items: [Comment] = []
        var more: String?
        var isLoading = false
    }

    let video: String
    private(set) var count: String?
    private(set) var sorts: [CommentSort] = []
    private(set) var items: [Comment] = []
    private(set) var problem: String?
    private(set) var replies: [String: Replies] = [:]
    private(set) var isSending = false
    private(set) var sendingProblem: String?
    private(set) var token: String?
    @ObservationIgnored private var isLoading = false
    private(set) var hasMore = true

    init(video: String, token: String) {
        self.video = video
        self.token = token
    }

    func more() {
        guard !isLoading, let token else { return }
        isLoading = true
        problem = nil
        Task {
            do {
                let new = try await YouTube.shared.comments(token)
                // Sorted anew meanwhile
                guard self.token == token else { return }
                count = new.count ?? count
                if !new.sorts.isEmpty { sorts = new.sorts }
                let known = Set(items.map(\.id))
                items += new.items.filter { !known.contains($0.id) }
                self.token = new.more
                hasMore = new.more != nil
            } catch {
                if self.token == token { problem = error.localizedDescription }
            }
            isLoading = false
        }
    }

    func sort(_ way: CommentSort) {
        for place in sorts.indices { sorts[place].chosen = sorts[place].name == way.name }
        (items, replies, token, hasMore, isLoading) = ([], [:], way.token, true, false)
        more()
    }

    /// The first call opens the answers, later ones load the rest.
    func moreReplies(to comment: Comment) {
        let known = replies[comment.id]
        guard known?.isLoading != true, let token = known == nil ? comment.more : known?.more else { return }
        replies[comment.id, default: Replies()].isLoading = true
        Task {
            let new = try? await YouTube.shared.comments(token)
            withAnimation(Motion.spatial) {
                guard replies[comment.id] != nil else { return }
                replies[comment.id]?.items += new?.items ?? []
                // After a mistake the same can be tried again.
                replies[comment.id]?.more = new == nil ? token : new?.more
                replies[comment.id]?.isLoading = false
            }
        }
    }

    func closeReplies(to comment: Comment) { withAnimation(Motion.spatial) { replies[comment.id] = nil } }

    /// Whether it worked. What was written stays in the field if not.
    func send(_ text: String) async -> Bool {
        isSending = true
        sendingProblem = nil
        defer { isSending = false }
        do {
            try await YouTube.shared.comment(on: video, text, key: Account.shared.key())
            let mine = Comment(id: UUID().uuidString, author: said("You"), channel: nil, avatar: nil, text: text, age: said("Just now"), likes: nil, replies: nil, more: nil, pinned: false, creator: false, verified: false)
            withAnimation(Motion.spatial) { items.insert(mine, at: 0) }
            return true
        } catch {
            sendingProblem = error.localizedDescription
            return false
        }
    }
}

/// Opens the comments. Only there when the video has some.
struct CommentsCard: View {
    var video: String
    var token: String
    @State private var isOpen = false
    @Environment(\.roomBelow) private var room
    @Environment(\.palette) private var palette

    var body: some View {
        Button { isOpen = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "text.bubble").font(.system(size: 18, weight: .semibold)).foregroundStyle(palette[.primary])
                Text("Comments").font(.label).foregroundStyle(palette[.onSurface])
                Spacer()
                Image(systemName: "chevron.up").font(.system(size: 13, weight: .bold)).foregroundStyle(palette[.outline])
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52)
            .card(palette[.surfaceContainer], in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(Soft(scale: 0.985))
        .commentsSheet($isOpen, video: video, token: token, room: room)
        // Full screen
        .onChange(of: room) { if room < 0 { isOpen = false } }
        // The video can be made small while they are open.
        .onChange(of: PlayerModel.shared.isOpen) { _, isBig in if !isBig { isOpen = false } }
        // iOS shows one sheet at a time.
        .onChange(of: PlayerModel.shared.hasPanel) { _, hasPanel in if hasPanel { isOpen = false } }
    }
}

extension View {
    func commentsSheet(_ isOpen: Binding<Bool>, video: String, token: String?, room: CGFloat = 0) -> some View {
        sheet(isPresented: isOpen) {
            if let token {
                CommentsSheet(video: video, token: token)
                    .themed()
                    .belowVideo(room)
            }
        }
    }
}

/// What was written and not sent, until the app ends.
@MainActor private enum Drafts { static var all: [String: String] = [:] }

private struct CommentsSheet: View {
    @State private var model: CommentsModel
    @State private var account = Account.shared
    @State private var text = ""
    @FocusState private var isWriting: Bool
    @Environment(\.palette) private var palette
    @Environment(\.isGlass) private var isGlass
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    init(video: String, token: String) {
        _model = State(initialValue: CommentsModel(video: video, token: token))
        _text = State(initialValue: Drafts.all[video] ?? "")
    }

    var body: some View {
        VStack(spacing: 0) {
            head
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    ForEach(model.items) { comment in
                        VStack(alignment: .leading, spacing: 14) {
                            CommentRow(comment: comment, open: open)
                            replies(to: comment).padding(.leading, 52)
                        }
                        .onAppear { if comment.id == model.items.last?.id { model.more() } }
                    }
                    if let problem = model.problem {
                        Waiting(problem: problem) { model.more() }
                    } else if model.hasMore {
                        Loader(size: 36).frame(maxWidth: .infinity).padding(.vertical, model.items.isEmpty ? 60 : 8)
                            // Asks by itself, too: a part can have nothing new in it.
                            .onAppear { model.more() }.id(model.token)
                    } else if model.items.isEmpty {
                        Text("No comments yet.").font(.words).foregroundStyle(palette[.onSurfaceVariant]).frame(maxWidth: .infinity).padding(40)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            writing
        }
        .sheetPaper(palette[.surfaceContainer])
        .task { if model.items.isEmpty { model.more() } }
        .onChange(of: text) { Drafts.all[model.video] = text.isEmpty ? nil : text }
        // Whoever is writing doesn't want the next video yet.
        .onChange(of: PlayerModel.shared.upNext?.id) { if !text.isEmpty { PlayerModel.shared.stayHere() } }
    }

    private var head: some View {
        HStack(spacing: 8) {
            Text(model.count ?? said("Comments")).font(.title1).foregroundStyle(palette[.onSurface]).accessibilityAddTraits(.isHeader)
            Spacer()
            ForEach(model.sorts, id: \.name) { way in Chip(words: way.name, isOn: way.chosen) { if !way.chosen { model.sort(way) } } }
        }
        .glassGroup(8)
        .padding(.horizontal, 16)
        .padding(.top, 24)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private func replies(to comment: Comment) -> some View {
        if let open = model.replies[comment.id] {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(open.items) { CommentRow(comment: $0, size: 28, open: self.open) }
                if open.isLoading {
                    Loader(size: 24)
                } else {
                    HStack(spacing: 18) {
                        if open.more != nil { link("More replies") { model.moreReplies(to: comment) } }
                        link("Hide replies") { model.closeReplies(to: comment) }
                    }
                }
            }
        } else if comment.more != nil {
            link(comment.replies.map { $0 == "1" ? said("1 reply") : String(localized: "\($0) replies") } ?? "Replies") { model.moreReplies(to: comment) }
        }
    }

    private func link(_ words: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(said(words)).font(.label).foregroundStyle(palette[.primary]).frame(minHeight: 32) }.buttonStyle(Soft())
    }

    /// The channel of whoever wrote it.
    private func open(_ comment: Comment) {
        guard let id = comment.channel else { return }
        dismiss()
        PlayerModel.shared.isOpen = false
        Router.shared.show(.channel(Channel(name: comment.author, id: id, avatar: comment.avatar, verified: comment.verified)))
    }

    @ViewBuilder
    private var writing: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let problem = model.sendingProblem {
                HStack {
                    Text(said(problem)).font(.small).foregroundStyle(palette[.onSurfaceVariant])
                    Spacer()
                    link("Copy, open YouTube") {
                        UIPasteboard.general.string = text
                        if let url = URL(string: "https://www.youtube.com/watch?v=\(model.video)") { openURL(url) }
                    }
                }
            }
            if account.isSignedIn {
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("Add a public comment", text: $text, axis: .vertical)
                        .font(.words)
                        .foregroundStyle(palette[.onSurface])
                        .lineLimit(1...5)
                        .focused($isWriting)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 13)
                        // The sheet is glass already, and glass on glass shows nothing.
                        .background(isGlass ? Color.primary.opacity(0.08) : palette[.surfaceHighest], in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    Button {
                        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        Task {
                            if await model.send(words) {
                                // Also when the sheet is closed already
                                Drafts.all[model.video] = nil
                                text = ""
                                isWriting = false
                            }
                        }
                    } label: {
                        if model.isSending { Loader(size: 22) } else { Image(systemName: "arrow.up") }
                    }
                    .rtButton(look: .filled, height: 48, icon: true)
                    .disabled(model.isSending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Send")
                }
            } else {
                Text("Sign in under You to write a comment.").font(.small).foregroundStyle(palette[.onSurfaceVariant])
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CommentRow: View {
    var comment: Comment
    var size: CGFloat = 40
    var open: (Comment) -> Void
    @State private var isUnfolded = false
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button { open(comment) } label: {
                Avatar(channel: Channel(name: comment.author.replacingOccurrences(of: "@", with: ""), id: comment.channel, avatar: comment.avatar, verified: false), size: size)
            }
            .buttonStyle(Soft())
            .disabled(comment.channel == nil)
            .accessibilityLabel(comment.author)
            VStack(alignment: .leading, spacing: 4) {
                if comment.pinned { Label("Pinned", systemImage: "pin.fill").font(.small).foregroundStyle(palette[.onSurfaceVariant]) }
                HStack(spacing: 6) {
                    Text(comment.author)
                        .font(.google(13, .semibold, like: .caption))
                        .foregroundStyle(comment.creator ? palette[.onPrimary] : palette[.onSurface])
                        .padding(.horizontal, comment.creator ? 8 : 0)
                        .padding(.vertical, comment.creator ? 2 : 0)
                        .background(comment.creator ? palette[.primary] : .clear, in: Capsule())
                    if let age = comment.age { Text(age).font(.small).foregroundStyle(palette[.onSurfaceVariant]) }
                }
                .lineLimit(1)
                Text(comment.text)
                    .font(.words)
                    .foregroundStyle(palette[.onSurface])
                    .lineLimit(isUnfolded ? nil : 6)
                    .onTapGesture { withAnimation(Motion.spatial) { isUnfolded.toggle() } }
                if let likes = comment.likes {
                    Label(likes, systemImage: "hand.thumbsup").font(.small).foregroundStyle(palette[.onSurfaceVariant]).padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contextMenu { Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = comment.text } }
    }
}
