// Settings → Bluesky follows and blocks (docs/ios/port/
// 27-bluesky-graph.md §4.2; D-36; `src/screens/settings/
// BskyGraphSheet.jsx`): whether whom you follow and block on Bluesky counts
// here. Each switch applies at once, as every setting's does. While the lists
// can't be read, one that is on can still be turned off.

import SwiftUI
import TrackerKit

struct BskyGraphSheet: View {
    @State private var model: BskyGraphModel
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    init(store: TrackerStore) { _model = State(initialValue: BskyGraphModel(store)) }

    var body: some View {
        let sheet = model.sheet
        SheetScaffold(title: BskyGraph.row) {
            VStack(alignment: .leading, spacing: Space.s3) {
                switch sheet.content {
                case .checking:
                    LoadingRegion(label: BskyGraph.checking) {
                        SkeletonRow()
                        SkeletonRow()
                    }
                case .nobody: SheetNote(BskyGraph.nobody)
                case .choices(let choices):
                    if !choices.isEmpty {
                        BskyGraphChoices(choices: choices, hint: sheet.hint, isOn: { store.graphSettings.counts($0) }, set: change)
                    }
                }
                if let problem = sheet.problem {
                    VStack(alignment: .leading, spacing: Space.s2) {
                        SheetNote(problem).saysOnAppear(problem)
                        if sheet.canRetry {
                            Button("Try again") { model.retry() }
                                .buttonStyle(.concept(.secondary, size: .sm))
                                .padding(.horizontal, 6)
                        }
                    }
                }
                if sheet.isPublic {
                    PrivacyNote(kind: .public) { Text(verbatim: BskyGraph.isPublic) }
                }
            }
        } footer: {
            Button("Done") { dismiss() }.buttonStyle(.concept(.primary, full: true))
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private func change(_ kind: BskyGraph.Kind, _ isOn: Bool) {
        Task { if await !model.set(kind, isOn) { toasts.push(BskyGraph.notChanged, .error) } }
    }
}
