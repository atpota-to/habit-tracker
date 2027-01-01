// The landing under its board (docs/ios/port/11-screens-home-checkin.md
// §10.1b): `LandingFeatures`, `LandingNote` and `DataLevel` against the web's
// own words, as `landing-features.json` holds them
// (ios/Tools/export-trackerkit-data.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LandingFeaturesTests {
    private static let fixture: JSONObject = (try? TrackerJSON.decode(Fixtures.data("landing-features.json")).objectValue) ?? [:]
    private static func rows(_ value: JSONValue?) -> [JSONObject] { (value?.arrayValue ?? []).compactMap(\.objectValue) }

    @Test func theHeadlinesSecondLine() {
        #expect(Self.fixture["heroLines"]?.arrayValue?.compactMap(\.stringValue) == LandingFeatures.heroLines)
        #expect(Self.fixture["title"]?.stringValue == LandingFeatures.title)
    }

    @Test func theCards() {
        let cards = Self.rows(Self.fixture["cards"])
        #expect(cards.count == 3 && LandingFeatures.cards.count == 3)
        for (web, card) in zip(cards, LandingFeatures.cards) {
            #expect(web["id"]?.stringValue == card.id && web["title"]?.stringValue == card.title && web["tag"]?.stringValue == card.tag)
            #expect(web["text"]?.stringValue == card.text && web["sample"]?.stringValue == card.sample)
            let rows = Self.rows(web["rows"])
            #expect(rows.count == card.rows.count)
            for (web, row) in zip(rows, card.rows) {
                #expect(web["id"]?.stringValue == row.id && web["name"]?.stringValue == row.name)
                #expect(web["reading"]?.stringValue == row.reading && web["from"]?.stringValue == row.from, "\(row.name)")
                switch row.mark {
                case .tracker(let emoji, let color):
                    #expect(web["emoji"]?.stringValue == emoji && web["color"]?.stringValue == color.rawValue, "\(row.name)")
                case .face(let initials):
                    #expect(web["avatar"]?.stringValue == row.name && web["initials"]?.stringValue == initials, "\(row.name)")
                }
            }
        }
    }

    private func same<ID>(_ web: [JSONObject], _ words: [LandingWord<ID>], _ id: (ID) -> String) {
        #expect(web.count == words.count)
        for (web, word) in zip(web, words) {
            #expect(web["id"]?.stringValue == id(word.id) && web["word"]?.stringValue == word.word)
            #expect(web["text"]?.stringValue == word.text && web["more"]?.stringValue == word.more, "\(word.word)")
        }
    }

    @Test func theShorterItems() {
        same(Self.rows(Self.fixture["notes"]), LandingNote.words, \.rawValue)
        #expect(LandingNote.words.map(\.id) == LandingNote.allCases)
    }

    @Test func howYourDataWorks() {
        same(Self.rows(Self.fixture["data"]), DataLevel.words, \.rawValue)
        #expect(DataLevel.words.map(\.id) == DataLevel.allCases)
    }
}
