// 11-screens-home-checkin.md §3.7: what each row of the week's table reads,
// out of `weekLedger`'s own cells.

import Foundation
import Testing
@testable import TrackerKit

struct WeekLedgerTableTests {
    private func read(_ ledger: WeekLedger, _ name: String) -> String? {
        ledger.groups.flatMap(\.rows).first { $0.name == name }.map {
            A11yText.ledgerRowText(cells: $0.cells.map(\.cell), days: ledger.columns, summary: $0.summary, words: ledger.words)
        }
    }

    /// DD1's own evening.
    @Test func eachRowIsReadDayByDay() throws {
        let b = try HomeBench(), ledger = b.ledger(b.checkins())
        #expect(ledger.columns.map(\.short) == ["Mon 12", "Tue 13", "Wed 14", "Thu 15", "Fri 16", "Sat 17", "Today"])
        #expect(ledger.columns.map(\.long) == ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Today"])
        #expect(ledger.columns.map(\.isToday) == [false, false, false, false, false, false, true])
        #expect(read(ledger, "Water") == "Monday 8, Tuesday 7, Wednesday 8, Thursday 6, Friday 8, Saturday 8, Today 5, so far. This week: 4 days at 8")
        #expect(read(ledger, "Garden log")?.hasSuffix("Thursday A note, Friday Nothing, Saturday Nothing, Today Still to come tonight. This week: 2 notes") == true)
        #expect(read(ledger, "Meditate")?.hasPrefix("Monday Done, Tuesday Done") == true)
    }
}
