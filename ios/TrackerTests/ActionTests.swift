// Buttons, picks and what they stand on (docs/ios/port/10-design-system.md
// §9.1, §9.3): their sizes and colours as drawn, and a group's keys.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor @Suite struct ButtonTests {
    private func button(
        _ title: String = "Next", _ variant: ButtonVariant = .primary, _ size: ButtonSize = .lg, full: Bool = false
    ) -> some View {
        Button(title) {}.buttonStyle(.concept(variant, size: size, full: full))
    }

    @Test(arguments: ButtonVariant.allCases)
    func heights(_ variant: ButtonVariant) throws {
        let heights = try ButtonSize.allCases.map { try Measured(button("Next", variant, $0)).size.height }
        #expect(heights == (variant == .text ? [44, 44, 44] : [56, 52, 44]))
    }

    @Test func twoLines() throws {
        let two = Button {} label: { ButtonLabel("First check-in", sub: "4 questions, about a minute") }
            .buttonStyle(.concept(.primary))
        #expect(try Measured(two).size.height == 60)
    }

    /// Words that wrap keep off the button's edges, and two lines of them in the
    /// web's size leave it the height it has with one.
    @Test func wrappedWordsHaveRoom() throws {
        func height(_ size: ButtonSize, width: CGFloat, text: DynamicTypeSize) throws -> CGFloat {
            try Measured(
                button("Start something together", .primary, size, full: true).dynamicTypeSize(text),
                in: CGSize(width: width, height: 1000)
            ).size.height
        }
        for (size, width, high) in [(.lg, 210, 56), (.md, 190, 52), (.sm, 150, 44)] as [(ButtonSize, CGFloat, CGFloat)] {
            #expect(try Measured(button("Start something together", .primary, size)).size.width > width)
            #expect(try height(size, width: width, text: .large) == high)
        }
        let one = try Measured(button("Next").dynamicTypeSize(.accessibility5)).size.height - 8
        #expect(abs(try height(.lg, width: 404, text: .accessibility5) - (3 * one + 8)) <= 1)
    }

    /// A button beside a full one keeps its own width; the full one has the
    /// rest.
    @Test func aFullButtonLeavesTheOtherItsWidth() throws {
        let natural = try Measured(button("Cancel", .secondary)).size.width
        let row = HStack(spacing: 10) {
            button("Cancel", .secondary)
            button("Start something together", .primary, full: true)
        }
        #expect(try Measured(row, in: CGSize(width: 353, height: 200)).size == CGSize(width: 353, height: 56))
        // The gap starts where the natural width ends.
        let painted = try Painted(row.frame(width: 353).environment(\.colorScheme, .light))
        #expect(painted.colour(natural - 3, 28).a == 1)
        #expect(painted.colour(natural + 5, 28).a == 0)
        #expect(painted.colour(natural + 13, 28).a == 1)
    }

    /// The same in the row that turns into a column: the full button runs to
    /// the end of it, whatever is beside it.
    @Test func aRowOfButtonsIsFilled() throws {
        let natural = try Measured(button("Cancel", .secondary)).size.width
        let row = ButtonRow {
            button("Cancel", .secondary)
            button("Join", .primary, full: true)
        }
        #expect(try Measured(row, in: CGSize(width: 353, height: 200)).size == CGSize(width: 353, height: 56))
        let painted = try Painted(row.frame(width: 353).environment(\.colorScheme, .light))
        #expect(painted.colour(natural - 3, 28).a == 1)
        #expect(painted.colour(natural + 5, 28).a == 0)
        #expect(painted.colour(natural + 13, 28).a == 1)
        #expect(painted.colour(350, 28).a == 1)

        // With none full they keep their widths, from the leading edge.
        let plain = ButtonRow {
            button("Cancel", .secondary)
            button("Join", .secondary)
        }
        let two = try natural + 10 + Measured(button("Join", .secondary)).size.width
        #expect(abs(try Measured(plain, in: CGSize(width: 353, height: 200)).size.width - two) < 0.5)
    }

    @Test func aRowWithNoRoomIsAColumn() throws {
        let row = ButtonRow {
            button("Cancel", .secondary)
            button("Start something together", .primary, full: true)
        }
        // 86 or so, a gap and the longer words are more than 330.
        #expect(try Measured(row, in: CGSize(width: 330, height: 400)).size == CGSize(width: 330, height: 122))
        #expect(try Measured(row, in: CGSize(width: 430, height: 400)).size == CGSize(width: 430, height: 56))
    }

    /// Halves, while the wider words fit in one. At xxxLarge "Create an
    /// account" ran over both edges of its half: together the two did fit.
    @Test func evenButtonsAreHalves() throws {
        let row = ButtonRow(spacing: 8, even: true) {
            button("Go", .secondary, full: true)
            button("Start something together", .primary, full: true)
        }
        let words = try Measured(button("Start something together", .primary)).size.width
        let narrow = (2 * words).rounded(.down), wide = narrow + 20
        #expect(try Measured(row, in: CGSize(width: narrow, height: 400)).size == CGSize(width: narrow, height: 120))
        #expect(try Measured(row, in: CGSize(width: wide, height: 400)).size == CGSize(width: wide, height: 56))
        let painted = try Painted(row.frame(width: wide).environment(\.colorScheme, .light))
        #expect(painted.colour(wide / 2 - 6, 28).a == 1)
        #expect(painted.colour(wide / 2, 28).a == 0)
        #expect(painted.colour(wide / 2 + 6, 28).a == 1)
    }

    /// The fill of each, away from its words and its ring.
    @Test(arguments: [ColorScheme.light, .dark])
    func fills(_ scheme: ColorScheme) throws {
        let theme: ThemedColor.Theme = scheme == .dark ? .dark : .light
        func fill(_ variant: ButtonVariant, enabled: Bool = true) throws -> RGBA {
            try Painted(
                button("Go", variant, full: true).disabled(!enabled).frame(width: 200)
                    .trackerLabel(.brick).environment(\.colorScheme, scheme)
            ).colour(20, 28)
        }
        let label = LabelTokens.colors(.brick)
        #expect(isNear(try fill(.primary), NeutralTokens.ink[theme], within: 1))
        #expect(isNear(try fill(.primary, enabled: false), NeutralTokens.fillOn[theme], within: 1))
        #expect(isNear(try fill(.secondary), NeutralTokens.fill[theme], within: 1))
        #expect(isNear(try fill(.label), label.solid[theme], within: 1))
        #expect(isNear(try fill(.outline), NeutralTokens.surface[theme], within: 1))
        #expect(isNear(try fill(.onSolid), RGBA(r: 255, g: 255, b: 255, a: 1), within: 1))
        #expect(try fill(.text).a == 0)
        #expect(try fill(.onSolidOutline).a == 0)
    }

    /// Busy keeps the button as wide as its words, which are then not drawn.
    @Test func busyKeepsItsPlace() throws {
        func leave(busy: Bool) -> some View {
            Button("Leave the group") {}.buttonStyle(.concept(.secondary, busy: busy, busyLabel: "Leaving"))
        }
        #expect(try Measured(leave(busy: true)).size == Measured(leave(busy: false)).size)
    }

    /// Words with a type of their own stand where they would alone: a button's
    /// `.type(_:)` round them moves nothing.
    @Test func nestedTypeCentresOnce() throws {
        let alone = VStack(spacing: 0) { Text(verbatim: "Hx").type(.buttonSm); Text(verbatim: "Hx").type(.micro) }
        let nested = alone.setsOwnType().type(.button)
        let (a, n) = (try Measured(alone), try Measured(nested))
        #expect(a.size.height == 38)
        #expect(n.size.height == 38)
        #expect(abs(a.firstBaseline - n.firstBaseline) < 0.01)
    }

    @Test func iconButtonSizes() throws {
        for (size, points) in zip(IconButtonSize.allCases, [44.0, 48, 52]) {
            let button = IconButton(label: "More", icon: .plus, size: size) {}
            #expect(try Measured(button).size == CGSize(width: points, height: points))
            #expect(try Measured(button.environment(\.dynamicTypeSize, .accessibility5)).size.width == points)
        }
    }

    /// The badge is a dot of 9, its top 9 and its right side 10 from the
    /// button's corner.
    @Test func badge() throws {
        let painted = try Painted(
            IconButton(label: "Notifications, 2 new", icon: .bell, badge: true) {}
                .foregroundStyle(Palette.ink).environment(\.colorScheme, .light))
        let (ink, fill) = (NeutralTokens.ink.light, NeutralTokens.fill.light)
        #expect(isNear(painted.colour(29.5, 13.5), ink, within: 1.5))
        #expect(isNear(painted.colour(33.3, 13.5), ink, within: 1.5))
        #expect(isNear(painted.colour(35, 13.5), fill, within: 1.5), "its ring is the button's fill")
        #expect(isNear(painted.colour(29.5, 8), fill, within: 1.5))
    }

    @Test func kbdShowsOnlyWithAKeyboard() throws {
        let hint = KbdHint("N")
        #expect(try Measured(hint.environment(\.keyboardHintsVisible, true)).size == CGSize(width: 22, height: 22))
        #expect(try Measured(HStack { hint }).size.width == 0)
    }
}

