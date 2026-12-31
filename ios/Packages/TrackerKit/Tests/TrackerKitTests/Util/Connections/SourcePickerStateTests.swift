// SourcePickerState against `ConnectionFields.jsx#SourcePicker` (run by Node
// 22 over a drawing stub) and docs/ios/port/12-screens-trackers.md §10.9.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SourcePickerStateTests {
    typealias Repo = ConnectionFormState.Repo

    static let few = Repo(status: .ready, collections: ["app.bsky.feed.like", "app.bsky.feed.post"])
    static let many = Repo(status: .ready, collections: [
        "org.zed.note", "org.alpha.log", "io.x.ab", "com.example.thing", "app.bsky.graph.follow", "app.bsky.feed.repost",
        "app.bsky.feed.like", "fm.teal.alpha.feed.play", "app.bsky.feed.post",
    ])
    static let firstSix = ["app.bsky.feed.post", "fm.teal.alpha.feed.play", "app.bsky.feed.like", "app.bsky.feed.repost", "app.bsky.graph.follow", "com.example.thing"]

    @Test func nothingChosenYet() {
        let s = SourcePickerState(collection: "")
        let at = s.shown(Self.few, collection: "", tried: false)
        #expect(at.cards.map(\.title) == ["Bluesky posts", "Bluesky likes"])
        #expect(at.cards.map(\.description) == ["Each post you write", "Each post you like"])
        #expect(at.chosen == nil && !at.isMissing && !at.isFolded)
        #expect(at.offersTyped && !at.offersSearch && !at.isLoading)
        #expect(at.note == nil && at.noMatch == nil && at.more == nil && at.typedError == nil)
        // A blocked try says so on the group.
        #expect(s.shown(Self.few, collection: nil, tried: true).isMissing)
        #expect(!s.shown(Self.few, collection: "app.bsky.feed.post", tried: true).isMissing)
    }

    @Test func sixThenAll() {
        var s = SourcePickerState(collection: "")
        var at = s.shown(Self.many, collection: "", tried: false)
        #expect(at.cards.map(\.value) == Self.firstSix)
        #expect(at.offersSearch && at.more == "Show all 9")
        s.showAll()
        at = s.shown(Self.many, collection: "", tried: false)
        #expect(at.cards.count == 9 && at.more == nil && at.offersSearch)
        #expect(at.cards.suffix(3).map(\.value) == ["io.x.ab", "org.alpha.log", "org.zed.note"])
    }

    @Test func aSearchLooksAtAllOfThem() {
        var s = SourcePickerState(collection: "")
        s.query = "org."
        var at = s.shown(Self.many, collection: "", tried: false)
        #expect(at.cards.map(\.value) == ["org.alpha.log", "org.zed.note"] && at.more == nil && at.noMatch == nil)
        s.query = "zzz"
        at = s.shown(Self.many, collection: "", tried: false)
        #expect(at.cards.isEmpty && at.noMatch == "Nothing matches. Type its collection name instead.")
        #expect(at.offersSearch && at.offersTyped)
    }

    @Test func aTapFoldsTheListToIt() {
        var s = SourcePickerState(collection: "")
        s.query = "follow"
        let picked = s.pick(.source("app.bsky.graph.follow"))
        #expect(picked == "app.bsky.graph.follow" && s.query.isEmpty)
        var at = s.shown(Self.many, collection: picked, tried: false)
        #expect(at.isFolded && at.cards.map(\.title) == ["Bluesky follows"])
        #expect(at.chosen == .source("app.bsky.graph.follow"))
        #expect(!at.offersTyped && !at.offersSearch && at.more == nil)
        s.chooseAnother()
        at = s.shown(Self.many, collection: picked, tried: false)
        #expect(!at.isFolded && at.cards.map(\.value) == Self.firstSix && at.offersTyped)
        #expect(at.chosen == .source("app.bsky.graph.follow"))
    }

    @Test func theChosenOneStaysFirstPastTheSixth() {
        var s = SourcePickerState(collection: "org.zed.note")
        s.chooseAnother()
        var at = s.shown(Self.many, collection: "org.zed.note", tried: false)
        #expect(at.cards.map(\.value) == ["org.zed.note"] + Self.firstSix)
        #expect(at.more == "Show all 9")
        // Not while a search hides it.
        s.query = "teal"
        at = s.shown(Self.many, collection: "org.zed.note", tried: false)
        #expect(at.cards.map(\.value) == ["fm.teal.alpha.feed.play"])
    }

    /// An account that holds both of teal.fm's collections: two cards by one
    /// name, the newer first, told apart by their lines.
    @Test func tealFmPlaysInBothCollections() {
        let repo = Repo(status: .ready, collections: ["fm.teal.alpha.feed.play", "app.bsky.feed.post", "fm.teal.feed.play"])
        let at = SourcePickerState(collection: "").shown(repo, collection: "", tried: false)
        #expect(at.cards.map(\.value) == ["app.bsky.feed.post", "fm.teal.feed.play", "fm.teal.alpha.feed.play"])
        #expect(at.cards.map(\.title) == ["Bluesky posts", "teal.fm plays", "teal.fm plays"])
        #expect(at.cards.map(\.description) == ["Each post you write", "Each song you play", "Each song you play, in the older collection"])
    }

    @Test func theChosenOneIsACardBeforeTheListAnswers() {
        let s = SourcePickerState(collection: "com.example.thing")
        let at = s.shown(Repo(), collection: "com.example.thing", tried: false)
        #expect(at.isFolded && at.isLoading && at.note == nil)
        #expect(at.cards.map(\.title) == ["com.example.thing"] && at.chosen == .source("com.example.thing"))
        // One this can't count is a typed name, and says why.
        let own = s.shown(Repo(), collection: "app.ethogram.entry", tried: false)
        #expect(own.chosen == .typed && own.offersTyped)
        #expect(own.typedError == "That's this app's own records, so it would count itself")
    }

    @Test func whyNothingIsListed() {
        let s = SourcePickerState(collection: nil)
        func at(_ status: Repo.Status, _ collections: [String] = []) -> SourcePickerState.Shown {
            s.shown(Repo(status: status, collections: collections), collection: nil, tried: false)
        }
        #expect(at(.loading).isLoading && at(.loading).note == nil)
        #expect(at(.offline).note == "You're offline, so what's in your account can't be listed. Type a collection name, or come back online.")
        #expect(at(.failed).note == "Couldn't list what's in your account. Type a collection name, or try again.")
        #expect(at(.failed).retries && !at(.offline).retries && !at(.ready).retries)
        #expect(at(.ready).note == "Nothing from another app is in your account yet. If you use one, type its collection name.")
        // Only this app's own records is nothing to count.
        #expect(at(.ready, ["app.ethogram.entry", "app.bsky.actor.profile"]).note == at(.ready).note)
        #expect(at(.offline, ["app.bsky.feed.post"]).note == nil)
    }

    @Test func aTypedName() {
        var s = SourcePickerState(collection: "")
        let nothing = s.pick(.typed)
        #expect(nothing == nil && s.isTyping)
        #expect(s.typed(" com.new.app ") == "com.new.app")
        var at = s.shown(Self.few, collection: "", tried: false)
        #expect(at.chosen == .typed && at.typedError == nil && !at.isMissing && !at.isFolded)
        // Left empty, or a blocked try, says so.
        #expect(s.shown(Self.few, collection: "", tried: true).typedError == "Type the collection name")
        s.leftField()
        #expect(s.shown(Self.few, collection: "", tried: false).typedError == "Type the collection name")
        #expect(s.shown(Self.few, collection: "nope", tried: false).typedError == "Write it like app.bsky.feed.post")
        #expect(s.shown(Self.few, collection: "app.bsky.actor.profile", tried: false).typedError == "There's one of those per account, so there's nothing to count")
        at = s.shown(Self.few, collection: "com.new.app", tried: false)
        #expect(at.chosen == .typed && at.typedError == nil && at.cards.count == 2)
        // Picking a card leaves the field.
        let picked = s.pick(.source("app.bsky.feed.like"))
        #expect(picked == "app.bsky.feed.like" && !s.isTyping)
        #expect(s.shown(Self.few, collection: picked, tried: false).isFolded)
    }
}
