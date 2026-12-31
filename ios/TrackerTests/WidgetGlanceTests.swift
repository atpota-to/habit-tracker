// The widgets' faces (docs/ios/port/21-appintents-siri.md §10, §11.3;
// 11-screens-home-checkin.md §3.9; 13-screens-social-you.md §18), each drawn
// from here at the sizes the system gives it, because WidgetKit's own drawing
// can't be reached from a test: nothing is cut at any text size, and one said
// in the system's colours says the same.

import SwiftUI
import Testing
import TrackerKit
import WidgetKit

@testable import Tracker

@MainActor struct WidgetGlanceTests {
    /// The content's own room, the smallest phone's and the largest's.
    private static let small = [CGSize(width: 116, height: 116), CGSize(width: 138, height: 138)]
    private static let medium = [CGSize(width: 289, height: 116), CGSize(width: 332, height: 138)]
    private nonisolated static let texts: [DynamicTypeSize] = [.xSmall, .large, .xxxLarge, .accessibility5]

    private static func habit(_ name: String, _ i: Int = 0, input: String = "toggle", emoji: String? = nil) -> TrackerSnapshot {
        TrackerSnapshot(id: "at://did:plc:me/app.ethogram.number/\(i)", name: name, substrate: .number, inputMethod: input, labelID: .moss, glyph: .stretch, emoji: emoji)
    }

    private static let today: [TodayGlance] = [
        TodayGlance(done: 0, total: 1, rows: [.init(tracker: habit("Stretch"), isDone: false)]),
        TodayGlance(done: 2, total: 12, rows: (0..<12).map { .init(tracker: habit("Medicine with breakfast \($0)", $0, input: $0 == 3 ? "value" : "toggle"), isDone: $0 < 2) }),
        TodayGlance(area: FolderSnapshot(id: "at://did:plc:me/app.ethogram.folder/a", name: "Morning and mobility", memberIDs: [], reading: ""), done: 3, total: 3, rows: []),
    ]
    private static let checkins = ["6 to go", "Next at 20:30", "Not yet", "One is waiting"].flatMap { line in
        ["Evening check-in", "After lunch and before the school run check-in"].map {
            NextCheckinSnapshot(id: "evening", name: $0, line: line, time: line.hasSuffix("30") ? "20:30" : nil, toGo: 6, total: 7)
        }
    }
    private static let challenges = [
        ChallengeGlance(id: "a", name: "Autumn kilometres", place: "3rd of 6", figure: "47.6 km", line: "4.4 km to 2nd", labelID: .brick),
        ChallengeGlance(id: "b", name: "Read together every evening this winter", place: "112th of 1,204", figure: "1,204 pages", line: "Level with the one above", labelID: .plum),
        ChallengeGlance(id: "c", name: "Swim", place: nil, figure: "", line: "Starts on Monday 28 December", labelID: .slate),
        ChallengeGlance(id: "d", name: "Autumn kilometres", place: nil, figure: "47.6 km", line: "Most km between 7 December and 6 January", labelID: .brick),
    ]

    /// How tall a face is when its height is its own. `ViewThatFits` takes the
    /// last it was given when none fits, so one too tall for its room is cut.
    private func height(_ view: some View, width: CGFloat, room: CGFloat, _ text: DynamicTypeSize) throws -> CGFloat {
        let box = Box()
        let host = UIHostingController(rootView: Room(height: room, box: box) { view }.dynamicTypeSize(text))
        host.safeAreaRegions = []
        _ = host.sizeThatFits(in: CGSize(width: width, height: room))
        return try #require(box.height)
    }

    private nonisolated final class Box: @unchecked Sendable { var height: CGFloat? }

    /// Gives a view its room, and reads what it takes of it.
    private nonisolated struct Room: Layout {
        let height: CGFloat
        let box: Box

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let given = ProposedViewSize(width: proposal.width, height: height)
            box.height = subviews[0].sizeThatFits(given).height
            return given.replacingUnspecifiedDimensions()
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }

    private func fits(_ view: some View, _ size: CGSize, _ text: DynamicTypeSize, _ what: String, at place: SourceLocation = #_sourceLocation) throws {
        let taken = try height(view, width: size.width, room: size.height, text)
        #expect(taken <= size.height + 0.5, "\(what) takes \(taken) of \(size) at \(text)", sourceLocation: place)
    }

    @Test(arguments: texts) func nothingIsCut(_ text: DynamicTypeSize) throws {
        for (family, sizes) in [(WidgetFamily.systemSmall, Self.small), (.systemMedium, Self.medium)] {
            for size in sizes {
                for glance in Self.today { try fits(TodayGlanceView(reading: .ready(glance), family: family), size, text, "Today \(glance.total) \(family)") }
                for next in Self.checkins { try fits(CheckinGlanceView(reading: .ready(next), family: family), size, text, "\(next.line) \(family)") }
                for glance in Self.challenges { try fits(ChallengeGlanceView(reading: .ready(glance), family: family), size, text, "\(glance.name) \(family)") }
            }
        }
        let card = CGSize(width: 160, height: 72)
        for next in Self.checkins { try fits(CheckinGlanceView(reading: .ready(next), family: .accessoryRectangular), card, text, next.line) }
        for glance in Self.challenges { try fits(ChallengeGlanceView(reading: .ready(glance), family: .accessoryRectangular), card, text, glance.name) }
    }

