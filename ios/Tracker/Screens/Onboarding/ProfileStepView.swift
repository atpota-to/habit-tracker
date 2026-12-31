// First run's second step (docs/ios/port/11-screens-home-checkin.md §9.2;
// `src/screens/onboarding/ProfileStep.jsx`): how friends see you, from Bluesky
// or typed here; whether whom you follow and block there counts here (D-36);
// and the invite you came by. An account with a profile of its own isn't asked
// for one.

import PhotosUI
import SwiftUI
import TrackerKit

struct ProfileStepView: View {
    let model: FirstRunViewModel
    private var state: FirstRunState { model.state }

    var body: some View {
        if state.asksProfile {
            if state.isLooking { FirstRunNote("Checking for your Bluesky profile") }
            if let failure = state.lookupFailure(online: model.isOnline) { retry(failure) }
            if state.bluesky != nil { bluesky }
            if state.isEditing { ProfileEditor(model: model) }
        }
        // One "Checking" line at a time.
        if model.graph.isChecking, !(state.asksProfile && state.isLooking) { FirstRunNote(BskyGraph.checking) }
        if !model.graph.offers.isEmpty { graph(model.graph) }
        if let invite = model.invite { ReferralPromptCard(invite: invite) }
        if let line = model.privacyLine {
            PrivacyNote(kind: .public) { Text(verbatim: line) }
        }
    }

    static let lede = "Your name and picture show beside what you share. You can change them any time in You."

    private func retry(_ words: String) -> some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            FirstRunNote(words)
            if model.isOnline {
                Button("Try again") { model.look() }.buttonStyle(.concept(.text, size: .sm))
            }
        }
        .onAppear { AccessibilityNotification.Announcement(words).post() }
    }

    private func graph(_ graph: BskyGraphModel) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text(verbatim: BskyGraph.title).type(.buttonSm, line: 24)
                .padding(.horizontal, 6)
                .heading(2)
            BskyGraphChoices(choices: graph.offers, hint: graph.hint, isOn: graph.isOn, set: graph.pick)
        }
        .padding(.top, 2)
        .onAppear { graph.shown() }
    }

    @ViewBuilder private var bluesky: some View {
        HStack(spacing: Space.s3) {
            Avatar(name: state.blueskyName, size: .s44, imageURL: model.blueskyPicture)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: state.blueskyName).type(.row, weight: .heavy)
                if let handle = model.handle {
                    Text(verbatim: "@\(handle) on Bluesky").type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 6)
        .accessibilityElement(children: .combine)
        ChoiceGroup(
            legend: "Your profile here", hideLegend: true, selection: Binding(get: { state.start }, set: { model.choose($0) })
        ) {
            ChoiceCard(
                value: ProfileStart.sync, title: "Use Bluesky",
                description: "Your Bluesky name and picture. A change there shows here too.")
            ChoiceCard(value: ProfileStart.import, title: "Import and edit", description: "A copy for this app, yours to change.")
            ChoiceCard(
                value: ProfileStart.fresh, title: "Start fresh",
                description: "Your own name and picture for this app. Anything you leave blank comes from Bluesky.")
        }
    }
}

/// The name, the bio and the picture. Remove only takes back a picture picked
/// here: what then shows is what will be used, Bluesky's if there is one.
private struct ProfileEditor: View {
    let model: FirstRunViewModel
    @State private var item: PhotosPickerItem?
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let state = model.state
        VStack(alignment: .leading, spacing: Space.s4) {
            picture(state)
            ConceptField(
                label: "Name", text: Binding(get: { model.state.profile.displayName }, set: { model.state.type(name: $0) }),
                prompt: state.namePlaceholder.isEmpty ? nil : state.namePlaceholder, maxLength: 64
            )
            .textContentType(.name)
            ConceptTextArea(
                label: "About you", note: "optional",
                text: Binding(get: { model.state.profile.description }, set: { model.state.type(bio: $0) }), minLines: 3,
                maxLength: 256)
        }
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            // So that the same one can be picked again.
            item = nil
            Task { await model.pick { try await ImagePrep.prepare(picked) } }
        }
    }

    private func picture(_ state: FirstRunState) -> some View {
        let name = [state.profile.displayName, state.namePlaceholder].first { !$0.isEmpty } ?? "You"
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s3)) : AnyLayout(HStackLayout(spacing: Space.s4))
        return layout {
            Avatar(name: name, size: .s76, imageURL: model.blueskyPicture)
                .overlay {
                    if let shown = model.picture?.shown {
                        Image(uiImage: shown).resizable().scaledToFill()
                            .frame(width: AvatarSize.s76.diameter, height: AvatarSize.s76.diameter)
                            .clipShape(.circle)
                            .accessibilityIgnoresInvertColors()
                            .accessibilityHidden(true)
                    }
                }
            VStack(alignment: .leading, spacing: Space.s1) {
                FlowLayout(spacing: Space.s2) {
                    let ask = model.picture == nil && model.blueskyPicture == nil ? "Choose a picture" : "Choose another picture"
                    PhotosPicker(selection: $item, matching: .images) { Text(verbatim: ask) }
                    .buttonStyle(.concept(.secondary, size: .sm))
                    if model.picture != nil {
                        Button("Remove") { model.dropPicture() }.buttonStyle(.concept(.secondary, size: .sm))
                    }
                }
                if !model.isOnline {
                    Text(verbatim: "A picture needs a connection to save. The rest saves now and syncs later.")
                        .type(.caption).foregroundStyle(Palette.dim)
                }
            }
        }
        .padding(.horizontal, Space.s1)
    }
}
