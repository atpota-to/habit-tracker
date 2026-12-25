// The keyboard a number is typed on (docs/ios/port/10-design-system.md §9.11).

import SwiftUI

extension View {
    /// The number pad on an iPhone, with a decimal point where `places` leaves
    /// room for one.
    ///
    /// An iPad opens a pad as a popover beside the field, over the ones around
    /// it, and the first press outside only closes it: a sheet's own Log would
    /// take two. Its keyboard opens on the digits instead.
    func numberKeyboard(places: Int = 1) -> some View {
        keyboardType(!DeviceTraits.isPhone ? .numbersAndPunctuation : places > 0 ? .decimalPad : .numberPad)
            .autocorrectionDisabled()
            .writingToolsBehavior(.disabled)
    }
}
