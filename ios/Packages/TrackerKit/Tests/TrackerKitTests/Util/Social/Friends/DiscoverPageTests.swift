// 13-screens-social-you.md §2.10: what Discover says with nothing to show, and
// the words on its tiles. They were taken by running Discover.jsx on Node.

import Foundation
import Testing
@testable import TrackerKit

struct DiscoverPageTests {
    private func empty(_ status: DiscoverModel.Status = .ready, searching: Bool = false, narrowed: Bool = false, live: Bool = true) -> DiscoverPage.Empty? {
        if case .empty(let empty) = DiscoverPage.body(status, isSearching: searching, count: 0, isNarrowed: narrowed, live: live) { empty } else { nil }
    }

    /// No answer yet is said to be coming online, never nothing to discover.
    @Test func whyThereAreNoTiles() {
        #expect(empty(.dark) == .init(
            icon: .globe, title: "Discover is coming online",
            message: "Public trackers other people made will show here once the social feed is switched on, each one ready to track too."))
        #expect(empty(.offline) == .init(icon: .offline, title: "You’re offline", message: "Discover loads when you’re back online.", announced: true))
        #expect(empty(.failed) == .init(icon: .alert, title: "Couldn’t load Discover",
                                        message: "The list didn’t come back. It may be a moment’s hiccup.", announced: true, triesAgain: true))
        #expect(empty(narrowed: true) == .init(icon: .search, title: "No trackers match", message: "Try another name, or any kind.", announced: true))
        #expect(empty() == .init(icon: .globe, title: "Nothing to discover yet", message: "When people make public trackers, they show here."))
        #expect(empty(live: false) == .init(icon: .globe, title: "Nothing to show yet", message: "Discover may still be coming online."))
    }

    @Test func theTilesHoldWhileItAsksAgain() {
        func body(_ status: DiscoverModel.Status, _ count: Int, searching: Bool = false) -> DiscoverPage.Body {
            DiscoverPage.body(status, isSearching: searching, count: count, isNarrowed: false, live: true)
        }
        #expect(body(.loading, 0) == .loading && body(.ready, 0, searching: true) == .loading)
        #expect(body(.loading, 3) == .tiles && body(.ready, 3, searching: true) == .tiles && body(.ready, 3) == .tiles)
        // An answer that never came isn't covered by an old list.
        #expect(body(.failed, 3) != .tiles && body(.offline, 3) != .tiles && body(.dark, 3) != .tiles)
        #expect(!DiscoverPage.showsTools(.dark) && [.offline, .loading, .ready, .failed].allSatisfy(DiscoverPage.showsTools))
    }

    @Test func aTilesWords() {
        let viewer = UnitsViewer(system: .metric, did: "did:plc:me"), us = Locale(identifier: "en_US")
        func words(_ record: JSONObject, _ handle: String? = "jonas.test", description: String? = nil) -> DiscoverPage.Words {
            DiscoverPage.words(DiscoveryRow(uri: "at://a/b/c", did: "a", handle: handle, kind: "number", description: description, record: record),
                               locale: us, viewer: viewer)
        }
        let run = words(["name": "Run", "inputMethod": "toggle", "description": "  Easy miles "])
        #expect(run == .init(tracks: "Yes or no", phrases: ["Yes or no"], description: "Easy miles", owner: "@jonas.test"))
        #expect(run.spoken == "Yes or no, Easy miles, @jonas.test")
        #expect(words(["inputMethod": "toggle", "description": ""], "", description: "The row’s")
            == .init(tracks: "Yes or no", phrases: ["Yes or no"], description: "The row’s"))
    }

    @Test func eachNameSaysWhoseItIs() {
        let rows = ["jonas.test", "jonas.test", "mira.test", nil].enumerated().map { at, handle in
            DiscoveryRow(uri: "at://did:plc:u\(at)/app.ethogram.number/t", did: "did:plc:u\(at)", handle: handle, kind: "number", record: ["name": "Run"])
        }
        #expect(DiscoverPage.names(rows) == ["Run by @jonas.test", "Run by @jonas.test (2)", "Run by @mira.test", "Run"])
        #expect(DiscoverPage.menuLabel("Run by @mira.test") == "More: report Run by @mira.test")
        #expect(DiscoverPage.reportTarget(rows[2], title: "Run") == ReportTarget(
            type: "tracker", did: "did:plc:u2", uri: rows[2].uri, collection: "app.ethogram.number", handle: "mira.test", label: "Run"))
        #expect([DiscoverySort.popular, .recent].map(DiscoverPage.sortLabel) == ["Most saved", "Newest"])
    }
}
