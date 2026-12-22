// A clock time, picked (docs/ios/port/11-screens-home-checkin.md §7.2, §9.3;
// the web's `<Field type="time">`): the "20:30" a check-in keeps on this
// device, in the system's own compact time picker, in 12 or 24 hours as the
// device reads them.

import SwiftUI
import TrackerKit

struct ClockTimePicker: View {
    private let label: String
    @Binding private var time: String
    /// It is a time on a clock and no moment, so it is picked where no hour is
    /// ever skipped.
    private static let cal = JSCalendar(timeZone: .gmt)

    /// - Parameters:
    ///   - label: What it is the time of, for VoiceOver: "Evening check-in time".
    ///   - time: "HH:MM".
    init(_ label: String, time: Binding<String>) {
        self.label = label
        _time = time
    }

    var body: some View {
        DatePicker(selection: moment, displayedComponents: .hourAndMinute) { Text(verbatim: label) }
            .labelsHidden()
            .environment(\.timeZone, .gmt)
    }

    private var moment: Binding<Date> {
        Binding(get: { Self.moment(of: time) }, set: { if let picked = Self.time(at: $0) { time = picked } })
    }

    /// That time of a day with every hour in it; midnight for no time.
    static func moment(of time: String) -> Date { cal.make(2001, 0, 1, 0, CheckinModel.parseClock(time) ?? 0) }

    static func time(at moment: Date) -> String? { CheckinModel(cal: cal).hhmm(moment) }
}

#Preview("ClockTimePicker") {
    @Previewable @State var time = "20:30"
    VStack {
        ClockTimePicker("Evening check-in time", time: $time)
        Text(verbatim: time)
    }
    .padding()
    .background(Palette.sunken)
}
