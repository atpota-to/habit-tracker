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
    @Environment(\.overlayHold) private var hold
    @State private var model: WorkoutImportViewModel?

    var body: some View {
        ZStack {
            if let model { ImportSheetFace(model: model, close: close) }
        }
        .onAppear {
            guard model == nil else { return }
            model = hold.keep {
                let model = WorkoutImportViewModel(trackerUri: trackerUri, store: store, toasts: toasts, clock: clock)
                #if DEBUG
                model.choose(PreviewSheet.uploads)
                #endif
                return model
            }
        }
        .onDisappear { if hold?.isOpen != true { model?.close() } }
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
            Button(WorkoutImport.commitWords(ticked, tracker, locale: model.locale)) { model.commit(list, close: close) }
                .buttonStyle(.concept(.label, full: true, busy: model.state.importing, busyLabel: "Importing"))
                .trackerLabel(color)
                .disabled(!model.canImport(list))
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: WorkoutFileTypes.allowed, allowsMultipleSelection: true) {
            if case .success(let urls) = $0 { model.choose(urls) }
        }
        .onChange(of: isChoosing) { if $1 { SaveLog.dropLater() } }
        .onChange(of: model.status(list)) {
            if !$1.isEmpty { AccessibilityNotification.Announcement($1).post() }
        }
    }

    private var chooser: some View {
        FlowLayout(spacing: Space.s3, lineSpacing: Space.s2) {
            Button(WorkoutImport.chooseWords(model.state.hasFiles), action: choose)
                .buttonStyle(.concept(.secondary, size: .sm, icon: .plus))
                .disabled(model.state.importing)
                .accessibilityHint(Text(verbatim: model.privacyLine))
            if model.state.reading { LogLine(model.status(list)) }
        }
    }

    /// Pressed while the system's picker is meant to be up, it isn't: gone
    /// without saying so, it would keep any other from coming.
    private func choose() {
        SaveLog.say("choose, isChoosing=\(isChoosing)")
        if UserDefaults.standard.bool(forKey: "noReask") { return isChoosing = true }
        guard isChoosing else { return isChoosing = true }
        isChoosing = false
        Task { isChoosing = true }
    }

    // MARK: What was found

    private func found(_ tracker: TrackerRef?) -> some View {
        CheckboxList(legend: WorkoutImport.foundWords(list.found, tracker, locale: model.locale)) {
            ForEach(list.found) {
                ImportRow(item: $0, isOn: model.isChecked($0), isOff: $0.disabled || model.state.importing,
                          drawsRoute: model.readerRoutes != nil, color: TrackerLabels.colorIdOf(tracker), model: model)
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

/// A workout found. It holds what it draws, so a tick in a season's worth of
/// files draws one row again.
private struct ImportRow: View {
    let item: ImportCandidate
    let isOn: Bool
    let isOff: Bool
    let drawsRoute: Bool
    let color: TrackerLabel?
    let model: WorkoutImportViewModel

    var body: some View {
        CheckboxRow(
            item.label, description: item.figure.isEmpty ? nil : item.figure, note: item.note,
            isOn: Binding { isOn } set: { model.toggle(item.id, $0) }, air: Space.s2, indents: true
        ) {
            if drawsRoute, let route = item.route {
                RouteFigureView(polyline: route.polyline, color: color, label: item.routeLabel, size: .sm)
            }
        }
        .disabled(isOff)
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

#if DEBUG
#Preview("Import runs") {
    @Previewable @State var container = AppContainer.preview("routes")
    if let running = container.store.trackers.first(where: { $0.tracker.name == "Running" }) {
        ImportSheet(trackerUri: running.uri) {}.appEnvironment(container)
    }
}
#endif
