// Writes what the widgets, the controls and an intent outside the app read
// (docs/ios/port/00-conventions.md §3.17, C-222; 21-appintents-siri.md §3.5,
// §10.1): the account you're in, a moment after anything of it changes.

import Foundation
import Observation
import TrackerKit

@MainActor final class WidgetSnapshotWriter {
    /// How long changes gather before they are written. A load makes many.
    private let pause: Duration
    private let store: TrackerStore
    private let clock: any StoreClock
    private let file: URL
    /// Given what the file has of this account's.
    private let challenge: (_ last: ChallengeStandingSnapshot?) -> ChallengeStandingSnapshot?
    /// Told of each snapshot written, and the one before it.
    private let didWrite: (_ next: WidgetSnapshot, _ last: WidgetSnapshot?) -> Void
    /// What the file holds. At launch, what the app last left in it.
    private var last: WidgetSnapshot?
    /// An account that is leaving, which the store still holds.
    private var left: String?
    private var following: Task<Void, Never>?

    init(store: TrackerStore, clock: any StoreClock, file: URL, pause: Duration = .seconds(1),
         challenge: @escaping (_ last: ChallengeStandingSnapshot?) -> ChallengeStandingSnapshot?,
         didWrite: @escaping (_ next: WidgetSnapshot, _ last: WidgetSnapshot?) -> Void) {
        self.store = store
        self.clock = clock
        self.file = file
        self.pause = pause
        self.challenge = challenge
        self.didWrite = didWrite
        last = WidgetSnapshotReader(url: file).read()
    }

    deinit { following?.cancel() }

    /// From here on each change is written, once whose app it is is known.
    func follow() {
        guard following == nil else { return }
        let pause = pause
        following = Task { [weak self] in
            while !Task.isCancelled {
                let (changes, changed) = AsyncStream.makeStream(of: Void.self)
                guard let next = withObservationTracking({ self?.reading() }, onChange: { changed.finish() }) else { return }
                self?.write(next)
                for await _ in changes {}
                try? await Task.sleep(for: pause)
            }
        }
    }

    /// Writes it now: the app is leaving the front, or another day has begun.
    func write() { write(reading()) }

    /// The account you're in is leaving: from now on the file names nobody.
    func clear(_ did: String) {
        left = did
        write(reading())
    }

    /// The trackers the file has of an account; nil when it isn't that one's.
    func shown(of did: String) -> [String]? {
        guard let last, last.did == did else { return nil }
        return last.trackers.map(\.id)
    }

    /// Someone is in the app again.
    func arrived() {
        left = nil
        write()
    }

    private func reading() -> WidgetSnapshot {
        let now = clock.now()
        guard store.did != left else { return WidgetSnapshot(did: nil, writtenAt: ISOTime.string(now)) }
        return store.widgetSnapshot(now: now, challenge: challenge(last?.did == store.did ? last?.challenge : nil))
    }

    private func write(_ next: WidgetSnapshot) {
        // Nothing of the account has been read yet: what was last known stands.
        if next.did != nil, next.did == last?.did, !store.trackersReady { return }
        // An account being deleted is bound to nothing, and its file stays until
        // it is gone: an intent outside the app then says why it does nothing.
        if next.did == nil, let shown = last?.did, shown != left, !store.mayWrite(shown), !Mutant.on("widget") { return }
        if last?.says(whatIsIn: next) == true { return }
        do {
            try next.write(to: file)
        } catch {
            LogSink.system("widgets")(.error, "The widgets' snapshot wasn't written: \(error.localizedDescription)")
            return
        }
        let before = last
        last = next
        didWrite(next, before)
    }
}
