// Suggest, beside each question in a check-in's setup
// (docs/ios/port/11-screens-home-checkin.md §7.1, 22 §11.4): it asks the
// on-device model for another way to put it and fills the field in. The person
// saves it, or doesn't.

import Observation
import SwiftUI
import TrackerIntelligence
import TrackerKit

@MainActor @Observable final class QuestionSuggestions {
    /// The question under which something is said: that it was suggested, for as
    /// long as it stands as it came, or why there is none.
    private struct Said {
        var uri: String
        var words: String
        /// The field's words when it was said.
        var over: String
    }

    private let intelligence: IntelligenceService
    private let device: DeviceWord
    private var said: Said?
    private(set) var asking: Set<String> = []
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]
    /// What was suggested for each tracker while the page is up, so that the
    /// next press says it another way.
    @ObservationIgnored private var offered: [String: [String]] = [:]

    init(_ intelligence: IntelligenceService, device: DeviceWord) {
        self.intelligence = intelligence
        self.device = device
    }

    var isOffered: Bool { intelligence.isReady }

    func prepare() { intelligence.prepare(for: .question) }

    func isAsking(_ uri: String) -> Bool { asking.contains(uri) }

    /// Under the field, which now holds `words`.
    func note(_ uri: String, holding words: String) -> String? {
        said.flatMap { $0.uri == uri && $0.over == words ? $0.words : nil }
    }

    /// - Parameters:
    ///   - field: What is in the field, nil once it is gone.
    ///   - fill: Puts a question in it.
    func suggest(
        for tracker: TrackerRef, instead usual: String, viewer: UnitsViewer, field: @escaping @MainActor () -> String?,
        fill: @escaping @MainActor (String) -> Void
    ) {
        let uri = tracker.uri
        guard tasks[uri] == nil, let before = field() else { return }
        said = nil
        asking.insert(uri)
        let facts = QuestionFacts(tracker, asked: [usual] + offered[uri, default: []] + [before], viewer: viewer)
        tasks[uri] = Task { [weak self, intelligence] in
            let answer: Result<String?, IntelligenceFailure>
            do throws(IntelligenceFailure) {
                answer = .success(try await intelligence.question(about: facts))
            } catch {
                answer = .failure(error)
            }
            guard let self, !Task.isCancelled else { return }
            tasks[uri] = nil
            asking.remove(uri)
            // Typed in meanwhile, or taken out of the check-in: it is theirs.
            guard field() == before else { return }
            switch answer {
            case .success(let question?):
                offered[uri, default: []].append(question)
                fill(question)
                say(IntelligenceWords.label(device), under: uri, holding: question)
                AccessibilityNotification.Announcement(question).post()
            case .failure(.cancelled):
                break
            // Nobody typed the facts, so there is nothing to shorten.
            case .success(nil), .failure(.tooLong):
                fail(IntelligenceWords.suggestFailed, uri, before)
            case .failure(let failure):
                // The button goes with the model, and there is nothing to say.
                if isOffered { fail(failure.words ?? IntelligenceWords.suggestFailed, uri, before) }
            }
        }
    }

    private func fail(_ words: String, _ uri: String, _ over: String) {
        say(words, under: uri, holding: over)
        AccessibilityNotification.Announcement(words).post()
    }

    private func say(_ words: String, under uri: String, holding over: String) {
        said = Said(uri: uri, words: words, over: over)
    }

    /// The page was left, or its changes thrown away.
    func stop() {
        for task in tasks.values { task.cancel() }
        tasks = [:]
        asking = []
        said = nil
    }
}

/// A tracker's question with Suggest over its field; the field alone where
/// nothing can be suggested.
struct CheckinQuestionField: View {
    let model: CheckinSetupViewModel
    let row: OrderRow
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if let suggestions = model.suggestions, suggestions.isOffered {
            let note = suggestions.note(row.uri, holding: model.question(row))
            VStack(alignment: .leading, spacing: 0) {
                heading(suggestions)
                field(hideLabel: true, hint: note)
            }
            // The first of them brings the Save bar up.
            .keptInSight(while: suggestions.isAsking(row.uri), saying: note)
            .onAppear { suggestions.prepare() }
        } else {
            field(hideLabel: false, hint: nil)
        }
    }

    private func heading(_ suggestions: QuestionSuggestions) -> some View {
        let isAsking = suggestions.isAsking(row.uri)
        let arrangement = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.s2))
        return arrangement {
            FieldLabel(Self.label).namesItsControl().frame(maxWidth: .infinity, alignment: .leading).reportsSuggestion()
            Button(IntelligenceWords.suggest) { model.suggest(row) }
                .buttonStyle(.concept(.text, size: .sm, busy: isAsking, busyLabel: IntelligenceWords.suggesting))
                .accessibilityLabel(Text(verbatim: IntelligenceWords.suggest(for: row.name)))
        }
        .environment(\.controlsShareALine, !textSize.isAccessibilitySize)
    }

    private static let label = "Question"

    private func field(hideLabel: Bool, hint: String?) -> some View {
        ConceptField(
            label: Self.label, name: "Question for \(row.name)", hideLabel: hideLabel,
            text: Binding { model.question(row) } set: { words in model.edit { $0.prompts[row.uri] = words } },
            prompt: model.defaultQuestion(row), hint: hint, maxLength: SettingsWords.promptMax)
    }
}
