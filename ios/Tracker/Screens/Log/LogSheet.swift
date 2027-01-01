// The log sheet (docs/ios/port/11-screens-home-checkin.md §8, D4b;
// `src/screens/log/LogSheet.jsx`): one tracker's entry outside a check-in, for
// today, yesterday or a day picked, and History's Edit. Opened without a
// tracker it lists them first. `LogSheetState` (TrackerKit) decides what it
// says and what a save writes; `LogSheetViewModel` writes it.

import SwiftUI
import TrackerIntelligence
import TrackerKit

struct LogSheet: View {
    /// Nil: the picker first.
    let trackerUri: String?
    /// The day it starts on.
    let date: String?
    /// With `edit`, the entry History edits.
    let rkey: String?
    let edit: Bool
    let close: () -> Void
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(ToastCenter.self) private var toasts
    @Environment(HealthDeviceStore.self) private var health: HealthDeviceStore?
    @Environment(IntelligenceService.self) private var intelligence: IntelligenceService?
    @Environment(\.services) private var services
    @Environment(\.storeClock) private var clock
    @Environment(\.overlayHold) private var hold
    @State private var model: LogSheetViewModel?

    var body: some View {
        ZStack {
            if let model { LogSheetFace(model: model, close: close) }
        }
        .onAppear {
            guard model == nil, let services else { return }
            model = hold.keep {
                LogSheetViewModel(
                    .init(tracker: trackerUri, date: date, rkey: rkey, edit: edit), store: store, sync: sync, toasts: toasts,
                    health: health, clock: clock, work: .live(services), intelligence: intelligence, close: close)
            }
        }
    }
}

/// What the sheet shows: the picker, a note of the day to be read, the
/// tracker's own way to log, or why it can't be logged here.
struct LogSheetFace: View {
    let model: LogSheetViewModel
    let close: () -> Void
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch model.state.face {
            case .picker:
                if let words = model.words {
                    LogWordsView(model: words, back: model.closeWords, close: close)
                } else {
                    LogTrackerPicker(model: model, close: close)
                }
            case .gone: gone
            case .refused: LogRefusal(model: model, close: close)
            case .input: LogInput(model: model, close: close)
            }
        }
        // The sheet became another one: VoiceOver starts again at its title.
        .onChange(of: model.state.face) { AccessibilityNotification.ScreenChanged().post() }
        .onChange(of: model.words?.state.isRead) { AccessibilityNotification.ScreenChanged().post() }
        .onAppear { model.shown() }
        .onDisappear { model.gone() }
        .task { await model.keepUp() }
        .task { await model.keepTime() }
        // Picked up the next morning, it says which day it is about at once.
        .onChange(of: scenePhase) { _, phase in if phase == .active { model.refresh() } }
    }

    private var gone: some View {
        SheetScaffold(title: model.state.title, escapeCloses: false, onClose: close) {
            LogLine(model.state.goneWords)
        } footer: {
            Button("Close", action: close).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
        }
    }
}

/// An archived tracker, one past the free limit, one that logs itself, or a
/// project: why, and the way on where there is one.
private struct LogRefusal: View {
    let model: LogSheetViewModel
    let close: () -> Void
    @Environment(AppRouter.self) private var router

    var body: some View {
        let state = model.state
        SheetScaffold(
            title: state.title, description: state.detail.isEmpty ? nil : state.detail, leading: LogGlyph(model: model),
            escapeCloses: false, onClose: close
        ) {
            VStack(alignment: .leading, spacing: Space.s4) {
                LogLine(state.refusal)
                if state.kind == .steps, let tracker = state.tracker {
                    Button("Open \(tracker.nameWord(or: "Tracker"))") {
                        close()
                        router.openTracker(tracker.uri)
                    }
                    .buttonStyle(.concept(.secondary, full: true))
                }
            }
        } footer: {
            Button("Close", action: close).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
            if state.tracker?.tracker.isArchived == true {
                Button("Unarchive", action: model.unarchive)
                    .buttonStyle(.concept(.label, full: true))
                    .trackerLabel(model.color)
            } else if state.tracker?.overLimit != nil {
                SupportButton(size: .lg, full: true)
            }
        }
    }
}

// MARK: - What the faces share

/// The tracker's glyph on its colour, before the title.
struct LogGlyph: View {
    let model: LogSheetViewModel

    var body: some View {
        RowIcon(emoji: TrackerGlyph.emoji(for: model.state.tracker, kind: nil), color: model.color)
    }
}

/// A line that says something: why it can't be logged, the day an edit keeps.
struct LogLine: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A quieter line under a control: "Yesterday has 6.1 km already. This adds to
/// it."
struct LogHint: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        if !words.isEmpty {
            Text(verbatim: words).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Why it can't go yet, or didn't: said when it comes.
struct LogProblem: View {
    let words: String

    var body: some View {
        Group {
            // Under no field: in line with the rest, not with a field's words.
            if !words.isEmpty { FieldMessages(error: words).padding(.horizontal, -Space.s1) }
        }
        .onChange(of: words, initial: true) {
            if !words.isEmpty { AccessibilityNotification.Announcement(words).post() }
        }
    }
}

#if DEBUG
#Preview("Log something") {
    @Previewable @State var container = AppContainer.preview()
    LogSheet(trackerUri: nil, date: nil, rkey: nil, edit: false) {}.appEnvironment(container)
}
#endif
