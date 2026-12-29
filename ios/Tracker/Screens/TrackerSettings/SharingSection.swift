// Who sees a tracker, who can like and reply, and posting it to Bluesky as it is
// logged (docs/ios/port/12-screens-trackers.md §10.8; the web's
// `SharingSection.jsx`). A tracker in a space never leaves it, so it has none of
// the three.

import SwiftUI
import TrackerKit

struct SharingSection: View {
    let model: TrackerSettingsViewModel
    let standing: TrackerSettingsStanding
    let bare: Bool
    @Environment(TrackerStore.self) private var store
    @Environment(SpaceStore.self) private var spaces
    @Environment(AtGroupStore.self) private var groups

    var body: some View {
        let tracker = standing.tracker
        SettingsSection(.sharing, bare: bare) {
            if let space = tracker.spaceURI {
                SpaceVisibility(label: label(space))
                FormNote(WhoWords.spaceNeverPosts)
            } else {
                FormTight {
                    let chosen = chosen
                    WhoCanSeeIt(value: chosen == .public ? .public : .unlisted) { audience in
                        model.draft.visibility = audience == .public ? .public : .unlisted
                    }
                    let follow = followWords(chosen)
                    if !follow.isEmpty { FormNote(follow).saysOnAppear(follow) }
                }
                FormNote(WhoWords.loggedBefore)
                EngagementChoice(
                    value: model.draft.engagement, unset: Engagement.everyone.rawValue, usual: store.defaultEngagement,
                    saved: Engagement.effective(raw: tracker.value["engagement"]?.stringValue)
                ) { model.draft.engagement = $0.rawValue }
                if Connections.hasConnection(tracker) {
                    FormNote(WhoWords.connectedNeverPosts)
                } else if let noPosts = store.healthStanding(tracker).noPosts {
                    FormNote(noPosts)
                } else {
                    PostingFields(model: model, tracker: tracker)
                }
            }
        }
    }

    private var chosen: TrackerVisibility { model.draft.visibility == .public ? .public : .unlisted }

    /// The form's columns that follow the tracker, said once it is made public.
    private func followWords(_ chosen: TrackerVisibility) -> String {
        guard standing.tracker.substrate == .dataset else { return "" }
        let stored: TrackerVisibility = standing.tracker.tracker.visibility == .public ? .public : .unlisted
        let names = TrackerForm.columnsFollowingTracker(
            model.draft.config.fields ?? [], visibility: stored, privateOffered: spaces.supported)
        return TrackerForm.columnsFollowWords(names, visibility: chosen)
    }

    /// The space's name, or whose it is.
    private func label(_ space: String) -> String? {
        let name = spaces.groupName(space, groups)
        if !name.isEmpty { return name }
        return space == spaces.personal ? "just you" : nil
    }
}

// MARK: - Post to Bluesky as you log

private struct PostingFields: View {
    let model: TrackerSettingsViewModel
    let tracker: TrackerRef
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        let share = model.share, isOn = share.effectiveEnabled, offProfile = model.draft.visibility != .public
        FormTight {
            Toggle(isOn: Binding { isOn } set: { model.share.enabled = $0 }) {
                CheckboxLabel(WhoWords.post, description: ShareCompose.autoShareWords(enabled: isOn, offProfile: offProfile))
            }
            .toggleStyle(.conceptCheckbox)
            if !store.isAutoShareEnabled { FormNote(WhoWords.postingPaused) }
            if isOn {
                when(share)
                Toggle(isOn: Binding { share.effectiveIncludeStreak } set: { model.share.includeStreak = $0 }) {
                    CheckboxLabel(WhoWords.includeFigure, description: WhoWords.includeFigureNote)
                }
                .toggleStyle(.conceptCheckbox)
                ConceptField(
                    label: "Message", note: "optional", text: Binding { model.share.message ?? "" } set: { model.share.message = $0 },
                    prompt: WhoWords.messageExample, maxLength: WhoWords.shareMessageMax)
                FormTight {
                    // The post as these settings word it, saved or not. It opens
                    // the composer, which posts only when asked.
                    Button(WhoWords.preview) { store.previewTrackerShare(tracker, share: share, visibility: offProfile ? .unlisted : .public) }
                        .buttonStyle(.concept(.secondary, size: .sm))
                    if !sync.online { FormNote(WhoWords.previewOffline) }
                }
            }
        }
    }

    @ViewBuilder private func when(_ share: ShareConfig) -> some View {
        let offered = ShareTriggers.triggersFor(drafted)
        let trigger = WhoWords.trigger(share.raw["trigger"]?.stringValue, offered: offered)
        SelectMenu(
            label: WhoWords.whenItPosts, lead: "Posts", look: .outline, options: offered.map { SelectOption($0.value.rawValue, $0.label) },
            selection: Binding { trigger.rawValue } set: { model.share.trigger = ShareTrigger(rawValue: $0) })
        if trigger == .cadence {
            let every = ShareTriggers.clampEvery(share.every.map(Double.init)), unit = ShareTriggers.shareUnitWords(tracker.substrate?.rawValue)
            FormGroup(label: "Every") {
                ConceptStepper(
                    value: Binding { Double(every) } set: { model.share.every = ShareTriggers.clampEvery($0) },
                    range: 1 ... Double(WhoWords.shareEveryMax), unit: every == 1 ? unit.one : unit.many, label: WhoWords.postEvery, surface: .page)
            }
        }
    }

    /// With the goal as it is drafted: what there is to post about follows it.
    private var drafted: TrackerRef {
        var out = tracker
        out.value["goal"] = model.draft.goal?.json
        return out
    }
}
