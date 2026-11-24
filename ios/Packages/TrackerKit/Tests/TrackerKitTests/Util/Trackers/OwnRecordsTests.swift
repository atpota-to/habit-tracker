import Foundation
import Testing
import TrackerKit

/// `OwnRecords.ownRecordsState` (05 §2.36): whether the store's lists of
/// your own social records are the whole of them, with 05 §5.18's rows
/// (check-social-models and generated) and the web's answers over every
/// store state (`js-kept-page-states.json`).
@Suite struct OwnRecordsTests {
    private typealias F = JSAnalyticsFixture
    private typealias X = JSKeptPageFixture

    private static let one = Date(timeIntervalSince1970: 1)
    private static let three = Date(timeIntervalSince1970: 3)
    private static let five = Date(timeIntervalSince1970: 5)

    private static func state(_ facts: LoadFacts, _ online: Bool) -> OwnRecordsState {
        OwnRecords.ownRecordsState(facts, online: online)
    }

    // MARK: - 05 §5.18

    @Test func aLoadThisSessionThatCameBackCompleteIsKnown() {
        #expect(Self.state(LoadFacts(status: .ready, loadedAt: Self.one, settledAt: Self.one), true) == .known)
    }

    @Test func aFailedFirstLoadIsFailedOrOffline() {
        #expect(Self.state(LoadFacts(status: .error, settledAt: Self.one), true) == .failed)
        #expect(Self.state(LoadFacts(status: .error, settledAt: Self.one), false) == .offline)
        #expect(Self.state(LoadFacts(status: .error), true) == .failed)
        #expect(Self.state(LoadFacts(status: .error), false) == .offline)
    }

    @Test func stillLoading() {
        #expect(Self.state(LoadFacts(status: .loading), true) == .wait)
        #expect(Self.state(LoadFacts(status: .idle), true) == .wait)
        #expect(Self.state(LoadFacts(status: .loading), false) == .wait)
    }

    @Test func aSnapshot() {
        // Its load is on its way.
        #expect(Self.state(LoadFacts(status: .ready, loadedAt: nil, settledAt: nil), true) == .wait)
        // Offline with no load yet, it stands (offline first).
        #expect(Self.state(LoadFacts(status: .ready, loadedAt: nil, settledAt: nil), false) == .known)
        // A partial load proves nothing.
        #expect(Self.state(LoadFacts(status: .ready, loadedAt: nil, settledAt: Self.five), true) == .failed)
        #expect(Self.state(LoadFacts(status: .ready, loadedAt: nil, settledAt: Self.five), false) == .offline)
        // A later partial load keeps a complete one.
        #expect(Self.state(LoadFacts(status: .ready, loadedAt: Self.three, settledAt: Self.five), false) == .known)
    }

    @Test func noStatusAtAll() {
        #expect(Self.state(LoadFacts(), true) == .wait)
        #expect(Self.state(LoadFacts(), false) == .wait)
        #expect(OwnRecordsState.allCases.map(\.rawValue) == ["known", "wait", "offline", "failed"])
    }

    // MARK: - The web's answers: js-kept-page-states.json

    @Test func everyStoreStateAsTheWebSaysIt() throws {
        let fixture = try X.load("js-kept-page-states")
        var rows = Mismatches()
        for row in try F.lists(fixture["store"]) {
            let facts = try TrackerPageTests.facts(row)
            let online = row[3].boolValue ?? true
            rows.check(OwnRecords.ownRecordsState(facts, online: online).rawValue, try F.string(row[5]), "ownRecordsState(\(row.prefix(4)))")
        }
        let none = try F.list(fixture["none"]).map { try F.string($0) }
        rows.check(OwnRecords.ownRecordsState(LoadFacts(), online: true).rawValue, none[2], "ownRecordsState()")
        rows.check(OwnRecords.ownRecordsState(LoadFacts(), online: false).rawValue, none[3], "ownRecordsState(undefined, false)")
        rows.report("ownRecordsState")
        if X.committed { #expect(rows.checked == 322) }
    }
}
