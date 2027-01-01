// ConnectionWords against `ConnectionFields.jsx` and `ConnectionSection.jsx`
// (run by Node 22 over a drawing stub) and
// docs/ios/port/12-screens-trackers.md §10.9.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ConnectionWordsTests {
    typealias F = FormsFixture
    typealias W = ConnectionWords

    static let dates = Dates(cal: F.cal, words: DateWords(locale: F.locale, cal: F.cal))
    static let posts = ConnectionForm.sourceOf("app.bsky.feed.post")
    static let plays = ConnectionForm.sourceOf("fm.teal.alpha.feed.play")
    static let other = ConnectionForm.sourceOf("com.example.thing")

    static func facts(past: Int) -> PreviewFacts {
        PreviewFacts(records: 20, days: 14, total: 20, past: past, last7: [], dates: [], firstDate: "2026-09-01")
    }

    static func number(_ value: String) -> TrackerRef { F.tracker(.number, "n", value) }

    static func at(_ t: TrackerRef, _ entries: [EntryRef]? = [], count: Int = 0) -> ConnectionStanding {
        ConnectionStanding(t, entries: entries, entryCount: count, now: F.nowM, cal: F.cal)
    }

    static let counted = #"{"name":"Posts","inputMethod":"counter","scale":0,"connection":{"collection":"app.bsky.feed.post","metric":"count","connectedAt":"2026-09-18T09:00:00.000Z"}}"#

    @Test func theFieldItReads() {
        #expect(W.fieldExample(.sum, Self.plays) == "duration")
        #expect(W.fieldExample(.distinct, Self.plays) == "artists.artistName")
        // The collection teal.fm writes now reads the same.
        let newer = ConnectionForm.sourceOf("fm.teal.feed.play")
        #expect(W.fieldExample(.sum, newer) == "duration" && W.fieldExample(.distinct, newer) == "artists.artistName")
        #expect(W.usualDate(newer) == "playedTime")
        #expect(W.fieldExample(.distinct, Self.posts) == "langs")
        #expect(W.fieldError(" ", tried: true) == "Choose the field it reads")
        #expect(W.fieldError(nil, tried: false) == nil && W.fieldError("langs", tried: true) == nil)
    }

    @Test func suggestedFields() {
        #expect(W.suggesting(Self.posts) == "Reading a few posts")
        #expect(W.suggestFailed(Self.plays) == "Couldn't read your plays. Try again.")
        #expect(W.fields(Self.posts) == "Fields in your posts")
        #expect(W.noFields(.sum, Self.posts) == "No number fields in these posts.")
        #expect(W.noFields(.distinct, Self.posts) == "No fields to count in these posts.")
        #expect(W.dates(Self.other) == "Dates in your records")
        #expect(W.noDates(Self.other) == "No dates in these records.")
    }

    @Test func theConditions() {
        #expect(W.onlyWhen(Self.posts) == "Count a post only when")
        #expect(W.condition(0) == "Condition 1" && W.removeCondition(1) == "Remove condition 2")
        #expect(W.conditionsNote(0, Self.plays) == "No conditions: every play counts.")
        #expect(W.conditionsNote(1, Self.plays) == nil)
        #expect(W.conditionsNote(2, Self.plays) == "Every condition has to match.")
        // What a half-filled one lacks, under the field that lacks it.
        let noField = ConditionRow(id: "a", path: " ", op: .eq, equals: "x"), noValue = ConditionRow(id: "b", path: "text", op: .contains, equals: "")
        #expect(W.conditionErrors(noField, tried: true) == .init(field: "Name the field this checks"))
        #expect(W.conditionErrors(noValue, tried: true) == .init(value: "Give it a value to match"))
        #expect(W.conditionErrors(noValue, tried: false) == .init())
        #expect(W.conditionErrors(ConditionRow(id: "c", path: "embed", op: .exists, equals: ""), tried: true) == .init())
    }

    @Test func conditionsOpenByThemselves() {
        var d = ConnectionDraft(collection: "app.bsky.feed.post", metric: .count)
        #expect(!W.opensRefined(d) && !W.mustRefine(d, tried: true))
        d.dateField = "createdAt"
        #expect(!W.opensRefined(d))
        d.dateField = "indexedAt"
        #expect(W.opensRefined(d))
        d.dateField = nil
        d.filters = [ConditionRow(id: "a", path: "", op: .eq, equals: "x")]
        #expect(!W.opensRefined(d) && W.mustRefine(d, tried: true) && !W.mustRefine(d, tried: false))
        d.filters[0].path = "text"
        #expect(W.opensRefined(d) && !W.mustRefine(d, tried: true))
    }

    @Test func theDateItCountsOn() {
        #expect(W.usualDate(Self.posts) == "createdAt" && W.usualDate(Self.plays) == "playedTime")
        #expect(W.dateHint(Self.posts) == "The field that puts each post on a day. Left blank, it's createdAt.")
        #expect(W.dateHint(Self.other) == "The field that puts each record on a day. Left blank, it's createdAt.")
    }

    @Test func thePreview() {
        #expect(W.previewOffline == "The preview needs a connection. It counts once you're back online.")
        #expect(W.previewFailed(Self.posts) == "Couldn't read your posts.")
        #expect(W.previewReading(Self.posts) == "Reading your posts")
    }

    @Test func bringingInThePastWhenConnecting() {
        let new = W.bringInPast(Self.facts(past: 12), isOn: true, online: true)
        #expect(new == .init(label: "Bring in past history", detail: "Adds the 12 days before today too. Without it, it counts from today on.", isOn: true, isEnabled: true))
        #expect(W.bringInPast(Self.facts(past: 1), isOn: false, online: true).detail == "Adds the one day before today too. Without it, it counts from today on.")
        // The preview hasn't read it, or found none.
        #expect(W.bringInPast(nil, isOn: false, online: true).detail == "Adds the days before today too. Without it, it counts from today on.")
        #expect(W.bringInPast(Self.facts(past: 0), isOn: false, counted: true, online: true).detail
            == "Counts the days before today too. Without it, the days it counted keep their count.")
        // Offline it is off, whatever was picked.
        #expect(W.bringInPast(Self.facts(past: 12), isOn: true, online: false)
            == .init(label: "Bring in past history", detail: "Bringing in past history needs a connection. You can do it later from its settings.", isOn: false, isEnabled: false))
    }

    @Test func bringingInThePastOfOneConnected() {
        func offer(_ since: String?, _ brought: String?, changed: Bool, past: Int = 12) -> W.PastOffer? {
            W.bringInPast(Self.facts(past: past), connectedAt: since, backfilledAt: brought, changed: changed, isOn: false, online: true, dates: Self.dates)
        }
        let since = "2026-09-12T09:00:00.000Z"
        #expect(offer(since, nil, changed: false)?.detail == "Adds the 12 days before it was connected on Sep 12.")
        #expect(offer(nil, nil, changed: true)?.detail == "Adds the 12 days before it was connected.")
        // Brought in already: again only when it counts another way.
        #expect(offer(since, "2026-09-14T09:00:00.000Z", changed: false) == nil)
        #expect(offer(since, "2026-09-14T09:00:00.000Z", changed: true)
            == .init(label: "Bring in past history again", detail: "Counts the 12 days before Sep 12 again, the new way.", isOn: false, isEnabled: true))
        #expect(offer(nil, "2026-09-14T09:00:00.000Z", changed: true, past: 1)?.detail == "Counts the one day before it was connected again, the new way.")
    }

    @Test func thePastInATrackersSettings() {
        let at = Self.at(Self.number(Self.counted))
        var s = ConnectionEditorState(uri: "at://did:plc:me/app.ethogram.number/n")
        s.begin(at)
        #expect(W.bringInPast(at, s, Self.facts(past: 3), online: true, dates: Self.dates)?.detail == "Adds the 3 days before it was connected on Sep 18.")
        // Another source starts over.
        s.pickSource("app.bsky.feed.like")
        #expect(W.bringInPast(at, s, Self.facts(past: 3), online: true, dates: Self.dates)?.detail == "Adds the 3 days before today too. Without it, it counts from today on.")
    }

    @Test func oneNotConnected() {
        let amount = Self.at(Self.number(#"{"name":"Run","inputMethod":"value"}"#))
        #expect(W.standing(amount) == "Not connected" && W.connect(amount) == "Connect it")
        let rating = Self.at(Self.number(#"{"name":"Mood","inputMethod":"rating"}"#))
        #expect(W.standing(rating) == "Not for a rating" && W.connect(rating) == nil)
        let logged = Self.at(Self.number(#"{"name":"Run","inputMethod":"value"}"#), [F.entry("e", StoreVectors.object(#"{"date":"2026-09-17","value":3}"#))])
        #expect(W.standing(logged) == "Only before you log" && W.connect(logged) == nil)
        let was = Self.at(Self.number(#"{"name":"Posts","inputMethod":"value"}"#), [F.entry("e", StoreVectors.object(#"{"date":"2026-09-17","value":3,"auto":true}"#))])
        #expect(W.standing(was) == "Disconnected" && W.connect(was) == "Connect it again")
    }

    @Test func oneConnected() {
        #expect(W.connected(online: true) == "It logs itself, so there’s nothing to log by hand. It catches up each time you open the app.")
        #expect(W.connected(online: false).hasSuffix("the app. Bringing in past history needs a connection, and you're offline."))
        let ask = W.confirmDisconnect("Posts")
        #expect(ask.title == "Disconnect Posts?" && ask.detail == "What it has counted stays. From now on you log it by hand.")
        #expect(ask.keep == "Keep it connected" && ask.go == "Disconnect")
        let at = Self.at(Self.number(Self.counted)), amount = Self.at(Self.number(#"{"name":"Run"}"#))
        #expect(W.save(at) == "Save the connection" && W.saving(at) == "Saving")
        #expect(W.save(amount) == "Connect it" && W.saving(amount) == "Connecting")
    }

    @Test func theNotesUnderTheForm() {
        let t = Self.number(#"{"name":"Run","inputMethod":"value","goal":{"type":"reach","targetValue":5}}"#), at = Self.at(t)
        var s = ConnectionEditorState(uri: t.uri)
        s.begin(at)
        func notes(_ at: ConnectionStanding, _ checkins: [CheckinDef] = []) -> [String] {
            W.notes(at, s, checkins: checkins, device: nil, cal: F.cal, locale: F.locale)
        }
        func checkin(_ id: String, _ name: String, paused: Bool = false) -> CheckinDef {
            CheckinDef(raw: ["id": .string(id), "name": .string(name), "trackers": .array([.string(t.uri)]), "paused": .bool(paused)])
        }
        #expect(notes(at) == ["Its goal stays and measures what it counts from now on."])
        #expect(notes(at, [checkin("a", "Morning"), checkin("b", "Evening"), checkin("c", "Noon", paused: true)])
            == ["The Morning and Evening check-ins stop asking for it.", "Its goal stays and measures what it counts from now on."])
        // One connected says what a change counts again.
        let on = Self.at(Self.number(Self.counted))
        s = ConnectionEditorState(uri: t.uri)
        s.begin(on)
        #expect(notes(on).isEmpty)
        s.edit(ConnectionDraft(collection: "app.bsky.feed.post", metric: .distinct, field: "langs"))
        #expect(notes(on) == ["Saving counts the days since Sep 18 again, the new way."])
        s.pickSource("app.bsky.feed.like")
        #expect(notes(on).isEmpty)
    }

    @Test func howPrecise() {
        let new = Self.at(Self.number(#"{"name":"Run","inputMethod":"value","scale":1}"#))
        var s = ConnectionEditorState(uri: "at://did:plc:me/app.ethogram.number/n")
        s.begin(new)
        s.pickSource("fm.teal.alpha.feed.play")
        #expect(!W.asksPrecision(new, s) && W.precisionLock(new, dates: Self.dates) == nil)
        s.pickMetric(.sum)
        #expect(W.asksPrecision(new, s))
        // Days it counted before fix it, so it is said even for a count.
        let was = Self.at(Self.number(#"{"name":"Run","inputMethod":"value","scale":1}"#), [F.entry("e", StoreVectors.object(#"{"date":"2026-07-01","value":3,"auto":true}"#))])
        s = ConnectionEditorState(uri: "at://did:plc:me/app.ethogram.number/n")
        s.begin(was)
        s.pickSource("app.bsky.feed.post")
        #expect(was.scaleFixed && W.asksPrecision(was, s))
        #expect(W.precisionLock(was, dates: Self.dates) == "fixed by the days it counted")
    }
}
