// Pick an emoji (web D-37; docs/ios/port/12-screens-trackers.md §10.4.1 "Pick an
// emoji"; the web's `EmojiSheet.jsx`): a tracker's emoji, from every emoji
// there is. The search and the nine groups stay put over the grid. With
// nothing typed the grid is "Suggested for <name>" and then the open group;
// typing searches every emoji by its name and keywords. A press chooses, and
// "Use 🎸" takes it. What it holds and says is TrackerKit's `EmojiPick` and
// `EmojiPickerWords`.

import SwiftUI
import TrackerKit

struct EmojiSheet: View {
    /// The tracker's name, for the suggestions.
    let name: String
    let onPick: (String) -> Void
    @State private var pick: EmojiPick
    @Environment(\.dismiss) private var dismiss

    /// - Parameter value: The emoji now held, `""` for none.
    init(value: String, name: String, onPick: @escaping (String) -> Void) {
        self.name = name
        self.onPick = onPick
        _pick = State(initialValue: EmojiPick(value: value))
    }

    var body: some View {
        SheetScaffold(title: EmojiPickerWords.title, escapeCloses: false, onClose: { dismiss() }) {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    cells
                        // The same height while a search narrows it.
                        .frame(maxWidth: .infinity, minHeight: 300, alignment: .topLeading)
                } header: {
                    tools
                }
            }
        } footer: {
            Button("Cancel") { dismiss() }
                .buttonStyle(.concept(.secondary))
                .keyboardShortcut(.cancelAction)
            Button(pick.useWords, action: use)
                .buttonStyle(.concept(.primary, full: true))
                .disabled(!pick.canUse)
        }
    }

    // MARK: The search and the groups

    private var tools: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            ConceptSearchField(label: EmojiPickerWords.search, text: $pick.query, prompt: EmojiPickerWords.search, onClear: {})
                .submitLabel(.search)
                // Return takes the search's first answer; again, it uses it.
                .onSubmit { if pick.submitSearch() { use() } }
            if !pick.isSearching { groups }
        }
        .padding(.bottom, Space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
    }

    private var groups: some View {
        let all = EmojiCatalog.categories
        return HStack(spacing: 2) {
            ForEach(all) { category in
                let isOpen = category.id == pick.group
                Button { pick.group = category.id } label: {
                    EmojiView(category.icon, size: 20, scales: false)
                        .frame(maxWidth: 56, minHeight: Size.target)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(EmojiGroupStyle(isOpen: isOpen))
                .accessibilityLabel(Text(verbatim: category.label))
                .accessibilityAddTraits(isOpen ? .isSelected : [])
                .help(Text(verbatim: category.label))
            }
        }
        .rovingChoice(count: all.count, selected: all.firstIndex { $0.id == pick.group }, choose: { pick.group = all[$0].id })
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: EmojiPickerWords.groups))
    }

    // MARK: The grid

    @ViewBuilder private var cells: some View {
        let suggested = pick.suggested(for: name)
        let list = pick.isSearching ? pick.found.emojis : suggested + pick.inGroup
        // The first of two alike is the chosen one, as the web marks it.
        let pickedAt = list.firstIndex { $0 == pick.picked }
        VStack(alignment: .leading, spacing: 0) {
            if !pick.note.isEmpty {
                Text(verbatim: pick.note)
                    .type(.body)
                    .foregroundStyle(Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.s1)
                    .padding(.bottom, Space.s3)
                    .saysOnAppear(pick.note)
            }
            VStack(alignment: .leading, spacing: Space.s4) {
                if pick.isSearching {
                    if !list.isEmpty { grid(list, from: 0, pickedAt: pickedAt) }
                } else {
                    if !suggested.isEmpty {
                        section(EmojiPickerWords.suggestedHeading(name), suggested, from: 0, pickedAt: pickedAt)
                    }
                    section(pick.groupLabel, pick.inGroup, from: suggested.count, pickedAt: pickedAt)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: EmojiPickerWords.grid))
        }
    }

    private func section(_ heading: String, _ emojis: [String], from start: Int, pickedAt: Int?) -> some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            Text(verbatim: heading)
                .type(.caption, weight: .bold)
                .foregroundStyle(Palette.dim)
                .padding(.horizontal, Space.s1)
                .heading(3)
            grid(emojis, from: start, pickedAt: pickedAt)
        }
    }

    private func grid(_ emojis: [String], from start: Int, pickedAt: Int?) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Size.target), spacing: 2)], spacing: 2) {
            ForEach(Array(emojis.enumerated()), id: \.offset) { index, emoji in
                let isPicked = start + index == pickedAt
                Button { pick.picked = emoji } label: {
                    EmojiView(emoji, size: 26, scales: false, spoken: true)
                        .frame(maxWidth: .infinity, minHeight: Size.target)
                }
                .buttonStyle(EmojiCellStyle(isPicked: isPicked))
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
        }
    }

    private func use() {
        guard pick.canUse else { return }
        onPick(pick.picked)
        dismiss()
    }
}

/// One of the nine groups: the open one on the fill, over a 2-point ink line.
private struct EmojiGroupStyle: ButtonStyle {
    let isOpen: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.segment)
        configuration.label
            .background(isOpen ? Palette.fill : .clear, in: shape)
            .overlay(alignment: .bottom) {
                Rectangle().fill(isOpen ? Palette.ink : .clear).frame(height: 2).padding(.horizontal, 1)
            }
            .clipShape(shape)
            .contentShape(shape)
            .pressState(configuration.isPressed, in: shape)
    }
}

/// One emoji: the chosen one on the fill, inside a 2-point ink ring.
private struct EmojiCellStyle: ButtonStyle {
    let isPicked: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.segment)
        configuration.label
            .background(isPicked ? Palette.fill : .clear, in: shape)
            .innerRing(isPicked ? Palette.ink : .clear, width: 2, in: shape)
            .contentShape(shape)
            .pressState(configuration.isPressed, in: shape)
    }
}

#Preview("Pick an emoji") {
    @Previewable @State var emoji = "🎸"
    @Previewable @State var isOpen = true
    Button("Emoji \(emoji)") { isOpen = true }
        .buttonStyle(.concept(.secondary))
        .sheet(isPresented: $isOpen) {
            EmojiSheet(value: emoji, name: "Guitar practice") { emoji = $0 }
        }
}