@MainActor @Suite struct PickTests {
    @Test func sizes() throws {
        #expect(try Measured(Pick("5 km") {}).size.height == 52)
        #expect(try Measured(Pick("5 km", size: .lg) {}).size.height == 56)
        #expect(try Measured(Pick("5 km", onCard: true) {}).size.height == 60)
        #expect(try Measured(Pick("5.9 km", sub: "reaches 20") {}).size.height == 52)
        #expect(try Measured(Pick("6") {}).size.width == 44)
    }

    @Test func chosen() throws {
        func painted(_ on: Bool, onCard: Bool) throws -> Painted {
            try Painted(
                Pick("5 km", onCard: onCard, selected: on) {}.frame(width: 100)
                    .trackerLabel(.brick).environment(\.colorScheme, .light))
        }
        let label = LabelTokens.colors(.brick)
        let plain = try painted(false, onCard: false)
        let middle = Double(plain.width) / 8
        let ring = try painted(true, onCard: false)
        #expect(isNear(plain.colour(middle, 3), label.tint.light, within: 1))
        #expect(isNear(ring.colour(middle, 1), label.ink.light, within: 1.5), "a ring of 2")
        #expect(isNear(ring.colour(middle, 3), label.tint.light, within: 1))
        #expect(isNear(try painted(true, onCard: true).colour(middle, 4), RGBA(r: 255, g: 255, b: 255, a: 1), within: 1))
    }

