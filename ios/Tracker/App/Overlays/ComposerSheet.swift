// The Bluesky composer (docs/ios/port/11-screens-home-checkin.md §2.9;
// `src/app/Composer.jsx`, no artboard): the message and how much room is left,
// who it mentions, the card Bluesky will draw under it, the one privacy
// sentence, and why Post waits when it does. Opened through `OverlayCenter`,
// which never brings it up during a check-in.
//
// A tracker's first post is offered here as a preview. Posting it says yes to
// the ones after; every other way out records nothing, so the next is offered
// again.

import SwiftUI
import TrackerKit

struct ComposerSheet: View {
    let payload: SharePayload
    /// It is still `OverlayCenter`'s: false once it was swiped away.
    let isOpen: () -> Bool
    let close: () -> Void
    @Environment(TrackerStore.self) private var store
    @Environment(AuthSession.self) private var auth
    @Environment(SyncStatus.self) private var sync
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.services) private var services
    @Environment(\.openURL) private var openURL
    @Environment(\.overlayHold) private var hold
    @State private var model: ComposerViewModel?

    var body: some View {
        ZStack {
            if let model { ComposerForm(model: model, isOpen: isOpen) }
        }
        .onChange(of: payload, initial: true) { _, payload in
            if let model { return model.open(payload) }
            guard let services else { return }
            model = hold.keep {
                ComposerViewModel(
                    payload, store: store, auth: auth, sync: sync, toasts: toasts, work: .live(services) { openURL($0) }, close: close)
            }
        }
    }
}

struct ComposerForm: View {
    let model: ComposerViewModel
    let isOpen: () -> Bool
    @Environment(\.hardwareKeyboard) private var hasKeyboard
    @Environment(\.layoutMode) private var layout
    @AccessibilityFocusState private var voiceOver: Place?

    private enum Place: Hashable {
        case message, post
        case mention(String)
    }

    var body: some View {
        let state = model.state, reading = model.reading
        SheetScaffold(
            title: ComposerState.title, description: state.detail(reading), closeDisabled: state.isPosting, escapeCloses: false,
            onClose: model.dismiss
        ) {
            VStack(alignment: .leading, spacing: Space.s4) {
                message
                if !state.mentions.isEmpty { mentions }
                if let card = state.payload.embed {
                    ComposerLinkCard(card: card, host: state.linkHost, image: URL(string: state.payload.ogImageUrl))
                }
                if !state.payload.link.isEmpty {
                    Button("Copy link", action: model.copyLink).buttonStyle(.concept(.secondary, size: .sm))
                }
                PrivacyNote(kind: .public) { Text(verbatim: state.privacy(reading)) }
                ReasonLine(words: state.reason(reading))
                ReasonLine(words: state.error)
            }
            .padding(.bottom, Space.s3)
        } footer: {
            let blocker = state.blocker(reading)
            Button(state.cancelLabel, action: model.dismiss)
                .buttonStyle(.concept(.secondary, waits: state.isPosting))
                .keyboardShortcut(.cancelAction)
            // Never disabled: it keeps focus while it posts and after it
            // failed, and reads why it waits.
            Button("Post", action: post)
                .buttonStyle(.concept(.primary, full: true, busy: state.isPosting, busyLabel: "Posting", waits: blocker != nil))
                .accessibilityHint(Text(verbatim: [state.overWords, state.reason(reading), state.error].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " ")))
                .accessibilityFocused($voiceOver, equals: .post)
        }
        .task(id: state.finding) { await model.findHandles() }
        // Why Post started to wait, once: the words don't change with each key.
        .onChange(of: ShareCompose.blockerAnnouncement(state.blocker(reading)), initial: true) { _, words in
            if !words.isEmpty { AccessibilityNotification.Announcement(words).post() }
        }
        .onChange(of: state.error) { _, words in
            if !words.isEmpty { AccessibilityNotification.Announcement(words).post() }
        }
        .onDisappear { if !isOpen() { model.dismiss() } }
    }

    private var message: some View {
        @Bindable var model = model
        return ConceptTextArea(
            label: "Message", text: $model.message, hint: model.state.budgetWords, error: model.state.overWords, minLines: 5,
            readOnly: model.state.isPosting,
            // With a keyboard there, typing adds to what is written; on a touch
            // screen the keys never rise by themselves.
            startsTyping: hasKeyboard && layout == .desktop
        )
        .accessibilityFocused($voiceOver, equals: .message)
    }

    private var mentions: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            FieldLabel("Mentions")
            FlowLayout {
                ForEach(model.state.mentions, id: \.did) { mention in
                    let words = ShareCompose.mentionWords(mention), did = mention.did ?? ""
                    RemovableChip(
                        words.text, removeLabel: words.remove, quiet: mention.status != .ok, removeDisabled: model.state.isPosting
                    ) { remove(did) }
                    .accessibilityFocused($voiceOver, equals: .mention(did))
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: "Mentions"))
        }
    }

    /// The chip takes its button with it, so VoiceOver goes on to another.
    private func remove(_ did: String) {
        switch model.remove(did) {
        case .mention(let did): voiceOver = .mention(did)
        case .message: voiceOver = .message
        }
    }

    private func post() {
        Task {
            if await !model.post(), !model.state.error.isEmpty { voiceOver = .post }
        }
    }
}

