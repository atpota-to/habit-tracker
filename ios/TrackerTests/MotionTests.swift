// Motion, press states, rings and shadows (docs/ios/port/10-design-system.md
// §3.3, §3.5, §5.5, §5.6).

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@Suite struct MotionTests {
    /// Reduce Motion turns a slide into the short fade, and a movement that
    /// has nothing to fade into a jump.
    @Test func reduceMotion() {
        for animation in [Motion.card, Motion.sheet, Motion.rise, Motion.sink, Motion.step, Motion.tab] {
            #expect(animation.reduced(false) == animation)
            #expect(animation.reduced(true) == Motion.fade)
            #expect(animation.unless(false) == animation)
            #expect(animation.unless(true) == nil)
        }
    }

    /// The web's `--dur-*` on its `--ease-*`, spelled out, so that a constant
    /// given its neighbour's time or curve is caught.
    @Test func durationsAndCurves() {
        #expect(Motion.card == .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.22))
        #expect(Motion.sheet == .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.24))
        #expect(Motion.quick == .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.12))
        #expect(Motion.tab == .timingCurve(0.4, 0, 0.2, 1, duration: 0.16))
        #expect(Motion.rise == .timingCurve(0.32, 0.72, 0, 1, duration: 0.42))
        #expect(Motion.sink == .timingCurve(0.32, 0.72, 0, 1, duration: 0.28))
        #expect(Motion.step == .timingCurve(0.32, 0.72, 0, 1, duration: 0.3))
        #expect(Motion.fade == .easeOut(duration: 0.12))
    }

    @Test func pressLayer() {
        #expect(PressLayer.opacity(isPressed: false, isHovered: false, isEnabled: true) == 0)
        #expect(PressLayer.opacity(isPressed: false, isHovered: true, isEnabled: true) == 0.08)
        #expect(PressLayer.opacity(isPressed: true, isHovered: true, isEnabled: true) == 0.14)
        #expect(PressLayer.opacity(isPressed: true, isHovered: true, isEnabled: false) == 0)
        #expect(Double(PressLayer.scale(isPressed: true, isEnabled: true, reduceMotion: false)) == 0.98)
        #expect(Double(PressLayer.scale(isPressed: true, isEnabled: true, reduceMotion: true)) == 1)
        #expect(Double(PressLayer.scale(isPressed: true, isEnabled: false, reduceMotion: false)) == 1)
    }
}

@MainActor @Suite struct ShapeTests {
    /// The layer is the control's own words' colour over its fill.
    @Test func aPressMixesInTheForeground() throws {
        func fill(_ pressed: Bool) throws -> RGBA {
            try Painted(
                Color.clear.frame(width: 40, height: 40)
                    .background(TrackerLabel.slate.palette.solid, in: .rect)
                    .pressState(pressed, in: .rect)
                    .foregroundStyle(TrackerLabel.slate.palette.onSolid)
                    .environment(\.colorScheme, .light)
            ).colour(20, 20)
        }
        let (solid, on) = (LabelTokens.color(.solid, .slate).light, LabelTokens.color(.onSolid, .slate).light)
        #expect(isNear(try fill(false), solid, within: 1))
        #expect(isNear(try fill(true), RGBA(r: on.r, g: on.g, b: on.b, a: 0.14).over(solid), within: 1.5))
    }

    /// Rings: 1.5 points inside a mustard solid in light, 1 inside every label
    /// in dark, none on the others in light.
    @Test(arguments: TrackerLabel.allCases, [ColorScheme.light, .dark])
    func solidRing(_ label: TrackerLabel, _ scheme: ColorScheme) throws {
        let theme: ThemedColor.Theme = scheme == .dark ? .dark : .light
        let painted = try Painted(
            Rectangle().fill(label.palette.solid).frame(width: 20, height: 20).solidRing(in: .rect)
                .trackerLabel(label).environment(\.colorScheme, scheme))
        let l = LabelTokens.colors(label)
        let ringed = l.ring[theme].over(l.solid[theme])
        #expect(isNear(painted.colour(0.5, 10), ringed, within: 1.5), "\(label) at the edge")
        let width = theme == .dark ? 1.0 : 1.5
        #expect(isNear(painted.colour(width - 0.2, 10), ringed, within: 1.5), "\(label) inside the ring")
        #expect(isNear(painted.colour(width + 0.2, 10), l.solid[theme], within: 1.5), "\(label) past the ring")
    }

    /// An outer ring stands clear of the shape by its gap and takes no room.
    @Test func outerRing() throws {
        let shape = Rectangle().fill(Palette.white).frame(width: 20, height: 20)
        let ringed = shape.outerRing(Palette.ink, width: 3, gap: 3, in: .rect)
        #expect(try Measured(ringed).size == CGSize(width: 20, height: 20))
        let painted = try Painted(ringed.padding(10).environment(\.colorScheme, .light))
        #expect(painted.colour(8.5, 20).a < 0.05, "the gap")
        #expect(isNear(painted.colour(5.5, 20), NeutralTokens.ink.light, within: 1), "the ring")
        #expect(painted.colour(3.5, 20).a < 0.05, "outside it")
    }

    /// A hairline sits just past the edge and takes no room.
    @Test func hairline() throws {
        let row = Color.clear.frame(width: 20, height: 20)
        #expect(try Measured(row.hairline()).size == CGSize(width: 20, height: 20))
        let below = try Painted(row.hairline().padding(5).environment(\.colorScheme, .light))
        #expect(isNear(below.colour(15, 25.5), NeutralTokens.rule.light, within: 1))
        #expect(below.colour(15, 24.5).a < 0.05 && below.colour(15, 26.5).a < 0.05)
        let above = try Painted(row.hairline(.top).padding(5).environment(\.colorScheme, .light))
        #expect(isNear(above.colour(15, 4.5), NeutralTokens.rule.light, within: 1))
    }

    @Test func hitTarget() throws {
        #expect(try Measured(Text(verbatim: "i").type(.nano).hitTarget()).size == CGSize(width: 44, height: 44))
        let wide = try Measured(Color.clear.frame(width: 90, height: 60).hitTarget()).size
        #expect(wide == CGSize(width: 90, height: 60))
    }
}