    /// Equal columns, every pick as tall as the row's tallest.
    @Test func groupSharesItsWidth() throws {
        let group = PickGroup(
            label: "Quick picks",
            options: [
                PickOption(value: 1, title: "5 km"), PickOption(value: 2, title: "5.9 km", sub: "reaches 20"),
                PickOption(value: 3, title: "10 km"),
            ],
            selection: 1, onChange: { _ in })
        let painted = try Painted(group.frame(width: 316).trackerLabel(.slate).environment(\.colorScheme, .light))
        #expect(painted.height == 52 * 4)
        // Three of 100 with 8 between: filled just inside each edge, clear in
        // the gaps.
        for edge in [1.0, 99, 109, 207, 217, 315] { #expect(painted.colour(edge, 26).a == 1, "\(edge)") }
        for gap in [104.0, 212] { #expect(painted.colour(gap, 26).a == 0, "\(gap)") }
    }

    /// "reaches 20" read "reaches…" on Run's card at xxxLarge.
    @Test func aLineUnderAPickWraps() throws {
        func height(_ width: CGFloat, _ text: DynamicTypeSize) throws -> CGFloat {
            let pick = Pick("5.9 km", sub: "reaches 20", onCard: true) {}.dynamicTypeSize(text)
            return try Measured(pick, in: CGSize(width: width, height: 400)).size.height
        }
        #expect(try height(90, .xxxLarge) > height(300, .xxxLarge) + 10)
        #expect(try height(80, .large) == 60, "as drawn")
    }

    @Test func rovingKeys() {
        func to(_ key: KeyEquivalent, from current: Int?, disabled: Set<Int> = [], of count: Int = 4) -> Int? {
            RovingChoice.target(key, from: current, count: count) { disabled.contains($0) }
        }
        #expect(to(.rightArrow, from: 0) == 1)
        #expect(to(.downArrow, from: 3) == 0)
        #expect(to(.leftArrow, from: 0) == 3)
        #expect(to(.upArrow, from: 2) == 1)
        #expect(to(.home, from: 2) == 0)
        #expect(to(.end, from: 0) == 3)
        #expect(to(.rightArrow, from: 0, disabled: [1, 2]) == 3)
        #expect(to(.end, from: 0, disabled: [3]) == 2)
        #expect(to(.home, from: 2, disabled: [0]) == 1)
        #expect(to(.rightArrow, from: nil) == 1, "from the first, which holds the focus")
        #expect(to(.home, from: 0) == nil, "already there")
        #expect(to(.rightArrow, from: 0, of: 1) == nil)
        #expect(to(.rightArrow, from: 0, disabled: [0, 1, 2, 3]) == nil)
        #expect(to(.space, from: 0) == nil)
        #expect(to(.rightArrow, from: nil, of: 0) == nil)
    }
}
