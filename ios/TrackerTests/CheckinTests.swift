// The check-in's hero, card and inputs (docs/ios/port/10-design-system.md
// §9.11): their sizes as laid out, what a drag and a hardware keyboard do to
// a figure and a rating, and what a tone paints. What a tap and a typed figure
// do is PrimitivesTests'.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor @Suite struct CheckinTests {
    private let phone = CGSize(width: 330, height: 2000)

    // MARK: A drag

    private let km = StepperModel(step: 0.1, decimals: 2, range: nil)

    @Test func eightPointsAreAStep() {
        let drag = AmountDrag(from: 5.9)
        #expect(drag.value(at: 5, model: km, dragStep: 8) == 6.0)
        #expect(drag.value(at: 3, model: km, dragStep: 8) == 5.9)
        #expect(drag.value(at: 80, model: km, dragStep: 8) == 6.9)
        #expect(drag.value(at: -80, model: km, dragStep: 8) == 4.9)
        #expect(drag.value(at: 0, model: km, dragStep: 8) == 5.9, "back where it started")
        #expect(drag.value(at: -9000, model: km, dragStep: 8) == 0, "never past the least")
    }

    /// It is one drag or the other from its first four points: sideways the
    /// figure's, up or down the page's.
    @Test func aDragIsDecidedAtItsStart() {
        #expect(SidewaysDrag.isSideways(CGSize(width: 3, height: 1)) == nil, "still a tap")
        #expect(SidewaysDrag.isSideways(CGSize(width: -5, height: 1)) == true)
        #expect(SidewaysDrag.isSideways(CGSize(width: 2, height: -5)) == false)
        #expect(SidewaysDrag.isSideways(CGSize(width: 4, height: 4)) == true)
    }

    // MARK: Keys

    private func figure(_ key: KeyEquivalent, _ characters: String = "", _ modifiers: EventModifiers = []) -> AmountKeys.Action? {
        AmountKeys.action(for: key, characters: characters, modifiers: modifiers, model: km, from: 5.9)
    }

    @Test func arrowsMoveAFigureAndDigitsWriteOne() {
        #expect(figure(.leftArrow) == .set(5.8))
        #expect(figure(.rightArrow) == .set(6.0))
        #expect(figure(.upArrow) == .set(6.0))
        #expect(figure(.downArrow) == .set(5.8))
        #expect(figure(.return) == .write(nil))
        #expect(figure(.space, " ") == .write(nil))
        #expect(figure("7", "7") == .write("7"))
        #expect(figure(".", ".") == .write("."))
        #expect(figure(",", ",") == .write(","))
        // The arrows carry the number pad's modifier.
        #expect(figure(.rightArrow, "", .numericPad) == .set(6.0))
        // Nothing else is its business: the card's own keys pass through.
        #expect(figure("l", "l") == nil)
        #expect(figure("n", "n") == nil)
        #expect(figure("7", "7", .command) == nil)
        #expect(figure(.escape) == nil)
    }

    private func rating(_ key: KeyEquivalent, from current: Int?, digits: Bool = true, _ modifiers: EventModifiers = []) -> RatingKeys.Action? {
        RatingKeys.action(for: key, modifiers: modifiers, from: current, values: [1, 2, 3, 4, 5], digits: digits)
    }

    /// An arrow only looks: it never logs an answer.
    @Test func arrowsNeverAnswerARating() {
        #expect(rating(.rightArrow, from: 2) == .move(3))
        #expect(rating(.leftArrow, from: 2) == .move(1))
        #expect(rating(.rightArrow, from: 4) == .move(0), "round the end")
        #expect(rating(.leftArrow, from: 0) == .move(4))
        #expect(rating(.home, from: 3) == .move(0))
        #expect(rating(.end, from: 0) == .move(4))
        #expect(rating(.space, from: 3) == .log(3))
        #expect(rating(.return, from: nil) == .log(0))
        #expect(rating("4", from: nil) == .log(3))
        #expect(rating("4", from: nil, digits: false) == nil)
        #expect(rating("6", from: nil) == nil)
        #expect(rating(.rightArrow, from: 2, .command) == nil)
        #expect(RatingKeys.action(for: .space, from: nil, values: [], digits: true) == nil)
    }

    // MARK: The inputs

    @Test func answersKeepTheirRoom() throws {
        func rating(_ surface: InputSurface) -> some View {
            RatingInput(value: nil, label: "How was today?", surface: surface) { _ in }
        }
        #expect(try Measured(rating(.card), in: phone).size == CGSize(width: 330, height: 132))
        #expect(try Measured(rating(.page), in: phone).size.height == 96)
        func yesNo(_ surface: InputSurface) -> some View {
            YesNoInput(value: nil, label: "Did you stretch?", surface: surface) {} onNo: {}
        }
        #expect(try Measured(yesNo(.card), in: phone).size.height == 132)
        #expect(try Measured(yesNo(.page), in: phone).size.height == 104)
    }

    /// Five answers under each other, and two, where no word would fit.
    @Test func answersStackWithLargeText() throws {
        let rating = RatingInput(value: nil, label: "How was today?") { _ in }.dynamicTypeSize(.accessibility3)
        #expect(try Measured(rating, in: phone).size.height >= 5 * 60 + 4 * 8)
        let yesNo = YesNoInput(value: nil, label: "Did you stretch?") {} onNo: {}
        #expect(try Measured(yesNo.dynamicTypeSize(.accessibility3), in: phone).size.height >= 2 * 132 + 8)
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func theLoggedAnswerIsTheBrightest(_ scheme: ColorScheme) throws {
        let theme: ThemedColor.Theme = scheme == .dark ? .dark : .light
        func corner(_ value: Int?, _ surface: InputSurface) throws -> RGBA {
            try Painted(
                RatingInput(value: value, label: "How was today?", surface: surface, layout: .phone) { _ in }
                    .frame(width: 330).trackerLabel(.plum).environment(\.colorScheme, scheme), scale: 2
            ).colour(30, 5)
        }
        let plum = LabelTokens.colors(.plum)
        #expect(isNear(try corner(1, .card), RGBA(r: 255, g: 255, b: 255, a: 1), within: 1))
        #expect(isNear(try corner(1, .page), plum.solid[theme], within: 1))
        #expect(isNear(try corner(2, .page), plum.tint[theme], within: 1))
    }

    /// The minus stands still while the figure grows: a long one is drawn
    /// smaller, never under a button.
    @Test func aLongFigureKeepsClearOfTheNudges() throws {
        func amount(_ value: Double) -> some View {
            AmountInput(value: .constant(value), step: 0.1, unit: "km", label: "Distance in km", showLog: false)
                .trackerLabel(.brick)
        }
        #expect(try Measured(amount(5.9), in: phone).size.width == 330)
        #expect(try Measured(amount(123456.7), in: phone).size.width == 330)
    }

    @Test func logIsLeftOutWhereAFootHasIt() throws {
        func height(_ log: Bool) throws -> CGFloat {
            try Measured(
                AmountInput(value: .constant(5.9), step: 0.1, label: "Distance", showLog: log) { _ in }, in: phone
            ).size.height
        }
        #expect(try height(true) == height(false) + 10 + 60)
    }

    // MARK: The card

    private func card(layout: LayoutMode = .phone, peek: TrackerLabel? = nil) -> some View {
        CheckinCard(
            color: .plum, icon: .mood, name: "Mood", question: "How was today, overall?", onBack: {}, onLater: {},
            peekColor: peek, layout: layout
        ) { _ in RatingInput(value: nil, label: "How was today, overall?") { _ in } }
    }

    /// On iPhone the card fills the height it is given, its input at the foot;
    /// on iPad it is as tall as it needs.
    @Test func aCardFillsAPhone() throws {
        #expect(try Measured(card().frame(width: 382, height: 640)).size.height == 640)
        let painted = try Painted(card().frame(width: 382, height: 640).environment(\.colorScheme, .light), scale: 1)
        let solid = LabelTokens.colors(.plum).solid.light
        #expect(isNear(painted.colour(191, 320), solid, within: 1.5))
        #expect(isNear(painted.colour(191, 632), solid, within: 1.5))
        let pad = try Measured(card(layout: .desktop), in: CGSize(width: 648, height: 2000)).size.height
        #expect(pad < 640, "\(pad)")
    }

    /// The next card shows 16 points under this one.
    @Test func theNextCardPeeks() throws {
        let painted = try Painted(card(peek: .moss).frame(width: 382, height: 640).environment(\.colorScheme, .light), scale: 1)
        // Under this one's shadow: moss is the one that is greener than red.
        let peek = painted.colour(191, 637)
        #expect(peek.a == 1 && peek.g > peek.r * 1.3, "\(peek)")
        #expect(isNear(painted.colour(191, 616), LabelTokens.colors(.plum).solid.light, within: 1.5))
    }

    // MARK: Progress

    @Test func segments() throws {
        func bar(_ surface: SegmentedProgress.Surface, layout: LayoutMode = .phone) -> some View {
            SegmentedProgress(total: 4, current: 2, color: .plum, surface: surface, layout: layout).frame(width: 412)
        }
        #expect(try Measured(bar(.checkin)).size.height == 5)
        #expect(try Measured(bar(.checkin, layout: .desktop)).size.height == 6)
        // Four of 100, four apart.
        let dark = try Painted(bar(.checkin).environment(\.colorScheme, .light), scale: 2)
        #expect(isNear(dark.colour(50, 2.5), RGBA(r: 255, g: 255, b: 255, a: 1), within: 1))
        #expect(isNear(dark.colour(154, 2.5), LabelTokens.colors(.plum).bright.light, within: 1))
        #expect(isNear(dark.colour(258, 2.5), NeutralTokens.checkinTrack.light, within: 1))
        let light = try Painted(bar(.light).environment(\.colorScheme, .light), scale: 2)
        #expect(isNear(light.colour(154, 2.5), NeutralTokens.ink.light, within: 1), "a flow's step has no colour")
    }

    // MARK: The hero

    /// Start stands under the words on iPhone, beside them on iPad while there
    /// is room.
    @Test func startStandsWhereThereIsRoom() throws {
        func hero(_ layout: LayoutMode) -> some View {
            CheckinHero(
                name: "Evening check-in", remaining: 6, line: "About 2 minutes", start: .perform {}, layout: layout)
        }
        let narrow = try Measured(hero(.desktop), in: CGSize(width: 480, height: 2000)).size.height
        let wide = try Measured(hero(.desktop), in: CGSize(width: 760, height: 2000)).size.height
        #expect(narrow > wide + 60, "\(narrow), \(wide)")
        #expect(try Measured(hero(.phone), in: phone).size.width == phone.width)
    }

    /// At the largest text size a card on a phone breaks its words into lines,
    /// and each line has its height. The audit can't tell: it finds words as
    /// wide as their longest line cut (GalleryAuditTests).
    @Test func aCheckinsWordsWrapWhole() throws {
        func height(_ view: some View, width: CGFloat = 2000) throws -> CGFloat {
            try Measured(view.dynamicTypeSize(.accessibility5), in: CGSize(width: width, height: 4000)).size.height
        }
        func hero(_ headline: String, start: String) throws -> CGFloat {
            let hero = CheckinHero(
                name: "Mood", state: .catchup, headline: headline, startLabel: start, start: .perform {}, layout: .phone)
            return try height(hero, width: 338)
        }
        let short = try hero("One", start: "Answer")
        let line = try height(Text(verbatim: "One").type(.question))
        #expect(abs(try hero("One left from last night", start: "Answer") - short - 2 * line) <= 1)
        let buttonLine = try height(Text(verbatim: "Answer").type(.button))
        #expect(abs(try hero("One", start: "Answer it now") - short - buttonLine) <= 1)
        let words = "How was today, overall?"
        let question = BalancedLines {
            Text(verbatim: words).type(.question)
            Text(verbatim: BalancedLines.stacked(words)).type(.question).hidden()
        }
        #expect(abs(try height(question, width: 338) - 3 * line) <= 1)
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func theHeroIsDarkInBothThemes(_ scheme: ColorScheme) throws {
        let hero = CheckinHero(name: "Evening check-in", remaining: 6, start: .perform {}, layout: .phone).frame(width: 362)
        let painted = try Painted(hero.environment(\.colorScheme, scheme), scale: 2)
        #expect(isNear(painted.colour(181, 8), NeutralTokens.checkin[scheme == .dark ? .dark : .light], within: 1))
    }

    /// Mounted before the first answer, it takes no room on a phone; on iPad its
    /// place is there, so the card doesn't move when that comes.
    @Test func anEmptyStripTakesNoRoomOnAPhone() throws {
        #expect(try Measured(UndoStrip(text: nil, onUndo: {}), in: phone).size.height == 0)
        #expect(try Measured(UndoStrip(text: nil, onUndo: {}, layout: .desktop), in: phone).size.height == 44)
        #expect(try Measured(UndoStrip(text: "Mood: Good", onUndo: {}, onNote: {}), in: phone).size == CGSize(width: 330, height: 48))
    }

    /// A figure's line is shorter than its font's: given that much height, it
    /// is still drawn whole, and only a narrow place makes it smaller.
    @Test(arguments: [TypeRole.clockCard, .amountCard, .heroXL])
    func aFigureKeepsItsSizeInItsOwnLine(role: TypeRole) throws {
        let figure = Text(verbatim: "0:42").type(role)
        let whole = try Measured(figure).size
        #expect(try Measured(figure, in: CGSize(width: whole.width, height: whole.height)).size == whole)
        #expect(try Measured(figure, in: CGSize(width: whole.width * 0.7, height: 400)).size.width < whole.width)
    }

    /// The clock's second hand: the figure is drawn again where it was.
    @Test func aRunningClockStaysPut() throws {
        func face(_ seconds: Int) -> some View {
            ClockFace(running: true, elapsed: seconds, line: "Since 21:02", onStart: {}, onStop: {})
                .trackerLabel(.brick).environment(\.colorScheme, .light).dynamicTypeSize(.large)
        }
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: face(41))
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        window.backgroundColor = .clear
        window.rootViewController = host
        window.frame = CGRect(x: 0, y: 0, width: 330, height: 230)
        window.isHidden = false
        defer { window.isHidden = true }
        for second in [41, 42, 43] {
            host.rootView = face(second)
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: .now + 0.1)
        }
        let (ticked, fresh) = (
            try Painted.of(host.view, scale: 2),
            try Painted.inWindow(face(43), size: CGSize(width: 330, height: 230), scale: 2))
        let differing = stride(from: 1.0, to: 329, by: 3).reduce(0) { count, x in
            count + stride(from: 1.0, to: 140, by: 3).count { !isNear(ticked.colour(x, $0), fresh.colour(x, $0), within: 40) }
        }
        #expect(differing == 0, "\(differing) points")
    }
}
