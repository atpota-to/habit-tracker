// The week's table as the design system's `Ledger` takes it (docs/ios/port/
// 11-screens-home-checkin.md §3.7; 10-design-system.md §9.9): its columns, its
// cells and the words a mark is read as.

import Foundation

public extension WeekLedger {
    /// Each day by its weekday alone, since a figure is read straight after it:
    /// "Monday 8", never "Monday 12 8".
    var columns: [A11yText.LedgerDay] {
        days.map { day in
            let weekday = day.today ? day.long : day.long.lastIndex(of: " ").map { String(day.long[..<$0]) } ?? day.long
            return A11yText.LedgerDay(short: day.short, long: weekday, isToday: day.today)
        }
    }

    var words: LedgerWords { LedgerWords(pending: pendingWords) }
}

public extension LedgerCellModel {
    /// The cell as the table draws and reads it.
    var cell: A11yText.LedgerCell {
        switch kind {
        case .value: .value(text ?? "", sr: sr)
        case .partial: .partial(text ?? "", sr: sr)
        case .done: .done(sr: sr)
        case .nothing: .nothing(sr: sr)
        case .note: .note(sr: sr)
        case .pending: .pending(sr: sr)
        case .future: .future(sr: sr)
        }
    }
}
