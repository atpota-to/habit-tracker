// `Your week`, under your level on You (docs/ios/port/22-foundation-models.md
// §11.3, §12): the last whole week, Monday to Sunday. Where there is an
// on-device model it is a few sentences and a question for the week to come,
// each checked against the week's own figures (`WeekReflection`); anywhere else,
// and until they are written, it is the busiest trackers' figures. With nothing
// logged that week there is no section.

import Observation
import SwiftUI
import TrackerIntelligence
import TrackerKit

@MainActor @Observable final class YourWeekModel {
    /// What was worked out, and what was written of it if anything was.
    private(set) var facts: WeekFacts?
    private(set) var reflection: WeekReflection?
    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let intelligence: IntelligenceService?
    @ObservationIgnored private var writing: Task<Void, Never>?
    /// The week last asked about: one it had nothing to say of isn't asked
    /// about again until You is next opened.
    @ObservationIgnored private var asked: WeekFacts?

    init(_ store: TrackerStore, intelligence: IntelligenceService?) {
        self.store = store
        self.intelligence = intelligence
    }

    /// For as long as You is up: the week as what is logged to it changes, or
    /// as the model becomes ready.
    func follow() async {
        asked = nil
        for await now in Observations({ [store, intelligence] in Look(facts: store.lastWeek(), isReady: intelligence?.isReady ?? false) }) {
            look(now)
        }
        // The sentences on their way are another visit's.
        writing?.cancel()
    }

    private struct Look: Sendable {
        var facts: WeekFacts?
        var isReady: Bool
    }

    private func look(_ now: Look) {
        if now.facts != facts {
            facts = now.facts
            reflection = now.facts.flatMap(store.keptReflection)
            writing?.cancel()
        }
        guard now.isReady, let facts, !facts.isEmpty, reflection == nil, asked != facts, let intelligence else { return }
        asked = facts
        writing = Task { [weak self] in
            // Nothing came of it, or went wrong: the figures stand as they are.
            guard let written = try? await intelligence.week(facts), let self, !Task.isCancelled, self.facts == facts else { return }
            store.keep(written, of: facts)
            reflection = written
        }
    }
}

struct YourWeek: View {
    @Environment(TrackerStore.self) private var store
    @Environment(IntelligenceService.self) private var intelligence: IntelligenceService?
    @Environment(\.layoutMode) private var layout
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: YourWeekModel?

    var body: some View {
        // Something to hold the task before there is a week to draw.
        VStack(spacing: 0) {
            if let model, let facts = model.facts, !facts.isEmpty {
                YourWeekSection(facts: facts, reflection: model.reflection).padding(.top, layout == .phone ? Space.s5 : Space.s4)
            }
        }
        // Brought back on a Monday, last week is another one.
        .task(id: scenePhase == .background) {
            guard scenePhase != .background else { return }
            let following = model ?? YourWeekModel(store, intelligence: intelligence)
            model = following
            await following.follow()
        }
    }
}

private struct YourWeekSection: View {
    let facts: WeekFacts
    let reflection: WeekReflection?
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        SectionBlock(title: IntelligenceWords.week, meta: facts.dates) {
            if let reflection { words(reflection) } else { figures }
        }
        .youPanel()
    }

    private func words(_ reflection: WeekReflection) -> some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            ForEach(Array(reflection.notes.enumerated()), id: \.offset) { _, note in
                Text(verbatim: note).type(.body).foregroundStyle(Palette.ink)
            }
            if let question = reflection.question {
                Text(verbatim: question).type(.body, weight: .bold).foregroundStyle(Palette.ink)
            }
            SuggestedNote(IntelligenceWords.written(DeviceTraits.word))
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Space.s1)
    }

    private var figures: some View {
        ConceptList(label: IntelligenceWords.week) {
            ForEach(facts.main) { fact in
                let tracker = store.trackers.first { $0.uri == fact.id }
                ListRow(title: fact.name, subtitle: fact.words, target: tracker.map { tracker in .perform { router.openTracker(tracker.uri) } }) {
                    if let tracker {
                        RowIcon(emoji: TrackerGlyph.emoji(for: tracker, kind: nil), color: TrackerLabels.colorIdOf(tracker))
                    } else {
                        RowIcon(icon: .check, tone: .neutral)
                    }
                }
            }
        }
    }
}
