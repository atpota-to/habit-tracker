// Which day an entry is for (docs/ios/port/10-design-system.md §9.4; the web's
// `DayPicker.jsx`): today, yesterday, or a date. The screen turns the choice
// into the day it logs (`TrackerPageLog.logDate(for:picked:now:cal:)`).

import SwiftUI
import TrackerKit

struct DayPicker: View {
    typealias Labels = (today: String, yesterday: String, pick: String, field: String)

    @Binding private var day: DayChoice
    @Binding private var date: Date
    private let range: PartialRangeThrough<Date>
    private let legend: String
    private let labels: Labels
    private let dateHint: String?

    /// - Parameters:
    ///   - date: The date picked, once "Pick a day" is chosen.
    ///   - range: No later than this: today.
    ///   - legend: What the chips choose, for VoiceOver; the sheet's title says
    ///     it on the screen.
    ///   - dateHint: A line under the date.
    init(
        day: Binding<DayChoice>, date: Binding<Date>, range: PartialRangeThrough<Date>,
        legend: String = DesignStrings.dayLegend,
        labels: Labels = (
            today: DesignStrings.today, yesterday: DesignStrings.yesterday, pick: DesignStrings.pickADay,
            field: DesignStrings.whichDay
        ),
        dateHint: String? = nil
    ) {
        _day = day
        _date = date
        self.range = range
        self.legend = legend
        self.labels = labels
        self.dateHint = dateHint
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            ChipRadioGroup(
                legend: legend, hideLegend: true,
                options: DayChoice.allCases.map { ChipOption(value: $0, title: words(for: $0)) }, selection: $day)
            if day == .pick {
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel(labels.field).accessibilityHidden(true)
                    DatePicker(selection: $date, in: range, displayedComponents: .date) {
                        Text(verbatim: labels.field)
                    }
                    .datePickerStyle(.compact)
                    .labelsHidden()
                    .frame(minHeight: Size.target)
                    .frame(maxWidth: 240, alignment: .leading)
                    FieldMessages(hint: dateHint)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func words(for choice: DayChoice) -> String {
        switch choice {
        case .today: labels.today
        case .yesterday: labels.yesterday
        case .pick: labels.pick
        }
    }
}

#Preview("DayPicker") {
    @Previewable @State var day = DayChoice.pick
    @Previewable @State var date = Date.now
    DayPicker(day: $day, date: $date, range: ...Date.now, dateHint: "Counts in that week.")
        .padding()
        .background(Palette.page)
}
