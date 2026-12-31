// The button a tracker's row draws for its one tap, on Home and in Trackers
// (docs/ios/port/11-screens-home-checkin.md §3.5; `HomeToday.jsx#Action`):
// what it does is `OneTapViewModel`'s.

import SwiftUI
import TrackerKit

extension TrackerRowAction {
    /// - Parameters:
    ///   - word: What the button says instead of the tap's own word ("Note").
    ///   - press: Runs the tap.
    init(_ tap: OneTapAction, word: String? = nil, press: @escaping () -> Void) {
        let label = tap.ariaLabel, target = ActionTarget.perform(press)
        self = switch tap.kind {
        case .toggle: Self(label: label, icon: .check, kind: .toggle, pressed: tap.pressed, target: target)
        // A plus, unless a tap adds more than one.
        case .step where tap.label == "+1": Self(label: label, icon: .plus, target: target)
        case .step: Self(label: label, text: tap.label, target: target)
        case .start: Self(label: label, text: tap.label, icon: .play, wide: true, target: target)
        case .stop: Self(label: label, text: tap.label, icon: .stop, kind: .solid, wide: true, target: target)
        case .open: Self(label: label, text: tap.label, target: target, sameAsRow: true)
        case .sheet, .library: Self(label: label, text: word ?? tap.label, target: target)
        }
        iconSize = 18
    }
}
