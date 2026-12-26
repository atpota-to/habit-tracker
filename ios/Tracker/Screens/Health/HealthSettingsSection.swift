// A tracker's Apple Health, in its settings (docs/ios/port/25-health-opt-in.md
// §3.3, §5): what it does here now, and the ways to change that. It is written
// at once by the sheet a button opens, not with the page's Save. Every row,
// note and button is `HealthWords.section`'s.

import SwiftUI
import TrackerKit

struct HealthSettingsSection: View {
    let standing: HealthStanding
    let tools: HealthTools
    let bare: Bool
    /// What Apple Health says; nil until it has.
    @State private var said: HealthDeviceFacts?
    @State private var sheet: HealthLinkModel?
    /// The one whose sheet waits for Apple Health.
    @State private var opening: HealthSectionAction?
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if let words = HealthWords.section(state, tracker: standing.facts, tools.words) {
            SettingsSection(.health, bare: bare) {
                HealthRows(rows: words.rows)
                ForEach(words.notes, id: \.self) { HealthNote(note: $0) }
                if !words.actions.isEmpty {
                    FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) {
                        ForEach(words.actions, id: \.self) { action in
                            Button(HealthWords.actionLabel(action, standing.device, preset)) { press(action) }
                                .buttonStyle(.concept(.secondary, size: .sm, busy: action == opening))
                        }
                    }
                }
            }
            .task(id: Question(link: standing.link, entry: standing.entry, isActive: scenePhase == .active)) {
                said = await tools.store.healthDeviceFacts(for: standing.tracker)
            }
            .sheet(item: $sheet) { HealthLinkSheet(model: $0) }
            #if DEBUG
            .task { if let asked = await PreviewHealth.sheet(for: standing.tracker, tools: tools) { sheet = asked } }
            #endif
        }
    }

    /// Asked again when the link changes and when the app comes back, since
    /// what is allowed is changed in Settings.
    private struct Question: Hashable {
        var link: HealthLink?
        var entry: HealthDeviceEntry?
        var isActive: Bool
    }

    private var state: HealthLinkState {
        var facts = said ?? HealthDeviceFacts(available: tools.store.healthIsAvailable, request: .unknown, save: .notApplicable,
                                              hasFigures: true, device: standing.device)
        // Figures come in after it was asked.
        if said != nil { facts.hasFigures = standing.hasFigures }
        return standing.state(facts)
    }

    /// What it reads, which some of the buttons name.
    private var preset: HealthPreset? { (standing.choice?.preset).flatMap(HealthPresets.preset) }

    private func press(_ action: HealthSectionAction) {
        switch action {
        case .newTracker: router.openCreate(kind: .health)
        case .reviewCopied: open(action) { await HealthLinkModel.scope(of: standing.tracker, tools: tools) }
        case .history: open(action) { await HealthLinkModel.history(of: standing.tracker, tools: tools) }
        case .stopPast: tools.store.stopHealthPast(standing.tracker.uri)
        default: sheet = HealthLinkModel(action, for: standing.tracker, tools: tools)
        }
    }

    /// One whose sheet asks Apple Health something before it opens. Another
    /// may have been opened meanwhile.
    private func open(_ action: HealthSectionAction, _ asked: @escaping () async -> HealthLinkModel?) {
        guard opening == nil else { return }
        opening = action
        Task {
            let model = await asked()
            opening = nil
            if sheet == nil { sheet = model }
        }
    }
}

/// A note of the section's, with who can read what it says is copied.
private struct HealthNote: View {
    let note: HealthSectionNote

    var body: some View {
        switch note.kind {
        case .plain: FormNote(note.text)
        case .offProfile: PrivacyNote(kind: .offProfile) { Text(verbatim: note.text) }
        case .space: PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) { Text(verbatim: note.text) }
        }
    }
}
