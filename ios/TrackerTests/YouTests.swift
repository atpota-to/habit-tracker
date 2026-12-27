// You, Achievements and Edit profile (docs/ios/port/13-screens-social-you.md
// §10, §13, §15): the badges' look, the supporter badge, and how You's cards
// and columns are laid out.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor @Suite struct YouTests {
    // MARK: Badges

    /// An icon the app can't draw would show as a star, as a badge it doesn't
    /// know does.
    @Test func everyBadgeHasItsIcon() {
        let ids = YouSettings.badgeGallery([], equipped: "").locked.map(\.id)
        #expect(ids.count == 13)
        for id in ids {
            #expect(ConceptIcon(rawValue: YouSettings.badgeLook(id).icon) != nil, "\(id)")
        }
    }

    @Test(arguments: BadgeSize.allCases)
    func aBadgeIsItsCircle(_ size: BadgeSize) throws {
        let measured = try Measured(BadgeIcon("onFire", size: size)).size
        #expect(measured == CGSize(width: size.diameter, height: size.diameter))
    }

    /// The label's tint once earned, the avatar's grey until then.
    @Test(arguments: [ColorScheme.light, .dark])
    func aBadgeToEarnIsGrey(_ scheme: ColorScheme) throws {
        let theme: ThemedColor.Theme = scheme == .dark ? .dark : .light
        func fill(_ locked: Bool) throws -> RGBA {
            // Under the icon, inside the circle's foot.
            try Painted(BadgeIcon("onFire", size: .large, locked: locked).environment(\.colorScheme, scheme)).colour(22, 41)
        }
        #expect(isNear(try fill(false), LabelTokens.colors(.brick).tint[theme], within: 1))
        #expect(isNear(try fill(true), NeutralTokens.avatar[theme], within: 1))
    }

    /// Three at the most, each 8 over the one before.
    @Test func theStackHoldsThree() throws {
        let ids = ["onFire", "firstSteps", "centurion", "collector"]
        #expect(try Measured(BadgeStack(ids: ids)).size == CGSize(width: 34 + 26 + 26, height: 34))
        #expect(try Measured(BadgeStack(ids: ["onFire"])).size.width == 34)
    }

    // MARK: The supporter badge

    @Test func theSupporterBadge() throws {
        #expect(try Measured(SupporterBadge()).size.height == 28)
        #expect(try Measured(SupporterBadge(size: .xs)).size.height == 22)
        #expect(SupporterBadge.joined("Mira Okafor") == "Mira Okafor · Supporter")
        #expect(SupporterBadge.joined("Sam Lee", isSupporter: false) == "Sam Lee")
    }

    // MARK: You's cards

    /// Sunken on a page, the surface on iPad's canvas, and as tall either way.
    @Test func theLevelCardsTones() throws {
        func card(_ tone: LevelCardTone) -> some View {
            LevelCard(level: 7, title: "Sapling", xpToNext: 240, progress: 0.6, tone: tone).frame(width: 340)
        }
        #expect(try Measured(card(.sunken)).size.height == Measured(card(.surface)).size.height)
        #expect(isNear(try Painted(card(.sunken)).colour(170, 6), NeutralTokens.sunken.light, within: 1))
        #expect(isNear(try Painted(card(.surface)).colour(170, 6), NeutralTokens.surface.light, within: 1))
    }

    /// The badges row is 60 tall, and fills a taller card's height beside it.
    @Test func theBadgesRowIsTall() throws {
        let row = ListRow(title: "12 badges", target: .perform {}, size: .lg, variant: .card) { BadgeStack(ids: ["onFire"]) }
        #expect(try Measured(row.fixedSize(horizontal: false, vertical: true), in: CGSize(width: 340, height: 500)).size.height == 60)
        #expect(try Measured(row, in: CGSize(width: 340, height: 120)).size.height == 120)
    }

    /// A badge stands in a card's title line and makes the card no taller than
    /// its own circle does.
    @Test func aCardHoldsABadge() throws {
        func card(_ picture: AnyView?) -> some View {
            ChoiceCard(title: "On fire", description: "A 7 day streak", picture: picture, isOn: false) {}
        }
        let room = CGSize(width: 340, height: 500)
        let plain = try Measured(card(nil), in: room).size.height
        let badged = try Measured(card(AnyView(BadgeIcon("onFire", size: .small))), in: room).size.height
        #expect(badged >= plain && badged <= plain + 4)
    }

    @Test func aCountIsATarget() throws {
        #expect(try Measured(CountLink(CountWords(figure: "12", noun: "followers"), opens: .leaderboard)).size.height == Size.target)
    }

    // MARK: You's columns

    /// The rail stands beside Settings from 560, a gap and its own 340 on.
    @Test(arguments: [(931, false), (932, true), (1120, true)] as [(CGFloat, Bool)])
    func theRailNeedsItsRoom(_ width: CGFloat, _ beside: Bool) {
        #expect(YouColumns(isPhone: false).fits(width) == beside)
        #expect(!YouColumns(isPhone: true).fits(width))
    }

    private func height(_ height: CGFloat) -> some View { Color.black.frame(height: height) }

    @Test func theColumnsHeights() throws {
        func columns(phone: Bool, _ width: CGFloat) throws -> CGFloat {
            try Measured(YouColumns(isPhone: phone) { height(200); height(500) }, in: CGSize(width: width, height: 2000)).size.height
        }
        #expect(try columns(phone: true, 358) == 200 + 20 + 500)
        #expect(try columns(phone: false, 740) == 200 + 24 + 500)
        #expect(try columns(phone: false, 1120) == 500)
    }

    /// One over the other 10 apart on a phone and in the rail, 16 apart on a
    /// narrow iPad page, and side by side from 616.
    @Test func theCardsHeights() throws {
        func cards(phone: Bool, _ width: CGFloat) throws -> CGFloat {
            try Measured(YouCards(isPhone: phone) { height(110); height(60) }, in: CGSize(width: width, height: 2000)).size.height
        }
        #expect(try cards(phone: true, 358) == 180)
        #expect(try cards(phone: false, 340) == 180)
        #expect(try cards(phone: false, 615) == 186)
        #expect(try cards(phone: false, 616) == 110)
    }
}
