// The phone's clock as it travels: its region and its zone can both change
// while the app is open.

import Foundation
import Synchronization
import Testing
import TrackerKit

/// The device's clock, which goes where the phone does.
nonisolated final class Abroad: StoreClock {
    private let place: Mutex<(JSCalendar, Locale)>
    let instant: Date

    init(_ clock: any StoreClock) {
        place = Mutex((clock.cal, clock.locale))
        instant = clock.now()
    }

    func now() -> Date { instant }
    var cal: JSCalendar { place.withLock { $0.0 } }
    var locale: Locale { place.withLock { $0.1 } }
    func go(to zone: String, locale: String) throws {
        let zone = try #require(TimeZone(identifier: zone))
        place.withLock { $0 = (JSCalendar(timeZone: zone), Locale(identifier: locale)) }
    }
}
