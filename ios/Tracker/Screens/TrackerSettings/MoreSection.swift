// The end of a tracker's settings: a copy of it, putting it away, a file of
// what was logged, and deleting it (docs/ios/port/12-screens-trackers.md
// §10.10; the web's `MoreSection.jsx`).

import SwiftUI
import TrackerKit

struct MoreSection: View {
    let model: TrackerSettingsViewModel
    let bare: Bool
    @State private var isDeleting = false
    /// What it saved to Apple Health, counted as the question opens.
    @State private var saved: HealthSaved?
    @State private var removesSaved = false
    @Environment(TrackerStore.self) private var store
    @Environment(\.storeClock) private var clock

    var body: some View {
        let tracker = model.tracker, entries = model.entries, name = SettingsWords.name(tracker)
        let archived = jsTruthy(tracker.value["archivedAt"])
        SettingsSection(.more, bare: bare) {
            FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) {
                Button("Duplicate", action: model.duplicate)
                Button(archived ? "Unarchive" : "Archive", action: model.toggleArchive)
            }
            .buttonStyle(.concept(.secondary, size: .sm))
            if archived { FormNote(SettingsWords.archivedNote) } else if let limit = tracker.overLimit { LimitNote(LimitsWords.readOnly(limit)) }
            FormTight {
                let export = SettingsWords.export(tracker, entries: entries, parts: store.partsState, locale: clock.locale)
                let files = TrackerExport(
                    tracker: tracker, entries: entries, trackers: store.trackers, entriesByTracker: store.entriesByTracker,
                    parts: store.partsState, viewer: store.unitsViewer, clock: clock)
                FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) {
                    ExportLink(title: "Export CSV", kind: .csv, name: "\(name), CSV", make: files.csv).disabled(!export.csv)
                    ExportLink(title: "Export JSON", kind: .json, name: "\(name), JSON", make: files.json).disabled(!export.json)
                }
                .buttonStyle(.concept(.secondary, size: .sm))
                FormNote(store.healthStanding(tracker).exportNote(export))
            }
            Button("Delete \(name)") { askToDelete() }
                .buttonStyle(.concept(.secondary, size: .sm))
        }
        .sheet(isPresented: $isDeleting) {
            let ask = SettingsWords.confirmDelete(name, entries: entries.count, locale: clock.locale)
            ConfirmSheet(
                title: ask.title, message: ask.detail, keep: ConfirmAnswer(ask.keep) { isDeleting = false },
                confirm: ConfirmAnswer(ask.go) {
                    isDeleting = false
                    model.delete(removingSaved: removesSaved)
                },
                body: {
                    if let saved, saved.count != 0 {
                        HealthSavedCheckbox(
                            words: HealthWords.removeSaved(count: saved.count, allowed: saved.canRemove, locale: clock.locale), canRemove: saved.canRemove,
                            isOn: $removesSaved)
                    }
                }
            )
        }
    }

    private func askToDelete() {
        removesSaved = false
        saved = nil
        isDeleting = true
        Task { saved = await store.healthSaved(model.uri) }
    }
}

/// What the two files are made from, when one is asked for.
nonisolated private struct TrackerExport: Sendable {
    let tracker: TrackerRef
    let entries: [EntryRef]
    let trackers: [TrackerRef]
    let entriesByTracker: [String: [EntryRef]]
    let parts: PartsState
    let viewer: UnitsViewer
    let clock: any StoreClock

    @Sendable func csv() -> ExportFile {
        ExportData.trackerCsvFile(
            tracker, entries, ctx: ExportContext(trackers: trackers, entriesByTracker: entriesByTracker, now: clock.now(), partsState: parts),
            viewer: viewer, cal: clock.cal)
    }

    @Sendable func json() -> ExportFile { ExportData.trackerJsonFile(tracker, entries, now: clock.now()) }
}
