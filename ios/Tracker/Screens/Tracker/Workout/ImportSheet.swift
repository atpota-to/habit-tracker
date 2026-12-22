// Import from a file (docs/ios/port/12-screens-trackers.md §7.13; D-28;
// `src/screens/tracker/workout/ImportSheet.jsx`): GPX and FIT files, several at
// once, read into a row to tick for each workout found. A row says its day, its
// figure and the one thing that starts it unticked, and draws its route where
// the tracker keeps routes. A file that can't be read is named, with why.
//
// `WorkoutImportViewModel` reads and writes; nothing of a file outlives it.

import SwiftUI
import TrackerKit

struct ImportSheet: View {
    let trackerUri: String
    let close: () -> Void
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.storeClock) private var clock
    @State private var model: WorkoutImportViewModel?

    var body: some View {
        ZStack {
            if let model { ImportSheetFace(model: model, close: close) }
        }
        .onAppear {
            guard model == nil else { return }
            let model = WorkoutImportViewModel(trackerUri: trackerUri, store: store, toasts: toasts, clock: clock)
            #if DEBUG
            model.choose(PreviewSheet.uploads)
            #endif
            self.model = model
        }
    }
}

private struct ImportSheetFace: View {
    let model: WorkoutImportViewModel
    let close: () -> Void

    var body: some View {
        Group {
            if let refusal = model.refusal {
                SheetScaffold(title: "Import", escapeCloses: false, onClose: close) {
                    LogLine(refusal)
                } footer: {
                    Button("Close", action: close).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
                }
            } else {
                MinuteClock { now in ImportFiles(model: model, list: model.candidates(now: now), close: close) }
            }
        }
        .onChange(of: model.readerRoutes) { model.routesMayHaveChanged() }
        .onDisappear { model.close() }
    }
}

private struct ImportFiles: View {
    let model: WorkoutImportViewModel
    let list: ImportCandidates
    let close: () -> Void
    @State private var isChoosing = false

    var body: some View {
        let tracker = model.tracker, color = TrackerLabels.colorIdOf(tracker), ticked = model.ticked(list)
        SheetScaffold(
            title: WorkoutImport.importTitle(tracker), description: WorkoutImport.description,
            leading: RowIcon(icon: ConceptIcon(TrackerGlyph.name(for: tracker, kind: nil)), color: color), escapeCloses: false,
            onClose: close
        ) {
            VStack(alignment: .leading, spacing: Space.s4) {
                chooser
                if !list.found.isEmpty { found(tracker) }
                if !list.problems.isEmpty { problems }
                if let privacy = model.privacy { ImportPrivacy(note: privacy) }
                LogProblem(words: model.state.error)
            }
        } footer: {
            Button("Cancel", action: close).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
            Button(WorkoutImport.commitWords(ticked, tracker)) { model.commit(list, close: close) }
                .buttonStyle(.concept(.label, full: true, busy: model.state.importing, busyLabel: "Importing"))
                .trackerLabel(color)
                .disabled(!model.canImport(list))
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: WorkoutFileTypes.allowed, allowsMultipleSelection: true) {
            if case .success(let urls) = $0 { model.choose(urls) }
        }
        .onChange(of: model.status(list)) {
            if !$1.isEmpty { AccessibilityNotification.Announcement($1).post() }
        }
    }

    private var chooser: some View {
        FlowLayout(spacing: Space.s3, lineSpacing: Space.s2) {
            Button(WorkoutImport.chooseWords(model.state.hasFiles)) { isChoosing = true }
                .buttonStyle(.concept(.secondary, size: .sm, icon: .plus))
                .disabled(model.state.importing)
                .accessibilityHint(Text(verbatim: model.privacy?.whole ?? ""))
            if model.state.reading { LogLine(model.status(list)) }
        }
    }

    // MARK: What was found

    private func found(_ tracker: TrackerRef?) -> some View {
        CheckboxList(legend: WorkoutImport.foundWords(list.found, tracker)) {
            ForEach(list.found) { item in
                CheckboxRow(
                    item.label, description: item.figure.isEmpty ? nil : item.figure, note: item.note,
                    isOn: Binding { model.isChecked(item) } set: { model.toggle(item.id, $0) }, air: Space.s2
                ) {
                    if model.readerRoutes != nil, let route = item.route {
                        RouteFigureView(polyline: route.polyline, tracker: tracker, label: item.routeLabel, size: .sm)
                    }
                }
                .disabled(item.disabled || model.state.importing)
            }
        }
        // A route's ring is holed in the list's own colour.
        .environment(\.routeHole, .sunken)
    }

    private var problems: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            ForEach(Array(list.problems.enumerated()), id: \.offset) { FieldMessages(error: $0.element).padding(.horizontal, -Space.s1) }
        }
    }
}

/// What becomes of a route, said once.
private struct ImportPrivacy: View {
    let note: ImportPrivacyNote

    var body: some View {
        if let kind {
            PrivacyNote(kind: kind, size: .md) { Text(verbatim: note.text) }.padding(.horizontal, 2)
        } else {
            LogLine(note.text)
        }
    }

    /// nil for a plain line.
    private var kind: PrivacyKind? {
        switch note.kind {
        case .public: .public
        case .space: .space(notEncrypted: note.notEncrypted ?? SpaceCopy.notEncrypted)
        case .note: nil
        }
    }
}

extension ImportPrivacyNote {
    /// The sentence with the one after it.
    fileprivate var whole: String { [text, notEncrypted].compactMap(\.self).joined(separator: " ") }
}

#Preview("Import runs") {
    @Previewable @State var container = AppContainer.preview("routes")
    if let running = container.store.trackers.first(where: { $0.tracker.name == "Running" }) {
        ImportSheet(trackerUri: running.uri) {}.appEnvironment(container)
    }
}
