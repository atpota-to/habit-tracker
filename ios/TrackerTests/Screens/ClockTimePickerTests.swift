// The clock time picker keeps the time it is given, whatever zone and season
// the device is in (docs/ios/port/11-screens-home-checkin.md §9.3).

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct ClockTimePickerTests {
    @Test func everyMinuteOfADayComesBack() {
        for minutes in 0..<1440 {
            let time = String(format: "%02d:%02d", minutes / 60, minutes % 60)
            #expect(ClockTimePicker.time(at: ClockTimePicker.moment(of: time)) == time)
        }
    }

    @Test func noTimeIsMidnight() {
        for time in ["", "nope", "24:00", "07:60"] {
            #expect(ClockTimePicker.time(at: ClockTimePicker.moment(of: time)) == "00:00", "\(time)")
        }
    }
}
