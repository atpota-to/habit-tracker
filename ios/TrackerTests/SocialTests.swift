// Friends and You (docs/ios/port/10-design-system.md §9.10): when a feed card
// has a row of actions and a rule over its thread, the standings' rows and
// bars, and the level's.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor @Suite struct SocialTests {
    private let phone = CGSize(width: 362, height: 2000)

    // MARK: The feed

    private func card(
        likes: FeedLikes? = nil, replies: FeedReplies? = nil, layout: LayoutMode = .phone,
        @ViewBuilder thread: () -> some View = { EmptyView() }
    ) -> some View {
        FeedCard(
            name: "Sam Lee", meta: "Evening check-in · 19:15",
            items: [FeedCardItem(id: "w", text: "Water 6 of 8", color: .slate)], likes: likes, replies: replies, layout: layout,
            badge: { EmptyView() }, thread: thread)
    }

    private func height(_ card: some View) throws -> CGFloat { try Measured(card, in: phone).size.height }

    /// 14, the person's 44, 10, the chips' 32 and 14; actions add a gap and 44
    /// and take the foot down to 4.
    @Test func aCardWithNothingToDoHasNoRowForIt() throws {
        #expect(try height(card()) == 114)
        #expect(try height(card(likes: FeedLikes(count: 0, pressed: false) {})) == 114 + 10 + 44 - 10)
        #expect(try height(card(replies: FeedReplies(count: nil) {})) == 158, "a count not known still opens")
        // A figure nobody knows yet is no row of nothing.
        #expect(try height(card(likes: .figure(count: nil), replies: .figure(count: nil))) == 114)
        #expect(try height(card(likes: .figure(count: 0))) == 158)
    }

    /// Reading keeps the card's shape: a figure takes the button's room.
    @Test func aFigureIsAsWideAsItsButton() throws {
        let button = FeedReplies(count: 12) {}
        let figure = FeedReplies.figure(count: 12)
        #expect(try height(card(replies: button)) == height(card(replies: figure)))
        let drawn = { (replies: FeedReplies) in
            try Painted(self.card(replies: replies).frame(width: 362).environment(\.colorScheme, .light), scale: 2)
        }
        let (a, b) = (try drawn(button), try drawn(figure))
        #expect(a.width == b.width && a.height == b.height)
        // The bubble's own stroke, at the same place.
        #expect(stride(from: 14.0, to: 44, by: 0.5).allSatisfy { isNear(a.colour($0, 132), b.colour($0, 132), within: 2) })
    }

    /// A thread that draws nothing draws no rule either.
    @Test func anEmptyThreadTakesNoRoom() throws {
        #expect(try height(card { FeedRepliesView(readOnly: []) }) == 114)
        let one = card { FeedRepliesView(readOnly: [FeedReply(id: "r", name: "Mira", text: "How is the book?")]) }
        #expect(try height(one) == 114 + 10 + 12 + 32 + 4)
    }

    @Test func aCardOnIPadIsRoomier() throws {
        #expect(try height(card(layout: .desktop)) == 18 + 44 + 12 + 32 + 16)
    }

    // MARK: Standings

    private let rows: [Standings.Row] = [
        .init(id: "a", rank: 1, name: "Jonas Berg", value: "58.3", fraction: 1),
        .init(id: "b", rank: 2, name: "Alex Rivera", value: "29.1", fraction: 0.5, isYou: true),
    ]

    @Test func standingRows() throws {
        func height(compact: Bool, linked: Bool = false) throws -> CGFloat {
            let rows = rows.map { row in
                var row = row
                if linked { row.target = .perform {} }
                return row
            }
            return try Measured(Standings(rows: rows, color: .brick, compact: compact), in: phone).size.height
        }
        #expect(try height(compact: false) == 112)
        #expect(try height(compact: true) == 82)
        #expect(try height(compact: true, linked: true) == 90, "44 each to press")
    }

    /// Your row is on the tint, and its bar is the solid on the surface.
    @Test(arguments: [ColorScheme.light, .dark])
    func yourRowStandsOut(_ scheme: ColorScheme) throws {
        let theme: ThemedColor.Theme = scheme == .dark ? .dark : .light
        let painted = try Painted(
            Standings(rows: rows, color: .brick).frame(width: 362).environment(\.colorScheme, scheme), scale: 2)
        #expect(painted.colour(181, 3).a == 0)
        #expect(isNear(painted.colour(181, 59), LabelTokens.colors(.brick).tint[theme], within: 1))
    }

    /// A figure that couldn't be read is a rank and a name, with no track.
    @Test func noFigureNoBar() throws {
        func track(_ fraction: Double?) throws -> Double {
            let row = Standings.Row(id: "a", rank: 1, name: "Jonas", value: fraction == nil ? "" : "1", fraction: fraction)
            let painted = try Painted(Standings(rows: [row], color: .brick).frame(width: 362).environment(\.colorScheme, .light), scale: 2)
            return (0..<112).map { painted.colour(200, Double($0) / 2).a }.max() ?? 0
        }
        #expect(try track(0) > 0)
        #expect(try track(nil) == 0)
    }

    /// The bars stop where the fraction says, and never past the track.
    @Test func barsAreAFraction() throws {
        func painted(_ fraction: Double) throws -> Painted {
            try Painted(
                Standings(rows: [.init(id: "a", rank: 1, name: "Jonas", value: "1", fraction: fraction)], color: .brick)
                    .frame(width: 362).environment(\.colorScheme, .light), scale: 2)
        }
        let (mid, track) = (LabelTokens.colors(.brick).mid.light, NeutralTokens.sunken.light)
        // The track runs from 78 to 280: past the rank and the face, before the value.
        let y = 56 / 2 + 20 / 2 + 5 / 2.0
        #expect(isNear(try painted(0.5).colour(120, y), mid, within: 1.5))
        #expect(isNear(try painted(0.5).colour(240, y), track, within: 1.5))
        #expect(isNear(try painted(7).colour(270, y), mid, within: 1.5))
        #expect(isNear(try painted(-1).colour(90, y), track, within: 1.5))
    }

    // MARK: The level

    /// The one that opens something is the same height, and as wide as it is
    /// given.
    @Test func levelCards() throws {
        func card(_ target: ActionTarget?) -> some View {
            LevelCard(level: 9, title: "Committed", xpToNext: 340, progress: 0.62, note: "23 days checked in", target: target)
        }
        let (still, opens) = (try Measured(card(nil), in: phone).size, try Measured(card(.perform {}), in: phone).size)
        #expect(still == opens)
        #expect(still.width == 362)
        // What is left goes under the level where both don't fit.
        #expect(try Measured(card(nil), in: CGSize(width: 220, height: 900)).size.height > still.height)
    }
}
