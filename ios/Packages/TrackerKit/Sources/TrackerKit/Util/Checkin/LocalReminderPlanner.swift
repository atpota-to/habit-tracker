// Which check-in reminders to have waiting (docs/ios/port/03-services.md §2.9,
// §3.9; vectors §5.14; C-11, C-12). The web needs a server to wake a browser;
// an iPhone schedules its own notifications, so its times stay on it, it works
// offline, and it makes no backend call. The app's `ReminderCenter` puts this
// plan in the notification centre and re-plans when anything in it may have
// changed.
//
// THE MOMENTS are the check-in model's (`CheckinModel.occurrencesFor`), read
// in the schedule's own zone and walked one after another as the reminder
// server walks them (`backend/lib/push-schedule.js#nextMoment`), so a phone
// and a browser remind together.
//
// WHAT IS LEFT OUT. A local notification can't be called back as it fires, so
// a moment inside a pause and one whose occurrence is finished are left out
// when the plan is made. iOS keeps at most 64 waiting requests an app: the
// earliest `limit` are kept.

import Foundation

/// One notification to have waiting.
public struct PlannedReminder: Sendable, Equatable {
    /// `checkin.<id>.<date>.<n>`.
    public var identifier: String
    /// Epoch milliseconds.
    public var fireAt: Int
    public var title: String
    public var body: String
    /// `checkin-<id>`: one stack per check-in.
    public var threadId: String
    /// The web push's payload; `url` is where a press goes.
    public var userInfo: JSONObject
    public var checkinId: String
    /// The occurrence it is for: its day and its slot.
    public var date: String
    public var n: Int

    public init(identifier: String, fireAt: Int, title: String, body: String, threadId: String, userInfo: JSONObject,
                checkinId: String, date: String, n: Int) {
        self.identifier = identifier
        self.fireAt = fireAt
        self.title = title
        self.body = body
        self.threadId = threadId
        self.userInfo = userInfo
        self.checkinId = checkinId
        self.date = date
        self.n = n
    }
}

public struct LocalReminderPlanner: Sendable {
    /// How far ahead the plan reaches.
    public let horizonDays: Int
    /// iOS keeps at most 64 waiting; the rest is headroom.
    public let limit: Int
    /// Reads a pause's end written with no offset; the moments are read in
    /// each schedule's own zone.
    public let cal: JSCalendar

    /// `LOOKAHEAD_DAYS`: a week of days that don't run, plus the day before
    /// and after.
    static let lookaheadDays = 9

    public init(horizonDays: Int = 7, limit: Int = 60, cal: JSCalendar) {
        self.horizonDays = horizonDays
        self.limit = limit
        self.cal = cal
    }

    /// The reminders of these check-ins after `now` (epoch ms), earliest
    /// first, then by identifier. `isFinished` takes an occurrence's rkey.
    public func plan(_ schedules: [ReminderSchedule], now: Int, isFinished: (_ rkey: String) -> Bool) -> [PlannedReminder] {
        let end = now + horizonDays * JSEpoch.msPerDay
        var planned: [PlannedReminder] = []
        for s in schedules {
            var after = now
            while let moment = Self.nextMoment(s, after: after), moment.at < end {
                after = moment.at
                guard !Reminders.isPausedAt(paused: s.paused, pausedUntil: s.pausedUntil, at: JSEpoch.date(ms: moment.at), cal: cal),
                      let rkey = occurrenceRkey(checkinId: s.checkinId, date: moment.date, n: moment.n), !isFinished(rkey)
                else { continue }
                planned.append(Self.reminder(s, moment))
            }
        }
        return Array(planned.stableSorted { ($0.fireAt, $0.identifier) < ($1.fireAt, $1.identifier) }.prefix(max(0, limit)))
    }

    /// One moment to remind at: `at` in epoch ms.
    typealias Moment = (date: String, n: Int, at: Int)

    /// `momentsForDay`: the moments of one civil day in the schedule's zone,
    /// ascending; none for a kind without moments or a zone nobody knows.
    static func moments(_ s: ReminderSchedule, day: String) -> [Moment] {
        guard let model = model(s) else { return [] }
        return moments(s, model, day)
    }

    /// `nextMoment`: the first moment strictly after an instant, or nil when
    /// the coming days have none. Pauses aren't looked at here.
    static func nextMoment(_ s: ReminderSchedule, after: Int) -> Moment? {
        guard let model = model(s), let today = CheckinModel.number(ofDay: model.dayKey(JSEpoch.date(ms: after)))
        else { return nil }
        var best: Moment?
        // From yesterday, whose window can run past midnight.
        for i in 0 ... lookaheadDays {
            let day = CheckinModel.text(ofDay: today - 1 + i)
            for moment in moments(s, model, day) where moment.at > after && moment.at < best?.at ?? .max {
                best = moment
            }
            // Moments only move forward from day to day, and a day's can spill
            // into the next: one more day, then stop.
            if let best, i > 0, day > best.date { break }
        }
        return best
    }

    private static func model(_ s: ReminderSchedule) -> CheckinModel? {
        guard Reminders.kinds.contains(where: { $0.rawValue == s.kind }), !s.timezone.isEmpty, s.timezone.utf16.count <= 64,
              let zone = TimeZone(identifier: s.timezone) else { return nil }
        return CheckinModel(cal: JSCalendar(timeZone: zone))
    }

    private static func moments(_ s: ReminderSchedule, _ model: CheckinModel, _ day: String) -> [Moment] {
        let checkin = CheckinDef(raw: [
            "id": .string(s.checkinId),
            "schedule": ["kind": .string(s.kind), "count": .int(s.count), "days": s.days.json],
        ])
        return model.occurrencesFor(checkin, device: CheckinDevice(times: s.times, window: s.window), day: day)
            .compactMap { slot in
                guard let at = slot.at, let date = slot.date, let n = slot.n else { return nil }
                return (date, n, JSEpoch.ms(at))
            }
    }

    private static func reminder(_ s: ReminderSchedule, _ m: Moment) -> PlannedReminder {
        let title = Reminders.notificationTitle(s.name)
        let thread = Reminders.notificationThread(s.checkinId)
        return PlannedReminder(
            identifier: "checkin.\(s.checkinId).\(m.date).\(m.n)", fireAt: m.at, title: title, body: "", threadId: thread,
            userInfo: [
                "v": 1, "kind": "checkin-reminder", "title": .string(title), "body": "",
                "url": .string(Reminders.deepLink(s.checkinId)), "tag": .string(thread), "checkinId": .string(s.checkinId),
                "date": .string(m.date), "n": .int(m.n), "at": .int(m.at),
            ],
            checkinId: s.checkinId, date: m.date, n: m.n)
    }
}
