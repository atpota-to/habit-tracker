// The small mark of a one-tap action turning done (docs/ios/port/
// 10-design-system.md §5.5; the web's `useJustDone.js`, `donePop` and
// `doneTick`): the button pops once as its check draws in from the left.

import SwiftUI
import TrackerKit

extension View {
    /// Plays the pop each time `done` turns true: never when the button is
    /// drawn already done, nor under Reduce Motion. Put it on the action's
    /// button, and `.doneTick()` on the check inside it.
    func justDone(_ done: Bool) -> some View { modifier(JustDone(done: done)) }

    /// Draws a check in from the left as the button round it pops, or fades it
    /// in under Reduce Motion.
    func doneTick() -> some View { modifier(DoneTick()) }
}

extension EnvironmentValues {
    /// How many times the button round a check has turned done.
    @Entry fileprivate var timesDone = 0
}

private struct JustDone: ViewModifier {
    let done: Bool
    @State private var times = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        // An undo puts the button back at once, mid-pop or not.
        let pops = done && !reduceMotion
        content
            .environment(\.timesDone, times)
            .keyframeAnimator(initialValue: 1.0, trigger: times) { button, scale in
                button.scaleEffect(pops ? scale : 1)
            } keyframes: { _ in
                let settle = DesignMetrics.Curve.settle.unitCurve
                let peak = DesignMetrics.donePopPeak
                LinearKeyframe(DesignMetrics.donePopScale, duration: DesignMetrics.Duration.step * peak, timingCurve: settle)
                LinearKeyframe(1.0, duration: DesignMetrics.Duration.step * (1 - peak), timingCurve: settle)
            }
            // Not on the first draw: a row that comes already done stays still.
            .onChange(of: done) { was, now in
                if now && !was { times += 1 }
            }
    }
}

private struct DoneTick: ViewModifier {
    @Environment(\.timesDone) private var times
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let fades = reduceMotion
        content.keyframeAnimator(initialValue: 1.0, trigger: times) { check, shown in
            check
                .mask(alignment: .leading) { Rectangle().scaleEffect(x: fades ? 1 : shown, anchor: .leading) }
                .opacity(fades ? shown : 1)
        } keyframes: { _ in
            MoveKeyframe(0)
            if fades {
                LinearKeyframe(1.0, duration: DesignMetrics.Duration.fade, timingCurve: .easeOut)
            } else {
                LinearKeyframe(1.0, duration: DesignMetrics.Duration.step, timingCurve: DesignMetrics.Curve.easeOut.unitCurve)
            }
        }
    }
}

#Preview("Just done") {
    @Previewable @State var done = false
    Button {
        done.toggle()
    } label: {
        ConceptIconView(.check, size: 24).doneTick()
            .foregroundStyle(done ? TrackerLabel.moss.palette.onSolid : TrackerLabel.moss.palette.ink)
            .frame(width: 52, height: 46)
            .background(done ? TrackerLabel.moss.palette.solid : TrackerLabel.moss.palette.tint, in: .rounded(Radius.chip))
    }
    .buttonStyle(.plain)
    .justDone(done)
}
