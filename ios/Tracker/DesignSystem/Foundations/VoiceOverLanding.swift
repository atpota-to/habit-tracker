// VoiceOver handed to one element (docs/ios/port/10-design-system.md §9.7, 00 C-300).
// `.accessibilityFocused` moves it on a page, but never in a sheet, not even in
// a bare one of a text and a button (iOS 27.2). So a view as large as the
// element stands behind it, looks it up in what VoiceOver reads, and asks UIKit.

import SwiftUI
import UIKit

extension View {
    /// VoiceOver comes to this element each time `turn` goes up while it is
    /// drawn. One that is only just coming is given its turn a moment later.
    func takesVoiceOver(_ turn: Int) -> some View {
        background { VoiceOverLanding(turn: turn) }
    }
}

private struct VoiceOverLanding: UIViewRepresentable {
    let turn: Int

    func makeUIView(context: Context) -> Marker {
        let marker = Marker()
        marker.isUserInteractionEnabled = false
        marker.turn = turn
        return marker
    }

    func updateUIView(_ marker: Marker, context: Context) {
        guard turn != marker.turn else { return }
        marker.turn = turn
        marker.land()
    }

    final class Marker: UIView {
        var turn = 0
        private var landing: Task<Void, Never>?

        func land() {
            guard UIAccessibility.isVoiceOverRunning else { return }
            landing?.cancel()
            landing = Task { [weak self] in
                // Once what changed with it is laid out.
                guard (try? await Task.sleep(for: .milliseconds(50))) != nil, let self, window != nil else { return }
                let above = sequence(first: self as UIResponder, next: \.next)
                guard let read = (above.first { $0 is UIViewController } as? UIViewController)?.view else { return }
                let place = UIAccessibility.convertToScreenCoordinates(bounds, in: self)
                if let element = Self.element(at: place, in: read) { UIAccessibility.post(notification: .layoutChanged, argument: element) }
            }
        }

        /// The one whose place is most nearly `place`.
        private static func element(at place: CGRect, in root: NSObject) -> NSObject? {
            var best: (element: NSObject, shared: CGFloat)?
            func look(_ object: NSObject) {
                if let view = object as? UIView, view.isHidden { return }
                guard !object.accessibilityElementsHidden else { return }
                guard object.isAccessibilityElement else { return children(of: object).forEach(look) }
                let frame = object.accessibilityFrame, both = frame.intersection(place)
                guard !both.isNull else { return }
                let shared = both.area / (frame.area + place.area - both.area)
                if shared > best?.shared ?? 0.5 { best = (object, shared) }
            }
            look(root)
            return best?.element
        }

        private static func children(of object: NSObject) -> [NSObject] {
            if let elements = object.accessibilityElements { return elements.compactMap { $0 as? NSObject } }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 { return (0..<count).compactMap { object.accessibilityElement(at: $0) as? NSObject } }
            return (object as? UIView)?.subviews ?? []
        }
    }
}

private extension CGRect {
    var area: CGFloat { width * height }
}