    /// Everything said when there is nothing to show, in every family it is
    /// said in.
    @Test(arguments: texts) func theWordsForNothing(_ text: DynamicTypeSize) throws {
        let now = Date(timeIntervalSince1970: 1_790_000_000), cal = JSCalendar.current
        var words: Set<String> = []
        var empty = WidgetSnapshot(did: "did:plc:me", writtenAt: "")
        empty.isRead = true
        for read in [WidgetSnapshot(did: nil, writtenAt: ""), WidgetSnapshot(did: "did:plc:me", writtenAt: ""), empty] {
            if case .nothing(let said, _)? = GlanceTimeline.today(read, now: now, cal: cal).first?.reading { words.insert(said) }
            if case .nothing(let said, _)? = GlanceTimeline.nextCheckin(read, now: now).first?.reading { words.insert(said) }
            if case .nothing(let said, _)? = GlanceTimeline.challenge(read, now: now, cal: cal).first?.reading { words.insert(said) }
        }
        #expect(words.count == 5 && words.contains("Open the app and sign in first."))
        for said in words {
            for size in Self.small { try fits(GlanceNothing(words: said, family: .systemSmall), size, text, said) }
            for size in Self.medium { try fits(GlanceNothing(words: said, family: .systemMedium), size, text, said) }
            try fits(GlanceNothing(words: said, family: .accessoryRectangular), CGSize(width: 160, height: 72), text, said)
        }
    }

    /// Four in either size at the ordinary text size, and fewer once they are
    /// larger rather than one cut in half.
    @Test func asManyRowsAsFit() throws {
        func rows(_ size: CGSize, _ text: DynamicTypeSize) throws -> Int {
            // Every row is as tall, so what is taken says how many there are.
            func taken(_ count: Int) throws -> CGFloat {
                let glance = TodayGlance(done: 0, total: count, rows: (0..<count).map { .init(tracker: Self.habit("Stretch", $0), isDone: false) })
                return try height(TodayGlanceView(reading: .ready(glance), family: .systemSmall).fixedSize(horizontal: false, vertical: true), width: size.width, room: size.height, text)
            }
            return try (1 ... 4).last { try taken($0) <= size.height } ?? 0
        }
        #expect(try rows(Self.small[1], .large) == 4)
        #expect(try rows(Self.small[0], .xxxLarge) < 4 && rows(Self.small[0], .xxxLarge) >= 2)
    }

    /// In a tinted or a clear Home Screen every colour is one colour. A tick is
    /// cut out of its box, and Start is a wash with its word on it, where a
    /// white word on white would say nothing.
    @Test func inTheSystemsColours() throws {
        let side = 20.0
        func box(_ mark: GlanceBox.Mark, _ mode: WidgetRenderingMode) throws -> Painted {
            try Painted.inWindow(GlanceBox(mark: mark).foregroundStyle(.white).trackerLabel(.moss).environment(\.widgetRenderingMode, mode), size: CGSize(width: side, height: side))
        }
        for mode in [WidgetRenderingMode.accented, .vibrant] {
            let done = try box(.check(true), mode), open = try box(.check(false), mode)
            let paint = stride(from: 5.0, to: 15, by: 0.25).map { done.colour(10, $0).a }
            #expect(paint.max() ?? 0 > 0.95 && paint.min() ?? 1 < 0.2, "no tick in \(mode)")
            #expect(open.colour(10, 10).a < 0.05 && open.colour(0.75, 10).a > 0.3)
        }
        // A mark there is only how solid it is, so an emoji keeps its lights
        // and darks as that, and a black one can still be told from its box.
        for mode in [WidgetRenderingMode.accented, .vibrant] {
            func paint(_ emoji: String) throws -> [Double] {
                let mark = try box(.emoji(emoji), mode)
                return stride(from: 7.0, to: 13, by: 0.25).flatMap { y in stride(from: 7.0, to: 13, by: 0.25).map { mark.colour($0, y).a } }
            }
            for emoji in ["\u{1F4D6}", "\u{1F634}", "\u{1F522}"] {
                let all = try paint(emoji)
                #expect((all.max() ?? 0) - (all.min() ?? 0) > 0.25, "\(emoji) is a flat shape in \(mode)")
            }
            let wash = try box(.emoji(" "), mode).colour(10, 10).a
            #expect(try paint("\u{1F5A4}").max() ?? 0 > wash + 0.2, "a black heart can't be seen in \(mode)")
        }
        let done = try box(.check(true), .fullColor).colour(3, 10), solid = channels(UIColor(TrackerLabel.moss.palette.solid), .light)
        #expect(isNear(done, solid, within: 2))
    }

