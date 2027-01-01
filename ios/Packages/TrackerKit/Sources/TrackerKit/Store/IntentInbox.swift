// What a widget, a control or an intent outside the app asked for while the
// store wasn't there to do it (docs/ios/port/00-conventions.md §3.17, C-16,
// C-219, C-223): lines in one file of the App Group, each a request with the
// time it was made and the account it was made as. The app does them through
// the store's own actions, in order, as if they had just been tapped then.
//
// A request is never done as anyone but whoever asked. Like the outbox, the
// file holds every account's and outlives signing out: one made as an account
// that isn't in now waits for it. A session the host turns down at launch must
// not cost what was tapped on a widget. What is logged about a request never
// says what it asked.

import Foundation

public struct InboxRequest: Sendable, Hashable, Codable {
    /// Every write of `TrackerIntentService` but `logWorkout` and `logRow`: a row may hold
    /// a private figure, so only the app logs one.
    public enum Kind: Sendable, Hashable, Codable {
        /// The integer the entry holds, worked out when it was asked for.
        case logNumber(trackerID: String, stored: Int)
        case setDone(trackerID: String, done: Bool)
        case clearDay(trackerID: String)
        case startClock(trackerID: String, category: String?)
        case stopClock
        case addListEntry(trackerID: String, text: String, title: String?, choice: String?)
    }

    public var id: String
    /// When it was asked for, ISO 8601.
    public var at: String
    /// The local day it is about.
    public var day: String
    public var kind: Kind
    /// The account you were in then.
    public var did: String

    public init(id: String, at: String, day: String, kind: Kind, did: String) {
        self.id = id
        self.at = at
        self.day = day
        self.kind = kind
        self.did = did
    }

    /// The request's line in the file, without its line break.
    public func encoded() throws -> Data { try JSONEncoder().encode(self) }
}

/// The file. The app's and its extensions' is one coordinated between them.
public protocol InboxFile: Sendable {
    func append(_ line: Data) throws
    /// The lines `isTaken` says, out of the file as one step; the others stay,
    /// in their order.
    func take(where isTaken: (Data) -> Bool) throws -> [Data]
}

@MainActor public final class IntentInbox {
    private let file: any InboxFile
    private let store: TrackerStore
    private let log: LogSink

    public init(file: any InboxFile, store: TrackerStore, log: LogSink) {
        self.file = file
        self.store = store
        self.log = log
    }

    /// Does what was asked for since, oldest first. For the app to call once
    /// an account is bound, when it comes to the front, and as one leaves.
    ///
    /// Nothing is taken out of the file with nobody signed in, nor while the
    /// account's records haven't been read at all, since no request could find
    /// its tracker. One whose tracker a load couldn't read waits for the next,
    /// and what was asked of the clock after it does too.
    public func drain() {
        guard let did = store.did, store.trackersReady else { return }
        let lines: [Data]
        var clockWaits = false
        do {
            lines = try file.take { line in
                guard let request = Self.request(line) else { return true }
                guard JSText.utf8Equal(request.did, did) else { return false }
                let isUnread = request.trackerID.map { store.tracker(byUri: $0) == nil && !store.isTrackerGone($0) } ?? false
                if request.isClock { clockWaits = clockWaits || isUnread }
                return !(isUnread || request.isClock && clockWaits)
            }
        } catch {
            log(.warning, "intent inbox: not read")
            return
        }
        guard !lines.isEmpty else { return }
        let mine = lines.compactMap(Self.request)
        if mine.count < lines.count { log(.warning, "intent inbox: \(lines.count - mine.count) unreadable, dropped") }
        replay(mine)
    }

    /// Drops what was asked as an account that leaves this device for good.
    /// None of it is done.
    public func drop(_ did: String) {
        do {
            _ = try file.take { line in Self.request(line).map { JSText.utf8Equal($0.did, did) } ?? false }
        } catch {
            log(.warning, "intent inbox: not cleared")
        }
    }

