// Sign in's handle field, with Bluesky's handles offered as one is typed
// (docs/ios/port/11-screens-home-checkin.md §11.1; `src/screens/auth/
// HandleField.jsx`). The field keeps focus throughout: a press takes a handle,
// and on a keyboard ↓ and ↑ move through the list, Return takes one and Esc
// puts it away. Which row they are on, and what is said, is TrackerKit's
// `HandleSuggestions`.
//
// The list stands under the field in the page, where the web floats it over:
// the page scrolls to it above the keyboard, and VoiceOver reads it next.

import SwiftUI
import TrackerKit

struct HandleField: View {
    @Binding var text: String
    /// What is wrong with the handle, said under it.
    let error: String?
    let focus: FocusState<Bool>.Binding
    /// Return, with no suggestion picked out.
    let onSubmit: () -> Void

    @State private var list = HandleSuggestions()
    @State private var search: ActorSearch.Search?
    /// The last thing said of the list: the same words aren't said twice running.
    @State private var said = ""
    @Environment(\.services) private var services

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ConceptField(label: "Your handle", text: $text, prompt: "you.bsky.social", error: error, focus: focus)
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.emailAddress)
                .submitLabel(.go)
                .onSubmit { if !take(.enter) { onSubmit() } }
                .onKeyPress(keys: [.downArrow, .upArrow, .escape, .tab]) { press in
                    take(Self.key(press.key)) ? .handled : .ignored
                }
            if list.isShown { suggestions.transition(.opacity) }
        }
        .animation(Motion.fade, value: list.isShown)
        .onChange(of: text) { if let next = list.type(text) { search = next } }
        .onChange(of: focus.wrappedValue) { _, isFocused in list.focus(isFocused) }
        .task(id: search) { await find() }
        .task(id: list.announcement) { await say() }
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(list.results.enumerated()), id: \.element.did) { index, actor in
                Button { pick(actor) } label: { Suggestion(actor: actor) }
                    .buttonStyle(SuggestionStyle(isActive: list.active == index))
            }
        }
        .padding(6)
        .background(Palette.surface, in: .rounded(Radius.field))
        .innerRing(Palette.line, in: .rounded(Radius.field))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Suggested handles"))
    }

    // MARK: The list

    /// Whether the list had a use for the key.
    private func take(_ key: HandleSuggestions.Key?) -> Bool {
        guard let key else { return false }
        switch list.press(key) {
        case .ignored: return false
        case .handled: return true
        case .pick(let actor):
            pick(actor)
            return true
        }
    }

    private static func key(_ key: KeyEquivalent) -> HandleSuggestions.Key? {
        switch key {
        case .downArrow: .down
        case .upArrow: .up
        case .escape: .escape
        case .tab: .tab
        default: nil
        }
    }

    private func pick(_ actor: ActorSummary) {
        guard let handle = list.pick(actor) else { return }
        text = handle
        focus.wrappedValue = true
        said = HandleSuggestions.pickedWords(handle)
        AccessibilityNotification.Announcement(said).post()
    }

    private func find() async {
        guard let search, let bsky = services?.bsky else { return }
        do { try await Task.sleep(for: ActorSearch.delay) } catch { return }
        guard list.search.isWanted(search) else { return }
        let people = await bsky.searchActorsTypeahead(search.query, limit: search.limit)
        guard !Task.isCancelled else { return }
        list.answered(search, people)
    }

    private func say() async {
        guard let words = list.announcement, words != said else { return }
        do { try await Task.sleep(for: HandleSuggestions.announceDelay) } catch { return }
        said = words
        if !words.isEmpty { AccessibilityNotification.Announcement(words).post() }
    }
}

private struct Suggestion: View {
    let actor: ActorSummary
    @Environment(\.isActiveSuggestion) private var isActive

    var body: some View {
        let name = actor.displayName.isEmpty ? actor.handle : actor.displayName
        HStack(spacing: Space.s3) {
            Avatar(name: name, size: .s36, imageURL: actor.avatar.isEmpty ? nil : URL(string: actor.avatar))
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: name).type(.rowSm, weight: isActive ? .heavy : .bold)
                if !actor.displayName.isEmpty {
                    Text(verbatim: "@\(actor.handle)").type(.caption, weight: .medium).foregroundStyle(Palette.dim)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The row the arrows are on has the ink ring too, since its fill alone is
/// too faint to go by.
private struct SuggestionStyle: ButtonStyle {
    let isActive: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.segment)
        configuration.label
            .environment(\.isActiveSuggestion, isActive)
            .foregroundStyle(Palette.ink)
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .frame(minHeight: Size.target)
            .background(isActive ? Palette.fillOn : configuration.isPressed ? Palette.fill : .clear, in: shape)
            .innerRing(isActive ? Palette.ink : .clear, width: 2, in: shape)
            .contentShape(shape)
            .hoverEffect(.highlight)
            .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

extension EnvironmentValues {
    @Entry fileprivate var isActiveSuggestion = false
}
