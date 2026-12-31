// A board's tile as drawn (docs/ios/port/10-design-system.md §9.9): its sizes,
// its colours and where its parts stand. Its presses and what VoiceOver reads
// are PrimitivesTests'.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor @Suite struct TileTests {
    private func height(_ tile: some View, in width: CGFloat = 170, _ mode: LayoutMode = .phone) throws -> CGFloat {
        try Measured(
            tile.fixedSize(horizontal: false, vertical: true).environment(\.layoutMode, mode),
            in: CGSize(width: width, height: 900)
        ).size.height
    }

    /// 150 on a phone's half, 140 for a wide one or on an iPad, 164 for `.lg`.
    @Test func heights() throws {
        let words = Tile(color: .moss, title: "Meditate", value: "13", unit: "days")
        #expect(try height(words) == 150)
        #expect(try height(words, .desktop) == 140)
        #expect(try height(Tile(color: .moss, title: "Meditate", size: .lg), .desktop) == 164)
        #expect(try height(Tile(color: .moss, title: "Run", span: 2, layout: .row), in: 350) == 140)
        // Its own: 14 above and below on a half, 16 else, round a line of 20.
        #expect(try height(Tile(color: .moss, title: "Mood", size: .auto)) == 48)
        #expect(try height(Tile(color: .moss, title: "Mood", size: .auto, span: 2), in: 350) == 52)
        #expect(try height(Tile(color: .moss, title: "Mood", size: .auto), .desktop) == 52)
    }

    @Test func aTileFillsItsPlaceOnTheBoard() throws {
        let board = Board(label: "Board") {
            Tile(color: .brick, title: "Run", size: .auto)
            Tile(color: .slate, title: "Water", note: "One\nTwo\nThree", size: .auto)
            Tile(color: .plum, title: "Mood", size: .auto, span: 2)
        }
        let painted = try Painted(
            board.frame(width: 350).fixedSize(horizontal: false, vertical: true)
                .environment(\.layoutMode, .phone).environment(\.colorScheme, .light))
        // Three lines of 18, 4 under the name: 106 high, and the first is too.
        #expect(isNear(painted.colour(80, 100), LabelTokens.colors(.brick).tint.light, within: 1.5))
        #expect(isNear(painted.colour(270, 100), LabelTokens.colors(.slate).tint.light, within: 1.5))
        #expect(painted.colour(175, 60).a == 0, "the gap between them")
        #expect(isNear(painted.colour(175, 160), LabelTokens.colors(.plum).tint.light, within: 1.5), "it takes both columns")
    }

    /// On a zoomed phone a column is some 135 wide: the ring gives the plus its
    /// room, where a tile that wouldn't shrink ran over its neighbour.
    @Test func aRingMakesRoomForThePlus() throws {
        let tile = Tile(color: .slate, title: "Water", action: TileAction(label: "Add", icon: .plus) {}) {
            Ring(value: 5, max: 8, size: Size.ringPhoneTile)
        }
        .environment(\.layoutMode, .phone)
        #expect(try Measured(tile, in: CGSize(width: 135, height: 900)).size.width == 135)
        #expect(try Measured(tile, in: CGSize(width: 170, height: 900)).size.width == 170)
    }

    /// The meta stands at the end of the name's line, on its baseline, and never
    /// takes more than 60% of it.
    @Test func metaIsBesideTheName() throws {
        func words(_ meta: String?) throws -> CGFloat {
            try height(Tile(color: .plum, title: "Mood", meta: meta, size: .auto), in: 334, .desktop)
        }
        #expect(try words(nil) == 52)
        #expect(try words("Average 3.3") <= 54, "one line")
        #expect(try words("Average 3.3 over the last six days, not rated today") > 60, "a long one wraps")
        // The name wraps rather than push it out.
        let long = Tile(color: .plum, title: "How well I slept last night", meta: "Average 3.3", size: .auto)
        #expect(try height(long, in: 200, .desktop) > 60)
        #expect(try Measured(long, in: CGSize(width: 200, height: 900)).size.width == 200)
        // A word is never broken for it: "Mood" and its eye stand over the meta.
        let narrow = Tile(color: .plum, title: "Mood", offProfile: true, meta: "Average 3.3", size: .auto)
        #expect(try height(narrow, in: 154, .desktop) == 70)
        #expect(try height(narrow, in: 200, .desktop) <= 54)
    }

    /// The dots stand in the head's corner, which is as tall as their 44 (the
    /// name's line is 20), and never push the name off.
    @Test func dotsInTheCorner() throws {
        let dots = MoreMenu(label: "More: report Run", items: [MenuItem(title: "Report this tracker", icon: .flag) {}])
        func tile(_ title: String, _ more: MoreMenu?) -> some View { Tile(color: .brick, title: title, more: more, note: "4 days", size: .auto) }
        #expect(try height(tile("Run", dots)) == height(tile("Run", nil)) + 24)
        #expect(try Measured(tile("A tracker with a long name of its own", dots), in: CGSize(width: 170, height: 900)).size.width == 170)
    }

    /// Someone else's tracker (web spec §10.40): its emoji on a chip of 40, 10
    /// over a name at a section's size (a line of 24), and the dots level with
    /// the chip, taking no room of their own.
    @Test func someoneElsesTracker() throws {
        let dots = MoreMenu(label: "More: report Run", items: [MenuItem(title: "Report this tracker", icon: .flag) {}])
        func tile(_ title: String = "Run", _ more: MoreMenu? = nil, action: Bool = false) -> some View {
            Tile(
                color: .brick, emoji: "🏃", title: title, titleSize: .lg, more: more, value: "32.1", unit: "km", valueSize: .sm,
                note: "this week", action: action ? TileAction(label: "Track this too: Run", icon: .plus, text: "Track this too") {} : nil,
                size: .auto)
        }
        // 14 round it; 40, 10 and 24; the figure 4 under, in a line of 32; its note 4 under, in one of 18.
        #expect(try height(tile()) == 160)
        #expect(try height(tile("Run", dots)) == 160, "the dots stand beside the chip")
        // 8 over an action of 44.
        #expect(try height(tile("Run", dots, action: true)) == 212)
        #expect(try height(tile(), .desktop) == 164)
        #expect(try height(tile("Run", dots, action: true), .desktop) == 216)
        // The dots reach into the tile's padding and never widen it.
        #expect(try Measured(tile("Run", dots), in: CGSize(width: 170, height: 900)).size.width == 170)
        // A long name takes two lines and no more.
        #expect(try height(tile("Stretch every morning before I go to work, and again at night")) == 160 + 24)
        // At the largest text it takes every line it needs: a longer name is a taller tile.
        let long = "Stretch every morning before I go to work"
        #expect(
            try height(tile(long + ", and again at night").dynamicTypeSize(.accessibility5))
                > height(tile(long).dynamicTypeSize(.accessibility5)))
        // With no emoji the dots keep the end of the name's line, as tall as their 44.
        let bare = Tile(color: .brick, title: "Run", titleSize: .lg, more: dots, note: "this week", size: .auto)
        #expect(try height(bare) == 14 + 44 + 4 + 18 + 14)
    }

    /// Whose it is stands on the tile's foot whatever is over it, so a row of
    /// tiles lines up: 8 over a line of 18, and at the foot of a taller place.
    @Test func whoseItIsStandsAtTheFoot() throws {
        func tile(_ byline: String?) -> some View {
            Tile(color: .brick, emoji: "🏃", title: "Run", titleSize: .lg, note: "An amount", byline: byline, size: .auto)
        }
        #expect(try height(tile("@jonasberg.bsky.social"), in: 334, .desktop) == height(tile(nil), in: 334, .desktop) + 26)
        let tall = try Measured(
            tile("@jonasberg.bsky.social").frame(height: 300).environment(\.layoutMode, .desktop), in: CGSize(width: 334, height: 900))
        #expect(tall.size.height == 300)
        #expect(tall.lastBaseline > 300 - 16 - 18 && tall.lastBaseline < 300 - 16, "its line is the last, 16 from the foot")
    }

    /// "An amount · 40 km a week" is one line where it fits; else a phrase to a
    /// line, never broken inside one, and no dot left at a line's end.
    @Test func aNoteBreaksBetweenItsPhrases() throws {
        let note = TileNote(words: "An amount · 40 km a week", phrases: ["An amount", "40 km a week"])
        func lines(_ note: TileNote, in width: CGFloat) throws -> CGFloat {
            (try height(Tile(color: .brick, title: "Run", notes: [note], size: .auto), in: width, .desktop) - 52 - 4) / 18
        }
        #expect(try lines(note, in: 334) == 1)
        #expect(try lines(note, in: 170) == 2)
        // As narrow as "40 km a week" alone.
        #expect(try lines(note, in: 122) == 2)
        // A phrase to a line, not the words wrapped where they fall: three
        // phrases take three lines where the same words unbroken take two.
        let three = TileNote(words: "An amount · 40 km a week · since May", phrases: ["An amount", "40 km a week", "since May"])
        #expect(try lines(three, in: 170) == 3)
        #expect(try lines(TileNote(words: three.words), in: 170) == 2)
    }

    /// Someone's words take three lines at most; a figure's note all it needs.
    @Test func aNoteTakesItsLines() throws {
        let long = String(repeating: "Last tomatoes in, beans are done. ", count: 8)
        func words(_ note: String, _ lines: Int?) throws -> CGFloat {
            try height(Tile(color: .moss, title: "Garden", note: note, noteLines: lines, size: .auto))
        }
        #expect(try words(long, 3) == words("One\nTwo\nThree", nil))
        #expect(try words(long, nil) > words(long, 3))
        #expect(try words("Short", 3) == words("Short", nil))
    }

    @Test func theSelectedTileHasARing() throws {
        func edge(_ selected: Bool) throws -> Painted {
            try Painted(
                Tile(color: .moss, title: "Stretch", target: .perform {}, selected: selected, size: .auto)
                    .frame(width: 200).padding(10)
                    .environment(\.layoutMode, .desktop).environment(\.colorScheme, .light))
        }
        let on = try edge(true)
        #expect(isNear(on.colour(110, 7), NeutralTokens.ink.light, within: 1.5), "2 of ink")
        #expect(isNear(on.colour(110, 9), NeutralTokens.canvas.light, within: 1.5), "round 2 of the canvas")
        #expect(on.colour(110, 5).a == 0)
        #expect(try edge(false).colour(110, 7).a == 0)
        #expect(isNear(try edge(false).colour(110, 14), LabelTokens.colors(.moss).tint.light, within: 1.5))
    }

    /// A chart that grows takes all the room the words leave.
    @Test func aChartGrows() throws {
        let tile = Tile(color: .brick, title: "Run") { MiniBars(values: [8], fill: true) }
            .frame(width: 200, height: 300).environment(\.layoutMode, .desktop).environment(\.colorScheme, .light)
        let painted = try Painted(tile)
        let mark = LabelTokens.colors(.brick).mark.light
        // 16, the name's 20 and 8 over the chart, which runs to 284.
        #expect(isNear(painted.colour(100, 47), mark, within: 1.5))
        #expect(isNear(painted.colour(100, 282), mark, within: 1.5))
        #expect(!isNear(painted.colour(100, 41), mark, within: 40))
    }

    /// In a row a taller tile stretches, the figure keeps its size.
    @Test func theFigureKeepsItsSizeInATallerRow() throws {
        func digits(_ height: CGFloat?) throws -> Int {
            let tile = Tile(color: .slate, title: "Distance", value: "42.3", unit: "km", note: "At least 60 km", size: .auto) {
                ProgressBar(value: 42.3, max: 60, tone: .tint)
            }
            let painted = try Painted(
                tile.frame(width: 170).frame(height: height).fixedSize(horizontal: false, vertical: height == nil)
                    .environment(\.layoutMode, .phone).environment(\.colorScheme, .light))
            // How many of the points under the name, down to 76, are its ink.
            var dark = 0
            for y in stride(from: 36.0, to: 76, by: 0.5) {
                for x in stride(from: 16.0, to: 90, by: 0.5) where isNear(painted.colour(x, y), NeutralTokens.ink.light, within: 8) {
                    dark += 1
                }
            }
            return dark
        }
        let own = try digits(nil)
        #expect(own > 500)
        for height in [118, 126, 150, 220] as [CGFloat] {
            #expect(abs(try digits(height) - own) <= own / 20, "\(height) high")
        }
    }

    /// The action is 44 round at the least and stands on the surface; a worded
    /// one wraps inside the tile.
    @Test func actions() throws {
        func tile(_ action: TileAction, width: CGFloat = 170) -> some View {
            Tile(color: .slate, title: "Water", action: action, size: .auto).frame(width: width)
                .environment(\.layoutMode, .phone)
        }
        // 14, the name's 20, 8, the button's 44 and 14.
        #expect(try height(tile(TileAction(label: "Add", icon: .plus) {})) == 100)
        let plain = try Painted(tile(TileAction(label: "Add", icon: .plus) {}).environment(\.colorScheme, .light))
        #expect(isNear(plain.colour(16 + 6, 64), NeutralTokens.surface.light, within: 1.5))
        let on = try Painted(tile(TileAction(label: "Done", icon: .check, pressed: true) {}).environment(\.colorScheme, .light))
        #expect(isNear(on.colour(16 + 6, 64), LabelTokens.colors(.slate).solid.light, within: 1.5))

        let worded = TileAction(label: "Track this too: Water", icon: .plus, text: "Track this too, and all that goes with it") {}
        #expect(try height(tile(worded)) > 100)
        #expect(try Measured(tile(worded)).size.width == 170)
        // However many lines it takes, its corner is a capsule's of 44, which the
        // words stay inside of.
        let tall = try Painted(tile(worded).environment(\.colorScheme, .light))
        #expect(isNear(tall.colour(16 + 8, try height(tile(worded)) - 14 - 8), NeutralTokens.surface.light, within: 1.5))
        var busy = worded
        busy.busy = true
        #expect(try height(tile(busy)) == height(tile(worded)), "busy keeps its place")
    }

    /// The block for a figure on its way is as tall as the figure.
    @Test func pendingKeepsItsPlace() throws {
        for size in [TileValueSize.xl, .lg, .md, .sm] {
            let known = Tile(color: .slate, title: "Speed", value: "0", valueSize: size, note: "All time", size: .auto)
            let pending = Tile(color: .slate, title: "Speed", valuePending: true, valueSize: size, note: "All time", size: .auto)
            #expect(try height(known) == height(pending))
        }
    }

    @Test func sessionAndQuote() throws {
        // A line of 16, then rows of 30, 6 apart.
        #expect(try Measured(TileSession(when: "Thursday", rows: ["Squat", "Bench"]).frame(width: 200)).size.height == 88)
        #expect(try Measured(TileSession(when: nil, rows: ["Squat"]).frame(width: 200)).size.height == 30)
        // Three lines of 20 at the most.
        let long = String(repeating: "Mulched with the last of the straw. ", count: 9)
        #expect(try Measured(TileQuote(text: long, when: "Thursday"), in: CGSize(width: 180, height: 900)).size.height == 82)
        #expect(try Measured(TileQuote(text: "Garlic in.", when: nil), in: CGSize(width: 180, height: 900)).size.height == 20)
    }
}
