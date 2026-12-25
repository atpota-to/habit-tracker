// What each widget draws, and when again (docs/ios/port/21-appintents-siri.md
// §10): from the snapshot alone, for days the app isn't opened on.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GlanceTimelineTests {
    private static let cal = HomeBench.cal
    private let now = HomeBench.at("2026-10-24T20:20")
    private static let teeth = TrackerSnapshot(id: "teeth", name: "Teeth", substrate: .number, inputMethod: "toggle")

    private func snapshot(did: String? = "did:plc:me", isRead: Bool = true, checkinsRead: Bool = true, trackers: [TrackerSnapshot] = [teeth],
                          checkins: [CheckinSnapshot] = [], moments: [CheckinMoment] = [], pausedUntil: Date? = nil,
                          challenge: ChallengeStandingSnapshot? = nil) -> WidgetSnapshot {
        WidgetSnapshot(did: did, writtenAt: "2026-10-24T19:00:00.000Z", day: "2026-10-24", isRead: isRead, checkinsRead: checkinsRead, trackers: trackers,
                       checkins: checkins, doneToday: trackers.map(\.id), nextCheckin: moments.first?.checkin, checkinMoments: moments,
                       pausedUntil: pausedUntil, today: DayProgressSnapshot(done: trackers.count, total: trackers.count, remaining: []),
                       challenge: challenge)
    }

    private func words<V>(_ moments: [GlanceMoment<V>]) -> [String?] {
        moments.map { if case .nothing(let words, _) = $0.reading { words } else { nil } }
    }

    /// Never the last account's, and never "none" for what hasn't been read.
    @Test func nothingToRead() {
        for nobody in [nil, snapshot(did: nil), WidgetSnapshot(did: nil, writtenAt: "")] {
            #expect(words(GlanceTimeline.today(nobody, now: now, cal: Self.cal)) == ["Open the app and sign in first."])
            #expect(words(GlanceTimeline.nextCheckin(nobody, now: now)) == ["Open the app and sign in first."])
            #expect(words(GlanceTimeline.challenge(nobody, now: now, cal: Self.cal)) == ["Open the app and sign in first."])
        }
        let unread = snapshot(isRead: false, trackers: [])
        #expect(words(GlanceTimeline.today(unread, now: now, cal: Self.cal)) == ["Your trackers haven’t loaded yet."])
        #expect(words(GlanceTimeline.nextCheckin(unread, now: now)) == ["Your trackers haven’t loaded yet."])
    }

    @Test func todayAndTomorrow() {
        let moments = GlanceTimeline.today(snapshot(), now: now, cal: Self.cal)
        #expect(moments.map(\.date) == [now, HomeBench.at("2026-10-25T00:00")])
        #expect(moments.map { $0.reading.value?.done } == [1, 0] && moments.map { $0.reading.value?.total } == [1, 1])
        // The day the clocks go back is one hour longer.
        let sunday = GlanceTimeline.today(snapshot(), now: HomeBench.at("2026-10-25T00:30"), cal: Self.cal)
        #expect(sunday.last?.date == HomeBench.at("2026-10-26T00:00"))
        #expect(words(GlanceTimeline.today(snapshot(trackers: []), now: now, cal: Self.cal)).first == "There are no trackers for today.")
    }

    /// Santiago's clocks go forward at midnight, so that Sunday starts at one
    /// in the morning, and the Monday after it at midnight all the same.
    @Test func afterADayWithNoMidnight() throws {
        let cal = JSCalendar(timeZone: try #require(TimeZone(identifier: "America/Santiago")))
        func tomorrow(_ hour: Int, _ day: Int) -> Date? { GlanceTimeline.today(snapshot(), now: cal.make(2026, 8, day, hour), cal: cal).last?.date }
        #expect(cal.parts(of: cal.startOfDay(cal.make(2026, 8, 6, 12))).hour == 1)
        #expect(tomorrow(12, 6) == cal.make(2026, 8, 7))
        #expect(tomorrow(23, 5) == cal.make(2026, 8, 6, 1))
        #expect(tomorrow(0, 5) == cal.make(2026, 8, 6, 1))
    }

    /// One that fills in is no more to do in an area than in the whole day,
    /// though a hand can log it too.
    @Test func anAreaWithOneThatFillsIn() {
        let water = TrackerSnapshot(id: "water", name: "Water", substrate: .number, inputMethod: "counter", fillsIn: true)
        let area = FolderSnapshot(id: "body", name: "Body", memberIDs: ["teeth", "water"], reading: "")
        func today(_ done: [String]) -> TodayGlance {
            let left = done.contains("teeth") ? [] : [Self.teeth]
            let read = WidgetSnapshot(did: "did:plc:me", writtenAt: "2026-10-24T19:00:00.000Z", day: "2026-10-24", isRead: true, trackers: [Self.teeth, water], folders: [area],
                                      doneToday: done, today: DayProgressSnapshot(done: done.count, total: done.count + left.count, remaining: left))
            return TodayGlance(read, areas: ["body"], now: now, cal: Self.cal)
        }
        let none = today([]), one = today(["water"]), both = today(["teeth", "water"])
        #expect(none.area == area && [none.done, none.total] == [0, 1])
        #expect([one.done, one.total] == [1, 2] && [both.done, both.total] == [2, 2])
    }

    @Test func theNextCheckins() {
        func next(_ line: String) -> NextCheckinSnapshot { NextCheckinSnapshot(id: "a", name: "Evening check-in", line: line) }
        let moments = [CheckinMoment(from: HomeBench.at("2026-10-24T00:00"), checkin: next("1 to go")),
                       CheckinMoment(from: HomeBench.at("2026-10-24T23:00"), checkin: nil), CheckinMoment(from: HomeBench.at("2026-10-25T08:00"), checkin: next("Next at 20:30"))]
        let checkin = CheckinSnapshot(id: "a", name: "Evening", trackerCount: 1)
        let drawn = GlanceTimeline.nextCheckin(snapshot(checkins: [checkin], moments: moments), now: now)
        #expect(drawn.map(\.date) == [now, moments[1].from, moments[2].from])
        #expect(drawn.map { $0.reading.value?.line } == ["1 to go", nil, "Next at 20:30"] && words(drawn)[1] == "Nothing to ask right now.")
        // Written days ago, it goes on from where it is.
        #expect(GlanceTimeline.nextCheckin(snapshot(checkins: [checkin], moments: moments), now: HomeBench.at("2026-10-26T09:00")).map { $0.reading.value?.line } == ["Next at 20:30"])
        #expect(words(GlanceTimeline.nextCheckin(snapshot(), now: now)) == ["No check-ins yet."])
        #expect(words(GlanceTimeline.nextCheckin(snapshot(checkinsRead: false), now: now)) == ["Your check-ins haven’t loaded yet."])
        let paused = snapshot(checkins: [checkin], moments: [CheckinMoment(from: HomeBench.at("2026-10-24T00:00"), checkin: nil)],
                              pausedUntil: HomeBench.at("2026-10-26T09:00"))
        #expect(words(GlanceTimeline.nextCheckin(paused, now: now)) == ["Check-ins are paused."])
        #expect(words(GlanceTimeline.nextCheckin(paused, now: HomeBench.at("2026-10-26T09:00"))) == ["Nothing to ask right now."])
    }

    @Test func aChallenge() {
        let standing = ChallengeStandingSnapshot(challenge: ChallengeSnapshot(id: "c", name: "October distance", ruleLine: "100 km"), rank: 3, of: 6,
                                                 figure: "47.6 km", gapLine: "4.4 km to 2nd", endsOn: "2026-10-31")
        let drawn = GlanceTimeline.challenge(snapshot(challenge: standing), now: now, cal: Self.cal)
        #expect(drawn.map(\.date) == [now, HomeBench.at("2026-11-01T00:00")] && drawn.map { $0.reading.value?.line } == ["4.4 km to 2nd", "Ended"])
        #expect(words(GlanceTimeline.challenge(snapshot(), now: now, cal: Self.cal)) == ["The challenge you’re in that ends soonest shows here."])
    }
}