    /// While the phone is locked the system hides what is private, and that is
    /// every name and figure: two that differ by a digit, and digits are all as
    /// wide, are then drawn the same.
    @Test func hiddenWhileLocked() throws {
        func drawn(_ view: some View, _ size: CGSize, hides: Bool) throws -> [Bool] {
            let painted = try Painted.inWindow(view.foregroundStyle(.black).redacted(reason: hides ? .privacy : []), size: size, scale: 2)
            return stride(from: 0, to: size.height, by: 0.5).flatMap { y in stride(from: 0, to: size.width, by: 0.5).map { painted.colour($0, y).a > 0.5 } }
        }
        func check(_ size: CGSize, _ what: String, _ view: (_ digit: Int) -> some View, at place: SourceLocation = #_sourceLocation) throws {
            #expect(try drawn(view(2), size, hides: false) != drawn(view(8), size, hides: false), "\(what) shows neither", sourceLocation: place)
            #expect(try drawn(view(2), size, hides: true) == drawn(view(8), size, hides: true), "\(what) can be read", sourceLocation: place)
        }
        for (family, size) in [(WidgetFamily.systemSmall, Self.small[1]), (.systemMedium, Self.medium[1]), (.accessoryRectangular, CGSize(width: 160, height: 72))] {
            try check(size, "A check-in's name") { CheckinGlanceView(reading: .ready(.init(id: "a", name: "List \($0)", line: "6 to go", toGo: 6, total: 9)), family: family) }
            try check(size, "What is left in it") { CheckinGlanceView(reading: .ready(.init(id: "a", name: "List", line: "\($0) to go", toGo: 6, total: 9)), family: family) }
            try check(size, "A challenge's name") { ChallengeGlanceView(reading: .ready(.init(id: "", name: "Row \($0)", place: "3rd of 6", figure: "4 km", line: "", labelID: .plum)), family: family) }
            try check(size, "Your figure in it") { ChallengeGlanceView(reading: .ready(.init(id: "", name: "Row", place: "3rd of 6", figure: "\($0) km", line: "", labelID: .plum)), family: family) }
            guard family != .accessoryRectangular else { continue }
            try check(size, "A tracker's name") { digit in
                TodayGlanceView(reading: .ready(TodayGlance(done: 0, total: 1, rows: [.init(tracker: Self.habit("Pill \(digit)"), isDone: false)])), family: family)
            }
            // The emoji its owner picked says as much as the name does. Its
            // box is solid, so it is told by its colours.
            func box(_ emoji: String, hides: Bool) throws -> [Int] {
                let rows = [TodayGlance.Row(tracker: Self.habit("Pill", input: "value", emoji: emoji), isDone: false)]
                let view = TodayGlanceView(reading: .ready(TodayGlance(done: 0, total: 1, rows: rows)), family: family)
                let painted = try Painted.inWindow(view.redacted(reason: hides ? .privacy : []), size: size, scale: 2)
                return stride(from: 0, to: size.height, by: 0.5).flatMap { y in stride(from: 0, to: size.width, by: 0.5).map { Int(painted.colour($0, y).g / 64) } }
            }
            #expect(try box("\u{1F48A}", hides: false) != box("\u{1F37A}", hides: false), "no emoji shows")
            #expect(try box("\u{1F48A}", hides: true) == box("\u{1F37A}", hides: true), "A tracker's emoji can be read")
        }
        try check(CGSize(width: 72, height: 72), "What is left in it") { CheckinGlanceView(reading: .ready(.init(id: "a", name: "", line: "", toGo: $0, total: 9)), family: .accessoryCircular) }
        let start = Date.now - 600
        try check(CGSize(width: 370, height: 80), "The clock's tracker") { TimerGlanceName(clock: TimerGlance(trackerName: "Case \($0)", category: nil, startedAt: start, label: .plum)) }
    }

    /// The clock stops at its own width and stays on one line, however long
    /// it has run.
    @Test(arguments: texts) func theClocksCard(_ text: DynamicTypeSize) throws {
        for hours in [0.01, 1, 11, 101] {
            let clock = TimerGlance(trackerName: "Deep work on the long report", category: "Writing", startedAt: .now - hours * 3600, label: .plum)
            let taken = try height(TimerGlanceView(clock: clock), width: 370, room: 160, text)
            #expect(taken <= 160 && taken > 40)
            // The Smart Stack's and the car's.
            #expect(try height(TimerGlanceView(clock: clock, isSmall: true), width: 160, room: 110, text) <= 110)
        }
    }

    /// Each address a widget opens is one the app knows.
    @Test func everyTapLeadsSomewhere() throws {
        let tracker = "at://did:plc:me/app.ethogram.number/3kabc"
        for path in [Paths.homePath, Paths.trackersPath, Paths.checkinsPath, Paths.groupsPath, Paths.trackerPath(tracker), Paths.checkinPath("evening"),
                     Paths.challengePath("at://did:plc:me/app.ethogram.challenge/3kabc")] {
            let url = try #require(GlanceLink.url(path))
            #expect(url.scheme == "tracker" && url.path(percentEncoded: true) == path)
        }
    }
}
