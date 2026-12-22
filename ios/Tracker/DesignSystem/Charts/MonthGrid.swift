// A month as a calendar (docs/ios/port/10-design-system.md §9.8; the web's
// `charts/MonthGrid.jsx`). Artboard D6 and DD3's inspector.

import SwiftUI
import TrackerKit

struct MonthGrid: View {
    enum Size { case md, sm }

    private let model: MonthGridModel
    private let done: Set<Int>
    private let today: Int?
    private let weekdays: [String]?
    private let size: Size
    private let label: String?
    private let monthName: String?
    @Environment(\.trackerLabel) private var trackerLabel

    /// - Parameters:
    ///   - days: How many the month has.
    ///   - startWeekday: Which weekday its 1st is, 0 for Monday.
    ///   - done: The days with an entry.
    ///   - today: The day it is; `nil` for a month past, 0 for one ahead.
    ///   - weekdays: The letters over the columns.
    ///   - label: What it says; composed from the days when `nil`.
    ///   - monthName: The month in that sentence ("October").
    init(
        days: Int = 30, startWeekday: Int = 0, done: Set<Int>, today: Int?, weekdays: [String]? = nil,
        size: Size = .md, label: String? = nil, monthName: String? = nil
    ) {
        model = MonthGridModel(days: days, startWeekday: startWeekday, done: done, today: today)
        self.done = done
        self.today = today
        self.weekdays = weekdays
        self.size = size
        self.label = label
        self.monthName = monthName
    }

    var body: some View {
        let gap: CGFloat = size == .sm ? 5 : 6
        let cells = model.leadingBlanks + model.days.count
        VStack(spacing: gap) {
            if let weekdays {
                HStack(spacing: gap) {
                    ForEach(Array(weekdays.enumerated()), id: \.offset) { _, letter in
                        number(letter).foregroundStyle(Palette.dim)
                    }
                }
                .frame(minHeight: 16)
            }
            ForEach(Array(stride(from: 0, to: cells, by: 7)), id: \.self) { start in
                HStack(spacing: gap) {
                    ForEach(start..<start + 7, id: \.self) { i in
                        let day = i - model.leadingBlanks
                        if model.days.indices.contains(day) { cell(model.days[day]) } else { Color.clear }
                    }
                }
                .frame(height: size == .sm ? 26 : 30)
            }
        }
        // The cells never grow, so a number stops growing where it would meet
        // the next; the sentence says every day.
        .dynamicTypeSize(...DynamicTypeSize.largestForFigures)
        .chartElement(label ?? A11yText.monthGridText(monthName: monthName, done: Array(done), today: today))
    }

    private func number(_ words: String) -> some View {
        Text(verbatim: words).type(size == .sm ? .nano : .micro).fixedSize().frame(minWidth: 0, maxWidth: .infinity)
    }

    @ViewBuilder private func cell(_ day: MonthGridModel.Day) -> some View {
        let shape = RoundedRectangle.rounded(size == .sm ? Radius.monthDaySmall : Radius.monthDay)
        let words = number(String(day.number)).frame(maxHeight: .infinity)
        switch day.state {
        case .done:
            words.foregroundStyle(trackerLabel.palette.onSolid)
                .background(trackerLabel.palette.solid, in: shape)
                .solidRing(in: shape)
        case .todayDone:
            words.foregroundStyle(trackerLabel.palette.onSolid)
                .background(trackerLabel.palette.solid, in: shape)
                .outerRing(Palette.surface, width: 2, in: shape)
                .outerRing(Palette.ink, width: 2, gap: 2, in: shape)
        case .past:
            words.foregroundStyle(Palette.dim).background(Palette.sunken, in: shape)
        case .today:
            words.foregroundStyle(Palette.ink).innerRing(Palette.ink, width: 2, in: shape)
        case .future:
            words.foregroundStyle(Palette.faint).innerRing(Palette.rule, width: 1.5, in: shape)
        }
    }
}

#Preview("MonthGrid") {
    VStack(spacing: Space.s8) {
        MonthGrid(
            days: 31, startWeekday: 3, done: [2, 4, 7, 9, 11, 15, 17], today: 18,
            weekdays: ["M", "T", "W", "T", "F", "S", "S"], monthName: "October")
            .trackerLabel(.brick)
        MonthGrid(days: 31, startWeekday: 3, done: Set(1...18), today: 18, size: .sm).trackerLabel(.moss)
    }
    .padding().background(Palette.surface)
}

#Preview("MonthGrid, dark, large text") {
    MonthGrid(days: 28, done: [1, 2, 3, 9], today: 9, weekdays: ["M", "T", "W", "T", "F", "S", "S"])
        .trackerLabel(.mustard)
        .padding().background(Palette.surface)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility5)
}