/// Why Post waits, or why it didn’t go: ink with an icon, never red.
private struct ReasonLine: View {
    let words: String

    var body: some View {
        if !words.isEmpty {
            HStack(alignment: .top, spacing: Space.s2) {
                ConceptIconView(.alert, size: 16, relativeTo: .subheadline).padding(.top, 2)
                Text(verbatim: words).type(.secondary, weight: .bold).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Palette.ink)
            .accessibilityElement(children: .combine)
        }
    }
}

/// The link as Bluesky draws it under the post: its picture once that has
/// loaded, which nothing waits for, then the host, the title and the words.
private struct ComposerLinkCard: View {
    let card: ExternalEmbed
    let host: String
    let image: URL?
    @State private var isPicture = false

    var body: some View {
        let shape: RoundedRectangle = .rounded(Radius.field)
        VStack(alignment: .leading, spacing: 0) {
            if let image {
                // Not a `RemoteImage`: the app's own server draws it.
                AsyncImage(url: image) { picture in
                    ZStack {
                        // One a single pixel wide stands for no picture.
                        picture.fixedSize().onGeometryChange(for: Bool.self) { $0.size.width > 1 } action: { isPicture = $0 }
                            .frame(width: 0, height: 0).hidden()
                        if isPicture { thumb(picture) }
                    }
                } placeholder: {
                    EmptyView()
                }
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                if !host.isEmpty { Text(verbatim: host).type(.caption, weight: .bold).foregroundStyle(Palette.dim) }
                if !card.title.isEmpty { Text(verbatim: card.title).type(.secondary, weight: .heavy).foregroundStyle(Palette.ink) }
                if !card.description.isEmpty {
                    Text(verbatim: card.description).type(.caption, weight: .medium).foregroundStyle(Palette.dim).lineLimit(2)
                }
            }
            .padding(.vertical, Space.s3)
            .padding(.horizontal, Space.s4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .clipShape(shape)
        .outerRing(Palette.line, width: 1, in: shape)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "Link card"))
        .accessibilityValue(Text(verbatim: [host, card.title, card.description].filter { !$0.isEmpty }.joined(separator: ", ")))
    }

    private func thumb(_ picture: Image) -> some View {
        Palette.sunken
            .aspectRatio(1200.0 / 630, contentMode: .fit)
            .overlay { picture.resizable().scaledToFill().accessibilityIgnoresInvertColors() }
            .clipped()
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.rule).frame(height: 1).offset(y: 1) }
    }
}
