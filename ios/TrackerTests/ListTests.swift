// Lists, headers and states (docs/ios/port/10-design-system.md §9.6): how tall
// a row is, what gives way when words don't fit, and what a tone paints.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor @Suite struct ListTests {
    private let phone = CGSize(width: 362, height: 2000)

    // MARK: Rows

    @Test func rowHeights() throws {
        func height(_ row: some View) throws -> CGFloat { try Measured(row, in: phone).size.height }
        #expect(try height(ListRow(title: "Check-ins", value: "3")) == 50)
        #expect(try height(ListRow(title: "Autumn kilometres", subtitle: "Most km in October")) == 64)
        #expect(try height(ListRow(title: "Water", size: .md)) == 56)
        #expect(try height(ListRow(title: "Water", size: .sm)) == 50)
        #expect(try height(ListRow(title: "Water", target: .perform {}, variant: .card)) == 56)
        #expect(try height(ListRow(title: "Morning check-in", subtitle: "Tomorrow at 07:00", target: .perform {}, variant: .card)) == 56)
        #expect(try height(ListRow(title: "Water", subtitle: "8 of 8", density: .tracker)) == 58)
        // The web's is 52.6, by its lines' own heights.
        #expect(try abs(height(ListRow(title: "Keyboard shortcuts", subtitle: "On this device only", size: .sm, density: .setting)) - 52.6) < 0.5)
    }

    /// Where words are largest, one word wider than the row shrinks: it would
    /// break inside.
    @Test func aValueOfOneWordKeepsItsLine() throws {
        func height(_ value: ListRowValue) throws -> CGFloat {
            let row = ListRow(title: "Bluesky", value: value, target: .perform {})
            return try Measured(row.dynamicTypeSize(.accessibility5), in: CGSize(width: 330, height: 2000)).size.height
        }
        #expect(try height("Recommended") == height("Off"))
        #expect(try height("Every day at 07:00") > height("Off"))
    }

    /// At the largest text sizes a section's action goes under its title, on a
    /// line of its own, and its words stay in it whatever the width leaves.
    @Test(arguments: [320.0, 343, 361, 363.67, 377, 393])
    func aSectionsActionStaysInItsLine(width: Double) throws {
        let head = SectionHead(title: "Groups", action: SectionAction(label: "See all", target: .perform {}))
            .frame(width: width)
            .dynamicTypeSize(.accessibility5)
        let height = try Measured(head).size.height
        let page = VStack(spacing: 0) { head; Color.clear.frame(height: 120) }.environment(\.colorScheme, .light)
        let ink = try #require(
            try Painted.inWindow(page, size: CGSize(width: width, height: height + 120), scale: 2).ink)
        #expect(ink.maxY < height)
        #expect(ink.minX >= 0)
    }

    /// A drawn subtitle and value are read as the words the row was given, and
    /// stand in the row's own type.
    @Test func aDrawnRowIsAsTallAsAWrittenOne() throws {
        let written = ListRow(title: "Autumn kilometres", subtitle: "Most km in October", value: "3rd")
        let drawn = ListRow(title: "Autumn kilometres", a11yValue: "Most km in October, 3rd") {
            EmptyView()
        } subtitle: {
            Text(verbatim: "Most km in October")
        } value: {
            Text(verbatim: "3rd")
        }
        #expect(try Measured(drawn, in: phone).size == Measured(written, in: phone).size)
    }

    @Test func aRowThatOpensHasAChevron() throws {
        func ink(_ target: ActionTarget?, chevron: Bool? = nil) throws -> CGFloat {
            let row = ListRow(title: "Check-ins", chevron: chevron, target: target).frame(width: 300)
            return try #require(try Painted(row.environment(\.colorScheme, .light)).ink).maxX
        }
        #expect(try ink(.perform {}) > 280)
        #expect(try ink(nil) < 200)
        #expect(try ink(.perform {}, chevron: false) < 200)
        #expect(try ink(nil, chevron: true) > 280)
    }

    /// CSS's `max-width: 55%`: a long value wraps rather than squeeze the title.
    @Test func aValueNeverTakesMoreThanItsShare() throws {
        func widths(_ value: CGFloat, in width: CGFloat) throws -> RGBA {
            let row = RowLayout(gap: 12) {
                Color.red.frame(height: 20).layoutValue(key: RowPart.self, value: .words)
                Color.blue.frame(minWidth: 0, idealWidth: value, maxWidth: value).frame(height: 20)
                    .layoutValue(key: RowPart.self, value: .value)
            }
            // Just inside the place the value may start at.
            return try Painted(row.frame(width: width), scale: 2).colour(width * 0.45 - 6, 10)
        }
        #expect(try widths(400, in: 200).b < 100, "the words and the gap keep 45%")
        #expect(try widths(150, in: 200).b < 100)
        #expect(try widths(40, in: 200).r > 200, "a short one leaves the words the rest")
    }

    /// At xxxLarge "Run" stood a letter to a line beside "5.9 km · 20.0 of 20
    /// this week": the value wraps before a word of the title does.
    @Test func aValueNeverBreaksAWordOfTheTitle() throws {
        func height(_ width: CGFloat) throws -> CGFloat {
            let row = ListRow(title: "Meditation", a11yValue: "") {
                Color.red.frame(width: 32, height: 32)
            } subtitle: {
                EmptyView()
            } value: {
                Color.blue.frame(minWidth: 0, idealWidth: 400, maxWidth: 400).frame(height: 10)
            }
            return try Measured(row.dynamicTypeSize(.xxxLarge), in: CGSize(width: width, height: 800)).size.height
        }
        #expect(try height(270) == height(600))
        #expect(HandleBreaks.parts("@mira.bsky.social") == "@mira .bsky .social")
    }

    /// "Same as Thursday" beside "Strength" in the column an iPad on its side
    /// gives the queue.
    @Test(arguments: [CheckinQueue.RowState.done, .current])
    func theQueueNeverBreaksAName(_ state: CheckinQueue.RowState) throws {
        func height(_ width: CGFloat) throws -> CGFloat {
            let queue = CheckinQueue(title: nil, items: [
                .init(id: "a", name: "Strength", color: nil, state: state, reading: "Same as Thursday", onSelect: {})
            ])
            return try Measured(queue.dynamicTypeSize(.xxxLarge), in: CGSize(width: width, height: 800)).size.height
        }
        #expect(try height(240) == height(600))
    }

    /// The value gives way only as far as the word needs, and keeps a third of
    /// the room the two share.
    @Test func theWidestWordIsMeasuredNotDrawn() throws {
        func place(of word: CGFloat) throws -> CGFloat {
            let row = RowLayout(gap: 10, valueShare: 0.8) {
                Color.red.frame(height: 20).layoutValue(key: RowPart.self, value: .words)
                Color.green.frame(width: word, height: 20).rowMeasure()
                Color.blue.frame(minWidth: 0, idealWidth: 400, maxWidth: 400).frame(height: 20)
                    .layoutValue(key: RowPart.self, value: .value)
            }
            let painted = try Painted(row.frame(width: 210), scale: 2)
            #expect(painted.colour(1, 10).r > 200, "the words are first, with no gap for what is measured")
            return try #require(stride(from: 0.0, to: 210, by: 1).first { painted.colour($0 + 0.5, 10).b > 200 })
        }
        #expect(abs(try place(of: 20) - 42) <= 1, "its share")
        #expect(abs(try place(of: 80) - 90) <= 1, "less, for a word of 80")
        #expect(abs(try place(of: 300) - 143) <= 1, "a third of 200 is its own")
    }

    /// At the largest text sizes a trailing control goes under the words.
    @Test func aRowsControlGoesUnder() throws {
        let row = ListRow(title: "Priya Nair", subtitle: "Tracks climbing") { EmptyView() } trailing: {
            Color.red.frame(width: 90, height: 44)
        }
        #expect(try Measured(row, in: phone).size.height == 64)
        let large = try Measured(row.dynamicTypeSize(.accessibility3), in: phone).size.height
        #expect(large > 64 + 44, "\(large)")
    }

    @Test func handlesBreakAtTheirDots() {
        #expect(HandleBreaks.text("@mira.bsky.social") == "@mira\u{200B}\u{2060}.bsky\u{200B}\u{2060}.social")
        #expect(HandleBreaks.text("Run 8.4 km") == "Run 8.4 km")
        #expect(HandleBreaks.text("mira.bsky.social") == "mira.bsky.social")
        #expect(HandleBreaks.within("It carries 8.4 km, @mira.test, so far.") == "It carries 8.4 km, @mira\u{200B}\u{2060}.test, so far.")
    }

    /// The hairline between two rows is drawn over the seam, takes no room, and
    /// the last row has none.
    @Test func rulesBetweenRows() throws {
        func list(rules: Bool) -> some View {
            ConceptList(rules: rules) {
                Color.clear.frame(height: 50)
                Color.clear.frame(height: 50)
            }
            .frame(width: 100)
        }
        #expect(try Measured(list(rules: true)).size.height == 100)
        let ruled = try Painted(list(rules: true).environment(\.colorScheme, .light), scale: 2)
        #expect(ruled.colour(50, 50.5).a > 0)
        #expect(ruled.colour(50, 48.5).a == 0)
        #expect(ruled.colour(50, 99.5).a == 0)
        #expect(try Painted(list(rules: false).background(.white.opacity(0.01)), scale: 2).colour(50, 50.5).a < 0.1)
    }

    // MARK: Lines that wrap

    @Test func flowLines() throws {
        func box(_ width: CGFloat, _ height: CGFloat = 20) -> some View { Color.red.frame(width: width, height: height) }
        let three = FlowLayout(spacing: 10, lineSpacing: 4) {
            box(60)
            box(60, 30)
            box(60)
        }
        #expect(try Measured(three, in: CGSize(width: 200, height: 900)).size == CGSize(width: 200, height: 30))
        #expect(try Measured(three, in: CGSize(width: 199, height: 900)).size == CGSize(width: 130, height: 54))
        #expect(try Measured(three, in: CGSize(width: 60, height: 900)).size == CGSize(width: 60, height: 78))

        // Against both edges; a line of one starts at the leading edge.
        let spread = FlowLayout(spacing: 10, lines: .spread) { box(40); box(40) }.frame(width: 200)
        let painted = try Painted(spread, scale: 2)
        #expect(painted.colour(20, 10).a == 1)
        #expect(painted.colour(100, 10).a == 0)
        #expect(painted.colour(180, 10).a == 1)
        let centred = try Painted(FlowLayout(lines: .center) { box(40) }.frame(width: 200), scale: 2)
        #expect(centred.colour(70, 10).a == 0)
        #expect(centred.colour(100, 10).a == 1)
    }

    // MARK: Chips and icons

    @Test func chipSizes() throws {
        func height(_ chip: Chip) throws -> CGFloat { try Measured(chip).size.height }
        #expect(try ChipSize.allCases.map { try height(Chip("Run", size: $0)) } == [28, 32, 44])
        #expect(try height(Chip("Default", tone: .badge, size: .lg)) == 22, "a badge has one size")
        #expect(try Measured(RemovableChip("5 km") {}).size.height == 44)
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func chipFills(_ scheme: ColorScheme) throws {
        let theme: ThemedColor.Theme = scheme == .dark ? .dark : .light
        func fill(_ tone: ChipTone) throws -> RGBA {
            try Painted(Chip("Run", tone: tone, color: .brick, size: .lg, dot: false).environment(\.colorScheme, scheme)).colour(6, 22)
        }
        #expect(isNear(try fill(.tint), LabelTokens.colors(.brick).tint[theme], within: 1))
        #expect(isNear(try fill(.neutral), NeutralTokens.fill[theme], within: 1))
        #expect(isNear(try fill(.dark), NeutralTokens.checkinChip[theme], within: 1))
    }

    /// The circle doesn't grow with the text, and takes the word's initials.
    @Test(arguments: AvatarSize.allCases)
    func avatars(_ size: AvatarSize) throws {
        let avatar = Avatar(name: "Mira Okafor", size: size)
        #expect(try Measured(avatar).size == CGSize(width: size.diameter, height: size.diameter))
        #expect(try Measured(avatar.dynamicTypeSize(.accessibility5)).size.width == size.diameter)
    }

    @Test func anAvatarOfYoursIsInk() throws {
        func edge(_ tone: AvatarTone) throws -> RGBA {
            try Painted(Avatar(name: "Alex", initials: "You", size: .s32, tone: tone).environment(\.colorScheme, .light)).colour(16, 3)
        }
        #expect(isNear(try edge(.ink), NeutralTokens.ink.light, within: 1))
        #expect(isNear(try edge(.neutral), NeutralTokens.avatar.light, within: 1))
    }

    @Test func aStackOverlaps() throws {
        let stack = AvatarStack(names: ["Mira Okafor", "Jonas Berg", "Sam Lee", "Ana Ruiz"])
        #expect(try Measured(stack).size.width == 32 * 3 - 8 * 2, "three at the most")
    }

    // MARK: States

    /// A placeholder has the height of what it stands for, so nothing moves
    /// when that arrives.
    /// Its line is 34 of the font's zeros wide, the web's `34ch`: these words
    /// just fit in one.
    @Test func anEmptyStatesLineIsAsWideAsTheWebs() throws {
        func height(_ message: String) throws -> CGFloat {
            try Measured(EmptyState(title: "No match", message: message, tone: .plain), in: phone).size.height
        }
        #expect(try height("Check the spelling, or search ideas instead.") == height("Check it."))
        #expect(try height("Check the spelling, or search the ideas instead.") > height("Check it."))
    }

    @Test func skeletonsHoldTheirPlace() throws {
        #expect(try Measured(SkeletonBlock(height: 56), in: phone).size == CGSize(width: 362, height: 56))
        #expect(try Measured(SkeletonBlock(width: 32, height: 32, circle: true), in: phone).size == CGSize(width: 32, height: 32))
        #expect(try Measured(SkeletonRow(), in: phone).size.height == Size.rowH)
    }

    /// A tracker's colour runs up under the status bar, in a page that scrolls
    /// too, and its words start below it.
    @Test(arguments: [false, true])
    func theSolidRunsUnderTheStatusBar(scrolls: Bool) throws {
        let hero = SolidHero(color: .brick, back: BackTarget(label: "Trackers", target: .perform {}), title: "Run")
        let page = Group {
            if scrolls {
                ScrollView { hero }
            } else {
                VStack(spacing: 0) {
                    hero
                    Spacer(minLength: 0)
                }
            }
        }
        .environment(\.layoutMode, .phone)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: page.dynamicTypeSize(.large))
        host.additionalSafeAreaInsets.top = 60
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 700)
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: .now + 0.2)
        let painted = try Painted.of(host.view, scale: 1)
        let solid = LabelTokens.colors(.brick).solid.light
        let top = host.view.safeAreaInsets.top
        #expect(top >= 60)
        #expect(isNear(painted.colour(4, 1), solid, within: 2), "the screen's own top")
        #expect(isNear(painted.colour(4, top - 2), solid, within: 2))
        #expect(isNear(painted.colour(4, top + 30), solid, within: 2))
        #expect(!isNear(painted.colour(4, 600), solid, within: 2), "and no further than its words")
    }

    @Test func aBackLinkIsATarget() throws {
        let link = try Measured(BackLink("Friends", target: .perform {})).size
        #expect(link.height == 44)
        #expect(link.width > 44)
        // Its words wrap rather than leave the page at the largest sizes.
        let long = BackLink("Groups and challenges", target: .perform {}).dynamicTypeSize(.accessibility5)
        #expect(try Measured(long, in: CGSize(width: 320, height: 900)).size.width <= 320)
    }
}
