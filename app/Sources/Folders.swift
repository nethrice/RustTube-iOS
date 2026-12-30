// Folders for subscriptions. YouTube has nothing like it, so they are on this phone only.

import SwiftUI

/// All, the folders, and a button for a new one.
struct FolderChips: View {
    @Binding var chosen: UUID?
    @State private var features = Features.shared
    @State private var edited: Features.Folder?
    @Environment(\.palette) private var palette

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if !features.folders.isEmpty {
                    Chip(words: said("All"), isOn: chosen == nil) { chosen = nil }
                    ForEach(features.folders) { folder in
                        Chip(words: folder.name, isOn: chosen == folder.id) {
                            // A second tap opens it for changes.
                            if chosen == folder.id { edited = folder } else { chosen = folder.id }
                        }
                        .contextMenu {
                            Button("Change", systemImage: "pencil") { edited = folder }
                            Button("Delete", systemImage: "trash", role: .destructive) { features.folders.removeAll { $0.id == folder.id } }
                        }
                    }
                }
                Button { edited = Features.Folder() } label: { Label("New folder", systemImage: "folder.badge.plus") }
                    .rtButton(height: 36)
            }
            .glassGroup(8)
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .sheet(item: $edited) { folder in
            FolderSheet(folder: folder) { chosen = $0 }.themed().presentationCornerRadius(32)
        }
        .onChange(of: features.folders) { if let chosen, !features.folders.contains(where: { $0.id == chosen }) { self.chosen = nil } }
    }
}

private struct FolderSheet: View {
    @State var folder: Features.Folder
    var saved: (UUID) -> Void
    @State private var channels: [Channel] = []
    @State private var problem: String?
    @State private var isLoading = true
    @State private var wanted = ""
    @FocusState private var isNaming: Bool
    @Environment(\.palette) private var palette
    @Environment(\.isGlass) private var isGlass
    @Environment(\.dismiss) private var dismiss

    private var isNew: Bool { !Features.shared.folders.contains { $0.id == folder.id } }
    private var name: String { folder.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var found: [Channel] { wanted.isEmpty ? channels : channels.filter { $0.name.localizedStandardContains(wanted) } }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text(isNew ? "New folder" : "Change folder").font(.title1).foregroundStyle(palette[.onSurface]).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Save") { save() }.rtButton(look: .filled).disabled(name.isEmpty || folder.channels.isEmpty)
            }
            field("Name, like Gaming", $folder.name).focused($isNaming)
            if channels.count > 12 { field("Find a channel", $wanted) }
            if channels.isEmpty {
                Waiting(problem: isLoading ? nil : problem ?? "No subscribed channels found.") { Task { await load() } }
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(found, id: \.self) { channel in row(channel) }
                        if isLoading { Loader(size: 32).padding() }
                    }
                    .padding(.bottom, 20)
                }
                .scrollDismissesKeyboard(.immediately)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .sheetPaper(palette[.surfaceContainer])
        .task {
            if isNew { isNaming = true }
            await load()
        }
    }

    private func field(_ hint: String, _ words: Binding<String>) -> some View {
        TextField(said(hint), text: words)
            .font(.words)
            .foregroundStyle(palette[.onSurface])
            .autocorrectionDisabled()
            .padding(.horizontal, 18)
            .frame(height: 50)
            .background(isGlass ? Color.primary.opacity(0.08) : palette[.surfaceHighest], in: Capsule())
    }

    private func row(_ channel: Channel) -> some View {
        let isIn = folder.channels.contains { $0.isSame(as: channel) }
        return Button {
            if isIn { folder.channels.removeAll { $0.isSame(as: channel) } } else { folder.channels.append(channel) }
        } label: {
            HStack(spacing: 14) {
                Avatar(channel: channel)
                Text(channel.name).font(.words).foregroundStyle(palette[.onSurface]).lineLimit(1)
                Spacer()
                Image(systemName: isIn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24))
                    .foregroundStyle(isIn ? palette[.primary] : palette[.outline])
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(Soft(scale: 0.985))
        .sensoryFeedback(.selection, trigger: isIn)
        .accessibilityAddTraits(isIn ? .isSelected : [])
    }

    private func save() {
        folder.name = name
        if let place = Features.shared.folders.firstIndex(where: { $0.id == folder.id }) {
            Features.shared.folders[place] = folder
        } else {
            Features.shared.folders.append(folder)
        }
        saved(folder.id)
        dismiss()
    }

    /// Page after page: someone with 300 subscriptions wants to see all of them.
    private func load() async {
        isLoading = true
        defer { isLoading = false }
        // Also those someone isn't subscribed to anymore, or nobody could take them out.
        if channels.isEmpty { channels = folder.channels }
        do {
            let key = try await Account.shared.key()
            var feed = try await YouTube.shared.mine("channels", key: key)
            for _ in 0..<30 {
                add(feed)
                guard let more = feed.more, !Task.isCancelled else { break }
                feed = try await YouTube.shared.more(more, kind: "minemore", key: key)
            }
        } catch {
            problem = error.localizedDescription
        }
    }

    private func add(_ feed: Feed) {
        for item in feed.blocks.flatMap(\.items) where item.kind == .channel {
            let channel = item.channel ?? Channel(name: item.title, id: item.id, avatar: item.thumbnail, verified: false)
            if !channels.contains(where: { $0.isSame(as: channel) }) { channels.append(channel) }
        }
    }
}
