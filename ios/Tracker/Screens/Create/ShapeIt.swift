// Shape it, beside New tracker's ideas (docs/ios/port/22-foundation-models.md
// §11.2, 12 §12.2): a tracker made of what was typed in the search, read by the
// on-device model and by the rules a pasted one goes through, and opened in the
// flow like any other idea.

import Observation
import SwiftUI
import TrackerIntelligence
import TrackerKit

@MainActor @Observable final class ShapeItModel {
    private let intelligence: IntelligenceService
    let device: DeviceWord
    private(set) var isShaping = false
    /// Why nothing came of the last press.
    private(set) var failure: String?
    /// The words that are being shaped, or that weren't.
    @ObservationIgnored private var words = ""
    @ObservationIgnored private var task: Task<Void, Never>?

    init(_ intelligence: IntelligenceService, device: DeviceWord) {
        self.intelligence = intelligence
        self.device = device
    }

    var isOffered: Bool { intelligence.isReady }

    func prepare() { intelligence.prepare(for: .idea) }

    /// - Parameter open: What to do with the draft.
    func shape(_ typed: String, viewer: UnitsViewer, cal: JSCalendar, open: @escaping @MainActor (TrackerDraft) -> Void) {
        guard !isShaping, isOffered, !JSText.trim(typed).isEmpty else { return }
        failure = nil
        words = typed
        isShaping = true
        task = Task { [weak self, intelligence] in
            var draft: TrackerDraft?, failed: IntelligenceFailure?
            do throws(IntelligenceFailure) {
                draft = IdeaSpec.draft(try await intelligence.idea(for: typed), typed: typed, system: viewer.system, cal: cal)
            } catch {
                failed = error
            }
            guard let self, !Task.isCancelled else { return }
            isShaping = false
            if let draft { return open(draft) }
            // Without a model there is no button to say it under.
            guard failed != .cancelled, isOffered else { return }
            let words = failed?.words ?? IntelligenceWords.shapeFailed
            failure = words
            AccessibilityNotification.Announcement(words).post()
        }
    }

    /// The words changed: what was asked of the old ones is dropped.
    func typed(_ now: String) {
        if now != words { stop() }
    }

    func stop() {
        task?.cancel()
        task = nil
        isShaping = false
        failure = nil
    }
}

/// The button and what it says, after the ideas.
struct ShapeItButton: View {
    let model: ShapeItModel
    let shape: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            Button(IntelligenceWords.shape, action: shape)
                .buttonStyle(.concept(.secondary, size: .sm, busy: model.isShaping, busyLabel: IntelligenceWords.shaping))
            if let failure = model.failure { FieldMessages(hint: failure) }
        }
    }
}

/// "Suggested by Apple Intelligence…", over what it filled in, or whatever
/// says whose words they are.
struct SuggestedNote: View {
    private let words: String

    init(device: DeviceWord) { self.init(IntelligenceWords.label(device)) }
    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words).type(.caption, weight: .medium).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .reportsSuggestion()
    }
}
