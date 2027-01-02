// Overlays and the shell's own parts (docs/ios/port/10-design-system.md §9.7,
// §9.12): their sizes as drawn. What opens and closes them is
// PrimitivesTests'.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor @Suite struct ToastViewTests {
    private func toast(_ words: String, action: Bool = false, dismiss: Bool = false) -> some View {
        ToastView(message: words, action: action ? ("Undo", {}) : nil, onDismiss: dismiss ? {} : nil)
    }

    /// One line is a field's height with or without its buttons; it is never
    /// wider than a dialog.
    @Test func size() throws {
        let phone = CGSize(width: 361, height: 400)
        #expect(try Measured(toast("Mood: Good"), in: phone).size == CGSize(width: 361, height: 52))
        #expect(try Measured(toast("Mood: Good", action: true, dismiss: true), in: phone).size == CGSize(width: 361, height: 52))
        #expect(try Measured(toast("Mood: Good"), in: CGSize(width: 1000, height: 400)).size.width == 520)
        // Two lines of 20 and their 8s and 4s.
        let long = "Saved. It will sync when you’re back online, and until then it is only here."
        #expect(try Measured(toast(long), in: phone).size.height == 64)
    }
}

@MainActor @Suite struct ShellPartTests {
    /// The drawn bars: 44 and what is over it on a phone, 64 on an iPad.
    @Test func focusBarHeights() throws {
        let exit = FocusExit("Cancel") {}
        func height(_ surface: FocusSurface, _ layout: LayoutMode) throws -> CGFloat {
            let bar = FocusBar(surface: surface, layout: layout, exit: exit, title: "New tracker", step: "2 of 4")
            return try Measured(bar, in: CGSize(width: layout == .phone ? 393 : 820, height: 400)).size.height
        }
        #expect(try height(.light, .phone) == 54)
        #expect(try height(.checkin, .phone) == 54)
        #expect(try height(.light, .desktop) == 64)
        #expect(try height(.checkin, .desktop) == 68)
    }

    /// An iPad's bar stands in by a share of its width, as the web's does.
    @Test func focusBarSides() {
        let checkin = BarInset(share: 0.04, most: Space.s10)
        #expect(checkin.inset(in: 320) == 16)
        #expect(abs(checkin.inset(in: 820) - 32.8) < 0.01)
        #expect(checkin.inset(in: 1180) == 40)
        let light = BarInset(share: 0.03, most: Space.s8)
        #expect(abs(light.inset(in: 820) - 24.6) < 0.01)
        #expect(light.inset(in: 1180) == 32)
    }

    /// The check-in's name has its place on an iPad held upright, where the
    /// progress once took all there was; and the progress is in the middle.
    @Test func focusBarColumns() {
        let bar = BarColumns(gap: 24, centreMax: 640)
        let upright = bar.columns(in: 754, start: 83, end: 118)
        #expect(upright.side == 118 && upright.centre == 470)
        let across = bar.columns(in: 1100, start: 83, end: 118)
        #expect(across.side == 206 && across.centre == 640)
        // A long name takes no more than a quarter, and no name leaves the
        // progress what the way out does.
        #expect(bar.columns(in: 754, start: 83, end: 400).side == 176.5)
        #expect(bar.columns(in: 754, start: 83, end: 0).centre == 540)
    }

    /// The sidebar's check-in says when it asks in full at the largest text: its
    /// words wrap over Start, never cut beside it.
    @Test func theSidebarsCheckinKeepsItsWords() throws {
        func height(_ text: String, _ size: DynamicTypeSize) throws -> CGFloat {
            let column = SidebarColumn(
                selection: .constant(.trackers), newTracker: ("New tracker", "N", {}),
                checkin: SidebarCheckin(name: "Evening check-in", text: text) {})
            let width: CGFloat = size.isAccessibilitySize ? 332 : 232
            return try Measured(
                column.fixedSize(horizontal: false, vertical: true).dynamicTypeSize(size), in: CGSize(width: width, height: 3000)
            ).size.height
        }
        #expect(try height("One is waiting for you tonight", .accessibility5) > height("6 to go", .accessibility5) + 20)
        #expect(try height("6 to go", .xxxLarge) > height("6 to go", .xxLarge) + 20)
        #expect(try height("Next at 20:30", .large) == height("6 to go", .large))
    }

    /// A flow whose progress is a phone's alone has its words in the middle of
    /// an iPad's bar.
    @Test(arguments: [false, true]) func theBarsWordsStandInForProgress(isDrawn: Bool) throws {
        let bar = FocusBar(layout: .desktop, exit: nil, title: "New tracker", step: "2 of 4") {
            if isDrawn { Color.white.frame(width: 100, height: 20) }
        }
        let painted = try Painted.inWindow(bar.environment(\.colorScheme, .light), size: CGSize(width: 820, height: 64), scale: 2)
        let middle = stride(from: 370.0, through: 450, by: 0.5).map { painted.colour($0, 32) }
        #expect(middle.contains { $0.a > 0.9 && $0.r < 100 } == !isDrawn)
    }

    /// The iPad's alone, 60 to a step and 4 between.
    @Test func stepList() throws {
        let steps = StepList(steps: [
            FlowStep(id: "kind", title: "What kind", value: "An amount", state: .done) {},
            FlowStep(id: "details", title: "Details", state: .current), FlowStep(id: "goal", title: "Goal"),
        ])
        let room = CGSize(width: 240, height: 600)
        #expect(try Measured(steps.environment(\.layoutMode, .desktop), in: room).size == CGSize(width: 240, height: 188))
        #expect(try Measured(ZStack { steps }.environment(\.layoutMode, .phone), in: room).size.height == 0)
    }

    /// The places are named and drawn as the web's.
    @Test func destinations() {
        #expect(Place.allCases.map(\.label) == ["Home", "Trackers", "Friends", "You"])
        for place in Place.allCases {
            #expect(UIImage(systemName: place.symbol) != nil)
            #expect(UIImage(systemName: "\(place.symbol).fill") != nil)
        }
        // And the plus in the middle of a phone's bar (web D-73).
        #expect(BarItem.all == [.place(.home), .place(.trackers), .add, .place(.friends), .place(.you)])
    }
}
