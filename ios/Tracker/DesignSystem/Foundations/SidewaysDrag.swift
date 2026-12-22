// A drag that is sideways from its start (docs/ios/port/10-design-system.md
// §9.11 AmountInput; the web's `touch-action: pan-y`). It has the finger to
// itself, so the page under it stays; one that starts up or down is never its
// own, and the page scrolls. A `DragGesture` can only be both or neither.
//
//     figure.gesture(SidewaysDrag(onChange: { dx in … }, onEnd: { … }))

import SwiftUI
import UIKit.UIGestureRecognizerSubclass

struct SidewaysDrag: UIGestureRecognizerRepresentable {
    /// How far a finger moves before it is a drag, not a tap: less than a
    /// scroll view waits for, so a sideways one is taken first.
    nonisolated static let threshold: CGFloat = 4

    /// Points from where the finger came down, along the page's x.
    let onChange: (CGFloat) -> Void
    let onEnd: () -> Void

    /// Whether a drag that has come this far is sideways; `nil` while it is
    /// still a tap.
    nonisolated static func isSideways(_ translation: CGSize) -> Bool? {
        guard hypot(translation.width, translation.height) >= threshold else { return nil }
        return abs(translation.width) >= abs(translation.height)
    }

    func makeUIGestureRecognizer(context: Context) -> Recognizer { Recognizer() }

    func handleUIGestureRecognizerAction(_ recognizer: Recognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: onChange(recognizer.translation.width)
        case .ended, .cancelled: onEnd()
        default: break
        }
    }

    final class Recognizer: UIGestureRecognizer {
        private(set) var translation = CGSize.zero
        private var finger: UITouch?
        private var start = CGPoint.zero

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            guard finger == nil, touches.count == 1, let touch = touches.first else {
                // A second finger: not a drag any more.
                state = state == .possible ? .failed : .cancelled
                return
            }
            finger = touch
            // The window's own points, which stay put if the page moves.
            start = touch.location(in: nil)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let finger, touches.contains(finger) else { return }
            let point = finger.location(in: nil)
            translation = CGSize(width: point.x - start.x, height: point.y - start.y)
            guard state == .possible else {
                state = .changed
                return
            }
            guard let isSideways = SidewaysDrag.isSideways(translation) else { return }
            state = isSideways ? .began : .failed
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let finger, touches.contains(finger) else { return }
            state = state == .possible ? .failed : .ended
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            state = state == .possible ? .failed : .cancelled
        }

        override func reset() {
            super.reset()
            finger = nil
            translation = .zero
        }
    }
}
