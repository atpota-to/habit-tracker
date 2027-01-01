// The log sheet before a tracker is picked (docs/ios/port/
// 11-screens-home-checkin.md §8.1; `LogSheet.jsx#Picker`): every tracker that
// takes an entry by hand and where it stands, under the way to say the day in
// words (22 §11.1), or why there is none and the way on.

import SwiftUI
import TrackerKit

struct LogTrackerPicker: View {
    let model: LogSheetViewModel
    let close: () -> Void
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(LoadErrorCenter.self) private var loadErrors
    @State private var retry: LoadRetry?
    /// The list a Try again brought: VoiceOver goes to its first row.
    @AccessibilityFocusState private var isAtFirst: Bool

    var body: some View {
        let picker = model.state.picker
        let isLoading = retry?.isBusy(storeRetrying: store.retrying) ?? false
        SheetScaffold(
            title: model.state.title, description: model.state.detail.isEmpty ? nil : model.state.detail, escapeCloses: false,
            onClose: close
        ) {
            if picker.isLoading {
                LoadingRegion(label: "Loading your trackers") {
                    ForEach(0..<3, id: \.self) { _ in SkeletonRow() }
                }
            } else if !picker.trackers.isEmpty {
                list(picker.trackers)
            } else if picker.empty == .failed {
                // Each Try again that fails is said again.
                LogProblem(words: picker.words).id(retry?.attempt ?? 0)
            } else {
                LogLine(picker.words)
            }
        } footer: {
            Button("Cancel", action: close).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
            if picker.offersRetry || (isLoading && picker.trackers.isEmpty) {
                Button("Try again") { retry?.press() }
                    .buttonStyle(.concept(.primary, full: true, busy: isLoading, busyLabel: "Loading"))
            } else if picker.offersArchived {
                Button("See archived trackers") {
                    close()
                    router.openArchivedTrackers()
                }
                .buttonStyle(.concept(.primary, full: true))
            } else if picker.offersNew {
                Button("New tracker") {
                    close()
                    router.openCreate()
                }
                .buttonStyle(.concept(.primary, full: true, icon: .plus))
            }
        }
        .onAppear { if retry == nil { retry = LoadRetry(center: loadErrors, store: store) } }
        .onChange(of: picker.empty == .failed || isLoading, initial: true) { _, isUp in
            retry?.cardShown(isUp, storeRetrying: store.retrying)
        }
        .onChange(of: picker.trackers.isEmpty) { wasEmpty, isEmpty in
            if wasEmpty, !isEmpty, retry?.attempt ?? 0 > 0 || isLoading { isAtFirst = true }
        }
    }

    private func list(_ trackers: [TrackerRef]) -> some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            ListRow(
                title: IntelligenceWords.logWords, subtitle: IntelligenceWords.logWordsExample, target: .perform(model.openWords), variant: .card
            ) {
                RowIcon(icon: .edit, tone: .neutral)
            }
            trackerList(trackers)
        }
    }

    private func trackerList(_ trackers: [TrackerRef]) -> some View {
        ConceptList(label: "Trackers") {
            ForEach(trackers, id: \.uri) { tracker in
                ListRow(
                    title: tracker.nameWord(or: "Untitled"), subtitle: model.reading(of: tracker),
                    target: .perform { model.state.pick(tracker.uri) }
                ) {
                    RowIcon(
                        emoji: TrackerGlyph.emoji(for: tracker, kind: nil), color: TrackerLabels.colorIdOf(tracker))
                }
                .accessibilityFocused($isAtFirst, equals: tracker.uri == trackers.first?.uri)
            }
        }
        .padding(.horizontal, -6)
    }
}
