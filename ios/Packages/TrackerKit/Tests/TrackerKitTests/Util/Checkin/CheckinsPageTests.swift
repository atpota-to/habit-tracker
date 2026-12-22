// The page of check-ins (docs/ios/port/11-screens-home-checkin.md §6;
// `src/screens/checkins/Checkins.jsx`): its stages, its rows, and a move by its
// buttons and by a drag.

import Foundation
import Testing
@testable import TrackerKit

struct CheckinsPageTests {
    private static let evening = CheckinDef(raw: [
        "id": "evening", "name": "Evening", "trackers": ["at://a/run", "at://a/mood"],
        "schedule": ["kind": "times", "count": 1, "days": [1, 2, 3, 4, 5, 6, 7]],
    ])
    private static let lunch = CheckinDef(raw: [
        "id": "lunch", "name": "Lunch", "trackers": ["at://a/run"], "paused": true, "schedule": ["kind": "count", "count": 2, "period": "week"],
    ])
    private static let morning = CheckinDef(raw: ["id": "morning", "name": "Morning", "trackers": [], "schedule": ["kind": "anytime"]])
    private static let run = TrackerRef(uri: "at://a/run", rkey: "run", collection: "to.atpota.tracker.number", value: ["name": "Run"])

    private static func page(_ list: [CheckinDef]?, known: Bool = true, settled: Bool = true) -> CheckinsPage {
        let value = list.map { CheckinsValue(raw: ["checkins": .array($0.map { .object($0.raw) })]) }
        return CheckinsPage(checkins: value, known: known, settled: settled, trackers: [run], health: [:]) {
            $0 == "evening" ? CheckinDevice(times: ["20:30"]) : CheckinDevice()
        }
    }

    /// A read that failed is never told as none.
    @Test func stages() {
        #expect(Self.page(nil, known: false, settled: false).stage == .loading)
        #expect(Self.page(nil, known: false).stage == .unloaded)
        #expect(Self.page(nil).stage == .empty)
        #expect(Self.page([]).stage == .empty)
        #expect(Self.page([], known: false, settled: false).stage == .empty)
        #expect(Self.page([Self.evening], known: false, settled: false).stage == .list)
    }

    @Test func rows() {
        let page = Self.page([Self.evening, CheckinDef(raw: ["name": "No id"]), Self.lunch, Self.morning])
        #expect(page.rows == [
            .init(id: "evening", title: "Evening", subtitle: "Every day at 20:30 · 1 tracker"),
            .init(id: "lunch", title: "Lunch", subtitle: "Paused · Twice a week · 1 tracker"),
            .init(id: "morning", title: "Morning", subtitle: "When you start it · No trackers"),
        ])
        #expect(page.canReorder && !page.isFull)
        #expect(!Self.page([Self.evening]).canReorder)
        let many = (1 ... 32).map { CheckinDef(raw: ["id": .string("c\($0)")]) }
        #expect(Self.page(many).isFull && !Self.page(Array(many.dropLast())).isFull)
    }

    @Test func movesByOnePlace() {
        let page = Self.page([Self.evening, Self.lunch, Self.morning])
        #expect(page.moving("lunch", by: -1) == .init(ids: ["lunch", "evening", "morning"], said: "Lunch moved up, 1 of 3."))
        #expect(page.moving("lunch", by: 1) == .init(ids: ["evening", "morning", "lunch"], said: "Lunch moved down, 3 of 3."))
        #expect(page.moving("evening", by: -1) == nil && page.moving("morning", by: 1) == nil && page.moving("gone", by: 1) == nil)
    }

    @Test func dropsWhereItIsLet() {
        let page = Self.page([Self.evening, Self.lunch, Self.morning])
        #expect(page.dropping("morning", before: "evening") == .init(ids: ["morning", "evening", "lunch"], said: "Morning moved up, 1 of 3."))
        #expect(page.dropping("evening", before: "morning") == .init(ids: ["lunch", "evening", "morning"], said: "Evening moved down, 2 of 3."))
        #expect(page.dropping("evening", before: nil) == .init(ids: ["lunch", "morning", "evening"], said: "Evening moved down, 3 of 3."))
        // Where it was.
        #expect(page.dropping("evening", before: "lunch") == nil && page.dropping("morning", before: nil) == nil)
        #expect(page.dropping("evening", before: "evening") == nil && page.dropping("gone", before: nil) == nil)
    }
}
