// A check-in over the store (docs/ios/port/11-screens-home-checkin.md §4.7,
// §5; the store's side of `src/hooks/useCheckinFlow.js` and
// `src/screens/checkin/CheckinDone.jsx`): what `CheckinFlowEngine` and the
// summary read, and the store action behind each thing the engine asks for.
// The screen adds what isn't the store's: how long it has waited, loading
// again, and where to go when the check-in is over.

import Foundation

public extension TrackerStore {
    /// A check-in's words, in the reader's units.
    var checkinFlow: CheckinFlow {
        CheckinFlow(model: CheckinModel(cal: clock.cal), words: DateWords(locale: clock.locale, cal: clock.cal), locale: clock.locale,
                    viewer: unitsViewer)
    }

    /// What the engine reads.
    ///
    /// - Parameters:
    ///   - waited: `CheckinFlowEngine.loadWait` has passed since the screen
    ///     opened.
    ///   - health: `HealthDeviceStore`'s entries, by tracker URI.
    func checkinReading(for id: String, waited: Bool, health: [String: HealthDeviceEntry]) -> CheckinFlowEngine.Reading {
        CheckinFlowEngine.Reading(
            flow: checkinFlow, now: clock.now(), status: status, settledAt: settledAt, checkinsKnown: checkinsKnown,
            online: sync.online, waited: waited, checkins: checkins?.checkins, records: checkinRecords.map(OccurrenceRecord.init),
            trackers: trackers, health: health, entriesByTracker: entriesByTracker, running: runningTimer, partsWritable: privatePartSpace != nil,
            device: device.settings(for: id), laterFor: device.laterReading, letGo: device.letGoSet)
    }

    /// Performs an effect of the engine's with the action it names. `refresh`,
    /// `showSummary` and `done` are the screen's, and nothing happens here.
    @discardableResult
    func perform(_ effect: CheckinFlowEngine.Effect) -> OkResult? {
        let done = OkResult(ok: true)
        switch effect {
        case let .startOccurrence(id, date, n):
            return startOccurrence(id, date: date, n: n).map { OkResult(ok: true, rkey: $0.rkey) }
        case let .answerOccurrence(rkey, tracker, entry): return answerOccurrence(rkey, trackerUri: tracker, entryRkey: entry)
        case let .skipOccurrence(rkey, tracker): return skipOccurrence(rkey, trackerUri: tracker)
        case let .unanswerOccurrence(rkey, tracker, reopen): return unanswerOccurrence(rkey, trackerUri: tracker, reopen: reopen)
        case let .finishOccurrence(rkey): return finishOccurrence(rkey)

        case let .logNumber(t, value, date, note): return logNumber(t, value: value, op: .set, date: date, note: note)
        case let .editDay(t, date, value, note): return editDay(t, date: date, value: value, note: note.map { .some($0) })
        case let .clearDay(t, date, own): return OkResult(ok: true, removed: clearDay(t, date: date, own: own))
        case let .addListEntry(t, text, choice, date): return addListEntry(t, text: text, choice: choice, date: date)
        case let .editListEntry(t, e, text, choice):
            return editListEntry(t, entry: e, text: text.map { .some($0) }, choice: choice.map { .some($0) })
        case let .deleteListEntry(t, e): deleteListEntry(t, entry: e)
        case let .addRow(t, fields, date, note): return addRow(t, fields: fields.map(FieldValue.init(raw:)), date: date, note: note)
        case let .editRow(t, e, fields, note):
            return editRow(t, entry: e, fields: fields?.map(FieldValue.init(raw:)), note: note.map { .some($0) })
        case let .deleteRow(t, e): deleteRow(t, entry: e)
        case let .addTimeEntry(t, startedAt, endedAt, seconds, category, note):
            return addTimeEntry(t, startedAt: startedAt, endedAt: endedAt, category: category, note: note, durationSeconds: seconds)
        case let .editTimeEntry(t, e, endedAt, category, note):
            return editTimeEntry(t, entry: e, endedAt: endedAt, category: category.map { .some($0) }, note: note.map { .some($0) })
        case let .deleteTimeEntry(t, e): deleteTimeEntry(t, entry: e)
        case let .restoreEntry(t, e): restoreEntry(t, entry: e)

        case let .startClock(t, category, note): return startClock(t, category: category, note: note)
        case .stopClock: return stopClock()
        case .cancelClock: cancelClock()
        case let .restoreClock(running): return restoreClock(running)
        case let .setClockNote(note): setClockNote(note)
        case let .toggleMilestone(t, id): return toggleMilestone(t, id: id)

        case let .setLater(id, date, tracker, on): device.setLater(id, date: date, trackerUri: tracker, on: on)
        case .refresh, .showSummary, .done: return nil
        }
        return done
    }

    /// A check-in's summary, and what to say while there is none.
    ///
    /// - Parameters:
    ///   - rkey: the occurrence it was opened for; else, or once that one is
    ///     gone, the newest of today's or yesterday's.
    ///   - health: `HealthDeviceStore`'s entries, by tracker URI.
    func checkinSummary(for id: String, rkey: String?, now: Date, desktop: Bool,
                        health: [String: HealthDeviceEntry]) -> (state: CheckinSummaryState, summary: CheckinSummary?) {
        let flow = checkinFlow, checkin = checkin(byId: id), records = checkinRecords.map(OccurrenceRecord.init)
        let given = rkey.flatMap { rkey in records.first { $0.rkey.map { JSText.utf8Equal($0, rkey) } ?? false } }
        let occurrence = given ?? flow.summaryOccurrence(checkinId: id, records: records, today: flow.model.dayKey(now))
        let state = CheckinSummaryState(status: status, found: checkin != nil, occurred: occurrence != nil, known: checkinsKnown,
                                        settled: settledAt != nil, online: sync.online, name: CheckinFlow.screenName(checkin))
        guard state == .ready, let checkin, let occurrence else { return (state, nil) }
        let date = flow.model.readOccurrence(occurrence)?.date, setup = checkins?.checkins
        return (state, CheckinSummary(flow, CheckinSummary.Reading(
            checkin: checkin, occurrence: occurrence, records: records, trackers: CheckinModel.askable(trackers, health: health),
            entriesByTracker: entriesByTracker,
            later: date.map { device.later(for: id, date: $0) } ?? [],
            streak: CheckinOptions(pausedUntil: setup?.pausedUntil, pauses: setup?.pauses, device: device.settings(for: id)),
            running: runningTimer, now: now, partsState: partsState, desktop: desktop)))
    }

    /// The summary as a post for the composer; nil when nothing was answered.
    func checkinShare(_ summary: CheckinSummary, session: ShareSession?) -> SharePayload? {
        summary.share(showsStreak: showStreak, session: session, links: links)
    }
}
