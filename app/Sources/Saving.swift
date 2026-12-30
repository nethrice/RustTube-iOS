// Saving videos: "Watch later" with one tap, and a sheet with the playlists of the account.

import Observation
import SwiftUI

@MainActor @Observable
final class Saving {
    static let shared = Saving()

    /// The video the sheet is open for.
    var item: Item?
    private(set) var lists: [Save] = []
    private(set) var problem: String?
    private(set) var notice: Notice?
    @ObservationIgnored private var asking: Task<Void, Never>?

    /// Tells for a moment what happened, where there is no sheet to show it.
    struct Notice: Equatable {
        var words: String
        var icon: String
        var id = UUID()
    }

    func open(_ item: Item) {
        // iOS shows one sheet at a time.
        withAnimation(Motion.spatial) { PlayerModel.shared.hasPanel = false }
        self.item = item
        lists = []
        load()
    }

    func load() {
        guard let video = item?.id else { return }
        problem = nil
        asking?.cancel()
        asking = Task {
            do {
                var all = try await YouTube.shared.saves(of: video, key: Account.shared.key())
                guard !Task.isCancelled, item?.id == video else { return }
                // Every account has this one, also when YouTube leaves it out.
                if let place = all.firstIndex(where: { $0.id == Item.watchLater.id }) {
                    all.insert(all.remove(at: place), at: 0)
                } else {
                    all.insert(Save(id: Item.watchLater.id, title: Item.watchLater.title, has: false), at: 0)
                }
                withAnimation(Motion.effect) { lists = all }
            } catch {
                if !Task.isCancelled, item?.id == video { problem = error.localizedDescription }
            }
        }
    }

    /// Shows it at once, and takes it back if YouTube says no.
    func set(_ list: Save, _ on: Bool) {
        guard let video = item?.id else { return }
        problem = nil
        mark(list.id, on)
        Task {
            do {
                try await YouTube.shared.save(video, in: list.id, on, key: Account.shared.key())
            } catch {
                // The sheet is closed already, but it must not look as if it had worked.
                guard item?.id == video else { return tell(error.localizedDescription, "exclamationmark.triangle") }
                mark(list.id, !on)
                problem = error.localizedDescription
            }
        }
    }

    private func mark(_ id: String, _ has: Bool) {
        guard let place = lists.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(Motion.spatialFast) { lists[place].has = has }
    }

    func later(_ item: Item) {
        Task {
            do {
                try await YouTube.shared.save(item.id, in: Item.watchLater.id, true, key: Account.shared.key())
                tell(said("Saved to Watch later"), "checkmark")
            } catch {
                tell(error.localizedDescription, "exclamationmark.triangle")
            }
        }
    }

    private func tell(_ words: String, _ icon: String) {
        let new = Notice(words: words, icon: icon)
        withAnimation(Motion.spatial) { notice = new }
        UIAccessibility.post(notification: .announcement, argument: words)
        Task {
            try? await Task.sleep(for: .seconds(2.4))
            if notice == new { withAnimation(Motion.spatial) { notice = nil } }
        }
    }
}

struct SaveSheet: View {
    var item: Item
    @State private var saving = Saving.shared
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Save to").font(.title1).foregroundStyle(palette[.onSurface]).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done") { dismiss() }.rtButton()
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 10)
            if saving.lists.isEmpty {
                Waiting(problem: saving.problem) { saving.load() }
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let problem = saving.problem { Text(said(problem)).font(.small).foregroundStyle(palette[.onSurfaceVariant]).padding(.horizontal, 16) }
                        Rows(title: nil) { ForEach(Array(saving.lists.enumerated()), id: \.element.id) { place, list in row(list).rises(place) } }
                    }
                    .padding(16)
                }
            }
        }
        .sheetPaper(palette[.surfaceContainer])
    }

    private func row(_ list: Save) -> some View {
        Button { saving.set(list, !list.has) } label: {
            HStack(spacing: 16) {
                Image(systemName: list.id == Item.watchLater.id ? "clock" : "list.bullet").font(.system(size: 18)).foregroundStyle(palette[.primary]).frame(width: 26)
                Text(list.title).font(.title2).foregroundStyle(palette[.onSurface]).lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: list.has ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24))
                    .foregroundStyle(palette[list.has ? .primary : .outline])
                    .contentTransition(.symbolEffect(.replace))
            }
            .row(palette)
        }
        .buttonStyle(Soft(scale: 0.985))
        .sensoryFeedback(.impact, trigger: list.has)
        .accessibilityAddTraits(list.has ? .isSelected : [])
    }
}

struct SaveNotice: View {
    @State private var saving = Saving.shared
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            if let notice = saving.notice {
                Label(notice.words, systemImage: notice.icon)
                    .font(.label)
                    .foregroundStyle(palette[.inverseOnSurface])
                    .padding(.horizontal, 18)
                    .padding(.vertical, 13)
                    .background(palette[.inverseSurface], in: Capsule())
                    .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
                    .padding(.horizontal, 24)
                    .id(notice.id)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .allowsHitTesting(false)
    }
}