    /// Whether anything asked as an account is still here, or can't be read.
    public func holds(_ did: String) -> Bool {
        var isHeld = false
        do {
            _ = try file.take { line in
                if let request = Self.request(line), JSText.utf8Equal(request.did, did) { isHeld = true }
                return false
            }
        } catch {
            return true
        }
        return isHeld
    }

    private static func request(_ line: Data) -> InboxRequest? {
        try? JSONDecoder().decode(InboxRequest.self, from: line)
    }

    private func replay(_ requests: [InboxRequest]) {
        let timed = requests.compactMap { request in
            JSDate.parse(request.at, cal: store.clock.cal).map { (request: request, at: $0) }
        }
        if timed.count < requests.count { log(.warning, "intent inbox: \(requests.count - timed.count) with no time, dropped") }
        /// A stop done with the start before it.
        var done: Set<Int> = []
        var missing = 0
        for (i, (request, at)) in timed.enumerated() where !done.contains(i) {
            switch request.kind {
            case .stopClock:
                store.stopClock(at: at)
                continue
            case .startClock(let id, let category):
                guard let tracker = store.tracker(byUri: id) else { break }
                // Archived since, or past the free limit: it takes no clock.
                if store.refuseReadOnly(tracker) != nil { continue }
                let next = timed.indices.dropFirst(i + 1).first { timed[$0].request.isClock }
                if let next, let running = store.runningTimer, began(running, after: timed[next].at) {
                    // Started and stopped before the clock that runs now
                    // began, on this device or another: a session that is over.
                    logSession(tracker, category, from: at, to: timed[next].at)
                    if timed[next].request.kind == .stopClock { done.insert(next) }
                } else {
                    store.startClock(tracker, category: category, at: at)
                }
                continue
            case .logNumber(let id, let stored):
                guard let tracker = store.tracker(byUri: id) else { break }
                store.logNumber(tracker, value: stored, date: request.day, at: at)
                continue
            case .setDone(let id, let isDone):
                guard let tracker = store.tracker(byUri: id) else { break }
                setDone(tracker, isDone, on: request.day, at: at)
                continue
            case .clearDay(let id):
                guard let tracker = store.tracker(byUri: id) else { break }
                store.clearDay(tracker, date: request.day)
                continue
            case .addListEntry(let id, let text, let title, let choice):
                guard let tracker = store.tracker(byUri: id) else { break }
                store.addListEntry(tracker, text: text, title: title, choice: choice, date: request.day, at: at)
                continue
            }
            missing += 1
        }
        if missing > 0 { log(.info, "intent inbox: \(missing) for a tracker that is gone, dropped") }
    }

    /// `tapToggle` and `untapToggle`, without the tap: it was felt when it was
    /// made. One already as asked stays as it is.
    private func setDone(_ tracker: RepoRecord, _ isDone: Bool, on day: String, at: Date) {
        let held = store.readEntries(for: tracker.uri).last { $0.value["date"]?.stringValue == day }
        if (held?.dayValue.value ?? 0 >= 1) == isDone { return }
        if isDone { store.logNumber(tracker, value: 1, date: day, at: at) } else { store.clearDay(tracker, date: day) }
    }

    /// One under a second logs nothing, as a clock stopped at once doesn't.
    private func logSession(_ tracker: RepoRecord, _ category: String?, from start: Date, to end: Date) {
        guard jsRound(end.timeIntervalSince(start)) >= 1 else { return }
        store.addTimeEntry(tracker, startedAt: ISOTime.string(start), endedAt: ISOTime.string(end), category: category)
    }

    private func began(_ running: RunningClock, after at: Date) -> Bool {
        JSDate.parse(running.startedAt, cal: store.clock.cal).map { $0 > at } ?? false
    }
}

private extension InboxRequest {
    var isClock: Bool {
        switch kind {
        case .startClock, .stopClock: true
        case .logNumber, .setDone, .clearDay, .addListEntry: false
        }
    }

    /// The tracker it is for; nil for a stop, which names none.
    var trackerID: String? {
        switch kind {
        case .logNumber(let id, _), .setDone(let id, _), .clearDay(let id), .startClock(let id, _),
             .addListEntry(let id, _, _, _): id
        case .stopClock: nil
        }
    }
}
