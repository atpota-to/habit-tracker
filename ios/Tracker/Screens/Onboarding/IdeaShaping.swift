// First run's typed ideas, shaped by the on-device model where there is one
// (docs/ios/port/11-screens-home-checkin.md §9.1, 22 §11.2): each starts as a
// yes or no, and the kind its words suggest takes that one's place when it
// comes. Nothing on the page waits for it.

import Observation
import TrackerIntelligence
import TrackerKit

@MainActor @Observable final class IdeaShaping {
    /// One was, so the page says whose suggestion it is.
    private(set) var hasShaped = false
    let device: DeviceWord
    @ObservationIgnored private let intelligence: IntelligenceService
    /// Asked about, by id: once each, whatever came of it.
    @ObservationIgnored private var asked: Set<String> = []
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]

    init(_ intelligence: IntelligenceService, device: DeviceWord) {
        self.intelligence = intelligence
        self.device = device
    }

    func prepare() { intelligence.prepare(for: .idea) }

    /// Asks about the ones typed since.
    ///
    /// - Parameter shaped: Takes an idea with its shape.
    func shape(_ typed: [FirstRunIdea], clock: any StoreClock, system: UnitSystem, shaped: @escaping @MainActor (FirstRunIdea) -> Void) {
        guard intelligence.isReady else { return }
        for idea in typed where asked.insert(idea.id).inserted {
            tasks[idea.id] = Task { [weak self, intelligence] in
                let shape = try? await intelligence.idea(for: idea.label)
                guard let self, !Task.isCancelled else { return }
                tasks[idea.id] = nil
                guard let shape, let better = IdeaSpec.idea(idea, shape, now: clock.now(), system: system, cal: clock.cal) else { return }
                hasShaped = true
                shaped(better)
            }
        }
    }

    /// The ideas were left: one still being shaped stays a yes or no, since
    /// nothing after them shows what it would become. Coming back asks again.
    func pause() {
        for (id, task) in tasks {
            task.cancel()
            asked.remove(id)
        }
        tasks = [:]
    }
}
