import Foundation
import Testing
@testable import TrackerKit

/// `ConnectionForm` against utils/connectionForm.js: the connectionForm rows
/// of 05 §5.15 (check-connection.mjs; `NOW = new Date(2026, 9, 18, 20, 20)`,
/// London), then every row of `js-readers-connectionform.json` and
/// `js-readers-connectionform-preview.json`. The rows of check-connection
/// that test connection.js (`usualDateField`, `cleanConnection`,
/// `deriveEntries`, `unitFor`, `countsRecords`) are ConnectionTests'; those
/// of trackerForm.js#createBlocker are TrackerFormTests'.
@Suite struct ConnectionFormTests {
    typealias C = ConnectionForm
    static let cal = JSReadersFixture.london
    static let locale = JSReadersFixture.locale
    static let now = cal.make(2026, 9, 18, 20, 20)

    static func draft(_ collection: String? = nil, _ metric: String? = nil, field: String? = nil, dateField: String? = nil,
                      filters: [ConditionRow] = [], connectedAt: String? = nil, backfilledAt: String? = nil) -> ConnectionDraft {
        ConnectionDraft(collection: collection, metric: metric, field: field, dateField: dateField, filters: filters,
                        connectedAt: connectedAt, backfilledAt: backfilledAt)
    }

    static let posts = draft("app.bsky.feed.post", "count")
    static let plays = draft("fm.teal.alpha.feed.play", "count")
    /// A fresh id each call, as the JS's are.
    static func ids() -> () -> String {
        var n = 0
        return { n += 1; return "n\(n)" }
    }

    // MARK: §5.15 Sources

    @Test func sources() {
        let repo = ["to.atpota.tracker.number", "to.atpota.tracker.entry", "app.bsky.actor.profile", "xyz.statusphere.status",
                    "app.bsky.feed.like", "app.bsky.feed.post", "fm.teal.alpha.feed.play", "chat.bsky.actor.declaration",
                    "app.bsky.graph.follow", "app.bsky.feed.post", "not-an-nsid"]
        let choices = C.sourceChoices(repo)
        #expect(choices.map(\.value)
            == ["app.bsky.feed.post", "fm.teal.alpha.feed.play", "app.bsky.feed.like", "app.bsky.graph.follow", "xyz.statusphere.status"])
        #expect(choices[0] == SourceChoice(value: "app.bsky.feed.post", title: "Bluesky posts", description: "Each post you write", known: true))
        #expect(choices[1].title == "teal.fm plays")
        #expect(choices[4] == SourceChoice(value: "xyz.statusphere.status", title: "xyz.statusphere.status",
                                           description: "From statusphere.xyz", known: false))
        #expect(C.isHiddenSource("to.atpota.tracker.entry") && C.isHiddenSource("to.atpota.tracker") && C.isHiddenSource("app.bsky.actor.profile"))
        #expect(!C.isHiddenSource("app.bsky.feed.post"))
        #expect(C.sourceChoices(repo, query: "teal").map(\.value) == ["fm.teal.alpha.feed.play"])
        #expect(C.sourceChoices(repo, query: "statusphere").map(\.value) == ["xyz.statusphere.status"])
        #expect(C.sourceChoices(repo, query: "like").map(\.value) == ["app.bsky.feed.like"])
        #expect(C.sourceChoices([]).isEmpty && C.sourceChoices(nil).isEmpty)
        #expect(C.authorityOf("fm.teal.alpha.feed.play") == "feed.alpha.teal.fm" && C.authorityOf("a.b") == "")
        let postSource = C.sourceOf("app.bsky.feed.post")
        #expect(C.recordsWords(1, postSource, locale: Self.locale) == "1 post")
        #expect(C.recordsWords(1200, postSource, locale: Self.locale) == "1,200 posts")
        #expect(C.recordsWords(2, C.sourceOf("xyz.statusphere.status"), locale: Self.locale) == "2 records")
    }

    @Test func typingACollectionName() {
        #expect(C.typedError("") == "" && C.typedError("  ") == "")
        #expect(C.typedError("posts") == "Write it like app.bsky.feed.post")
        #expect(C.typedError("app.bsky") != "")
        #expect(C.typedError(" xyz.statusphere.status ") == "")
        #expect(C.typedError("to.atpota.tracker.entry").contains("this app's own records"))
        #expect(C.typedError("app.bsky.actor.profile").contains("one of those per account"))
        #expect(C.connectionBlocker(Self.draft("to.atpota.tracker.entry", "count")) == "Pick records from another app")
        #expect(C.readyConnection(Self.draft("app.bsky.actor.profile", "count")) == nil)
    }

    // MARK: §5.15 Metrics

    @Test func whatItCounts() {
        let posts = C.metricOptions(C.sourceOf("app.bsky.feed.post"))
        #expect(posts.map(\.value) == [.count, .distinct, .sum])
        #expect(posts[0].title == "How many posts" && posts[0].description.contains("Each post counts once"))
        #expect(C.needsField("distinct") && C.needsField("sum") && !C.needsField("count"))
        #expect(posts[1].description.contains("a new language"))
        #expect(!(posts[1].description + posts[2].description).contains("artist"))
        #expect(!(posts[1].description + posts[2].description).contains("minutes"))
        #expect(posts[2].description == "Adds up a number in each post.")
        let plays = C.metricOptions(C.sourceOf("fm.teal.alpha.feed.play"))
        #expect(plays[1].description.contains("a new artist") && plays[2].description.contains("seconds played"))
        let other = C.metricOptions(C.sourceOf("xyz.statusphere.status"))
        #expect(other[1].description == "A value counts the first time it shows up.")
        #expect(other[2].description == "Adds up a number in each record.")
        #expect(C.metricTitle(Self.posts) == "How many posts")
        #expect(C.metricTitle(Self.draft("fm.teal.alpha.feed.play", "distinct")) == "How many new ones")
        #expect(C.metricTitle(Self.draft(nil, "nonsense")) == "How many records")
        for m in posts + plays { #expect(!(m.title + m.description).contains("\u{2014}")) }
    }

    // MARK: §5.15 Fields

    static let sample = [
        SamplePath(path: "$type", preview: "fm.teal.alpha.feed.play"),
        SamplePath(path: "artistName", preview: "Nick Drake"),
        SamplePath(path: "artists", preview: "[1]", array: true),
        SamplePath(path: "artists.artistName", preview: "Nick Drake"),
        SamplePath(path: "duration", preview: "245"),
        SamplePath(path: "playedTime", preview: "2026-10-18T19:02:00.000Z"),
        SamplePath(path: "createdAt", preview: "2026-10-18T19:02:05.000Z"),
        SamplePath(path: "trackName", preview: "A very long track name that goes on and on"),
        SamplePath(path: "empty", preview: ""),
    ]

    @Test func fieldsASampleOffers() throws {
        #expect(C.fieldChoices(Self.sample, metric: "sum").map(\.value) == ["duration"])
        let distinct = C.fieldChoices(Self.sample, metric: "distinct")
        #expect(distinct.map(\.value) == ["artistName", "artists.artistName", "duration", "trackName"])
        let track = try #require(distinct.first { $0.value == "trackName" }?.sub)
        #expect(track.hasSuffix("\u{2026}") && track.utf16.count <= 24)
        #expect(C.fieldChoices(Self.sample, metric: "distinct", max: 2).count == 2)
        #expect(C.dateChoices(Self.sample).map(\.value) == ["createdAt", "playedTime"])
        #expect(C.isDateLike("2026-10-18T19:02:00Z") && !C.isDateLike("2026-10-18") && !C.isDateLike("245"))
        // The T is the JS's: a space, as Postgres writes one, or a lower-case t is no match.
        #expect(!C.isDateLike("2026-10-18 19:02:00") && !C.isDateLike("2026-10-18t19:02") && !C.isDateLike("2026-10-18T19-02"))
    }

    // MARK: §5.15 Drafts

    @Test func theDraft() throws {
        let ids = Self.ids()
        let e = C.editableConnection(nil, newId: ids)
        #expect(e.metric == "count" && e.dateField == "createdAt" && e.filters.isEmpty)
        // 05 §5.15's row as written: the JS answers exactly
        // { collection: 'app.bsky.feed.post', metric: 'count', dateField: 'createdAt', filters: [] }.
        let posts = C.editableConnection(ConnectionDraft(collection: "app.bsky.feed.post"), newId: ids)
        #expect(posts == ConnectionDraft(collection: "app.bsky.feed.post", metric: "count", dateField: "createdAt", filters: []))
        #expect(C.editableConnection(Self.plays, newId: ids).dateField == "playedTime")
        let stored = ConnectionDraft(ConnectionConfig(raw: [
            "collection": "app.bsky.feed.post", "metric": "count",
            "filters": [["path": "embed.$type", "op": "eq", "equals": "app.bsky.embed.external"]],
            "connectedAt": "2026-10-06T09:00:00.000Z",
        ]))
        let ed = C.editableConnection(stored, newId: ids)
        #expect(!ed.filters[0].id.isEmpty && ed.filters[0].path == "embed.$type" && ed.connectedAt == stored.connectedAt)
        #expect(stored.filters[0].id.isEmpty)
        // Row ids never reach the record.
        #expect(Connections.cleanConnection(ed.config) == Connections.cleanConnection(stored.config))
        #expect(Connections.cleanConnection(ed.config)?.raw["filters"]?.arrayValue?.first?.objectValue?["id"] == nil)

        var c = C.chooseSource(nil, "fm.teal.alpha.feed.play", newId: ids)
        #expect(c.collection == "fm.teal.alpha.feed.play" && c.dateField == "playedTime")
        c = C.chooseMetric(c, "distinct", newId: ids)
        c.field = "artistName"
        c = C.addCondition(c, newId: ids)
        c = C.updateCondition(c, id: c.filters[0].id, ConditionPatch(path: "trackName", op: "contains", equals: "Live"), newId: ids)
        #expect(c.filters.count == 1 && c.filters[0].equals == "Live")
        let back = C.chooseSource(c, "app.bsky.feed.post", newId: ids)
        #expect(back.dateField == "createdAt" && back.field == nil && back.filters.isEmpty && back.metric == "distinct")
        var hand = c
        hand.dateField = "endedAt"
        #expect(C.chooseSource(hand, "app.bsky.feed.post", newId: ids).dateField == "endedAt")
        #expect(C.chooseSource(c, "fm.teal.alpha.feed.play", newId: ids).field == "artistName")
        #expect(C.chooseMetric(c, "count", newId: ids).field == nil && C.chooseMetric(c, "nonsense", newId: ids).metric == "count")
        let two = C.addCondition(c, newId: ids)
        let gone = C.removeCondition(two, id: two.filters[0].id, newId: ids)
        #expect(gone.filters.count == 1 && gone.filters[0].id == two.filters[1].id)
    }

    // MARK: §5.15 Blockers

    @Test func whatStopsASave() {
        #expect(C.connectionBlocker(nil) == "")
        #expect(C.connectionBlocker(Self.draft(nil, "count")) == "Pick where it counts from")
        #expect(C.connectionBlocker(Self.draft("posts")) == "Name the records like app.bsky.feed.post")
        #expect(C.connectionBlocker(Self.posts) == "")
        #expect(C.connectionBlocker(Self.draft("fm.teal.alpha.feed.play", "distinct")) == "Choose the field it reads")
        #expect(C.connectionBlocker(Self.draft("fm.teal.alpha.feed.play", "sum", field: " ")) == "Choose the field it reads")
        #expect(C.connectionBlocker(Self.draft("app.bsky.feed.post", filters: [ConditionRow(path: "", op: "eq", equals: "")])) == "")
        #expect(C.connectionBlocker(Self.draft("app.bsky.feed.post", filters: [ConditionRow(path: "langs", op: "eq", equals: "")]))
            == "Finish or remove the condition")
        #expect(C.connectionBlocker(Self.draft("app.bsky.feed.post", filters: [ConditionRow(path: "reply", op: "absent", equals: nil)])) == "")
        #expect(C.conditionError(ConditionRow(path: "", op: "", equals: "en")) == "Name the field this checks")
        #expect(C.conditionError(ConditionRow(path: "langs", op: "contains", equals: "")) == "Give it a value to match")
        #expect(C.readyConnection(Self.draft("app.bsky.feed.post", "sum")) == nil)
        #expect(C.readyConnection(Self.draft("app.bsky.feed.post", "count", dateField: "createdAt"))
            == ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "count"]))
    }

    // MARK: §5.15 Words

    @Test func conditionsAndTheMeta() {
        #expect(C.conditionWords(ConditionRow(path: "embed.$type", op: "eq", equals: "app.bsky.embed.external"))
            == "embed.$type is app.bsky.embed.external")
        #expect(C.conditionWords(ConditionRow(path: "reply", op: "absent", equals: nil)) == "reply is empty")
        #expect(C.conditionWords(ConditionRow(path: "", op: "eq", equals: "x")) == "")
        #expect(C.refineMeta(Self.draft("app.bsky.feed.post")) == "None")
        #expect(C.refineMeta(Self.draft("app.bsky.feed.post", filters: [ConditionRow(path: "langs", op: "", equals: nil),
                                                                          ConditionRow(path: "", op: "", equals: nil)])) == "1 condition")
        #expect(C.refineMeta(Self.draft("app.bsky.feed.post", dateField: "indexedAt",
                                        filters: [ConditionRow(path: "a", op: "", equals: nil), ConditionRow(path: "b", op: "", equals: nil)]))
            == "2 conditions \u{B7} indexedAt")
        #expect(C.refineMeta(Self.draft("fm.teal.alpha.feed.play", dateField: "playedTime")) == "None")
    }

    /// The auto kind's draft: pickKind(EMPTY_DRAFT, 'auto') names nothing,
    /// has no unit and counts on createdAt.
    static let autoConnection = draft(nil, "count", dateField: "createdAt")

    @Test func nameAndUnitFollowTheSourceUntilTyped() {
        var name: String? = ""
        var unit: String?
        var connection: ConnectionDraft? = Self.autoConnection
        func pick(_ collection: String) {
            let change = C.withSource(name: name, unit: unit, connection: connection, collection: collection, newId: Self.ids())
            name = change.name ?? name
            unit = change.unit ?? unit
            connection = change.connection
        }
        pick("app.bsky.feed.post")
        #expect(name == "Bluesky posts" && unit == "posts" && connection?.collection == "app.bsky.feed.post")
        pick("fm.teal.alpha.feed.play")
        #expect(name == "teal.fm plays" && unit == "plays" && connection?.dateField == "playedTime")
        name = "Songs"
        pick("app.bsky.feed.like")
        #expect(name == "Songs" && unit == "likes")
        pick("xyz.statusphere.status")
        #expect(name == "Songs" && unit == "")

        let start = C.withSource(name: "", unit: nil, connection: Self.autoConnection, collection: "fm.teal.alpha.feed.play", newId: Self.ids())
        var m = C.withMetric(unit: start.unit, connection: start.connection, metric: "distinct", newId: Self.ids())
        #expect(m.connection.metric == "distinct" && m.unit == "")
        m = C.withMetric(unit: "artists", connection: m.connection, metric: "sum", newId: Self.ids())
        #expect(m.unit == nil)                       // a typed unit stays
        m = C.withMetric(unit: "", connection: m.connection, metric: "count", newId: Self.ids())
        #expect(m.unit == "plays")

        let post = Self.posts
        let play = Self.plays
        #expect(C.followUnit("", before: nil, after: post) == "posts" && C.followUnit("posts", before: post, after: play) == "plays")
        var postDistinct = post
        postDistinct.metric = "distinct"
        #expect(C.followUnit("posts", before: post, after: postDistinct) == "" && C.followUnit("", before: postDistinct, after: post) == "posts")
        #expect(C.followUnit("links", before: post, after: play) == "links")
        #expect(C.namePlaceholderFor(post) == "Bluesky posts")
        #expect(C.namePlaceholderFor(Self.draft("xyz.statusphere.status")) == "Status")
        #expect(C.namePlaceholderFor(nil) == "Posts")
    }

    // MARK: §5.15 Preview facts

    @Test func thePreviewsFigures() throws {
        #expect(C.previewFacts(nil, now: Self.now, cal: Self.cal) == nil)
        let cal = Self.cal
        let day = { (off: Int, h: Int) in ISOTime.string(cal.make(2026, 9, 18 - off, h)) }
        let times = [day(0, 12), day(0, 9), day(0, 8), day(1, 12), day(3, 12), day(3, 12), day(10, 12), day(40, 12)]
        let posts: [JSONValue] = times.map { ["text": "x", "createdAt": .string($0)] }
        let entries = Connections.deriveEntries(posts, ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "count"]), cal: cal)
        let res = ConnectionPreview(records: posts.count, entries: entries, capped: false)
        let f = try #require(C.previewFacts(res, now: Self.now, cal: cal))
        #expect(f.records == 8 && f.days == 5 && f.total == 8 && f.today == 3 && f.past == 4)
        #expect(f.last7 == [nil, nil, nil, 2, nil, 1, 3] && f.dates[6] == "2026-10-18" && f.dates[0] == "2026-10-12")
        #expect(f.firstDate == "2026-09-08")
        let since = try #require(C.previewFacts(res, connectedAt: ISOTime.string(cal.make(2026, 9, 15, 9)), now: Self.now, cal: cal))
        #expect(since.past == 2)
        let scaled = try #require(C.previewFacts(ConnectionPreview(records: 1, entries: [SyntheticEntry(date: "2026-10-18", value: 25)], capped: false),
                                                 scale: 1, now: Self.now, cal: cal))
        #expect(scaled.today == 2.5 && scaled.total == 2.5)
    }

    // MARK: §5.15 Preview words

    static let facts = PreviewFacts(records: 8, capped: false, days: 5, total: 8, past: 4, today: 3)

    static func words(_ f: PreviewFacts, _ connection: ConnectionDraft?, unit: String = "", connectedAt: String? = nil,
                      backfilledAt: String? = nil, changed: Bool = false, counted: Bool = false) -> PreviewWords {
        C.previewWords(f, connection: connection, unit: unit, connectedAt: connectedAt, backfilledAt: backfilledAt, changed: changed,
                       counted: counted, cal: cal, locale: locale)
    }

    @Test func thePreviewInWords() {
        let s = Self.posts
        var f = Self.facts
        var w = Self.words(f, s, unit: "posts")
        #expect(w.headline == "8 posts on 5 days" && w.today == "Today: 3 posts.")
        #expect(Self.words(f, s, unit: "kg").today == "Today: 3 posts.")
        #expect(w.past == "4 of those days are before today, so they come in only if you bring in past history.")
        #expect(w.capped == "" && !w.empty)
        f.past = 5
        #expect(Self.words(f, s).past.hasPrefix("All of those days are before today"))
        f = Self.facts
        f.days = 1
        f.past = 1
        #expect(Self.words(f, s).past == "That day is before today, so it comes in only if you bring in past history.")
        f = Self.facts
        f.past = 0
        f.today = nil
        w = Self.words(f, s)
        #expect(w.past == "" && w.today == "Today: none yet.")
        let oct6 = ISOTime.string(Self.cal.make(2026, 9, 6, 9))
        let oct7 = ISOTime.string(Self.cal.make(2026, 9, 7, 9))
        f = Self.facts
        f.past = 2
        #expect(Self.words(f, s, connectedAt: oct6).past.contains("before it was connected on "))
        var capped = Self.facts
        capped.capped = true
        capped.records = 4000
        #expect(Self.words(capped, s).capped == "It read your latest 4,000 posts. Older ones aren't counted.")
        var t = Self.facts
        t.total = 57
        w = Self.words(t, Self.draft("fm.teal.alpha.feed.play", "distinct", field: "artistName"), unit: "artists")
        #expect(w.headline == "57 different values over 5 days" && w.today == "Today: 3 artists.")
        t.total = 1234.5
        #expect(Self.words(t, Self.draft("fm.teal.alpha.feed.play", "sum", field: "duration"), unit: "seconds").headline
            == "1,234.5 seconds in all, over 5 days")
        var none = Self.facts
        none.records = 0
        none.days = 0
        w = Self.words(none, s)
        #expect(w.empty && w.headline == "No posts in your account yet" && w.today == "It starts counting with the next one.")
        var noDays = Self.facts
        noDays.days = 0
        w = Self.words(noDays, Self.draft("app.bsky.feed.post", "count", filters: [ConditionRow(path: "langs", op: "eq", equals: "fr")]))
        #expect(w.empty && w.headline == "None of your 8 posts count" && w.today.contains("conditions"))
        for text in [w.headline, w.today, w.past, w.capped] { #expect(!text.contains("\u{2014}")) }

        let two = PreviewFacts(records: 0, days: 0, total: 0, past: 0, today: nil, last7: [nil, 2], dates: ["2026-10-17", "2026-10-18"])
        #expect(C.last7Label(two, locale: Self.locale) == "Last 7 days: 2026-10-17: none, 2026-10-18: 2")
        var ones = two
        ones.last7 = [1, 2]
        #expect(C.last7Label(ones, connection: s, locale: Self.locale) == "Last 7 days: 2026-10-17: 1 post, 2026-10-18: 2 posts")
        let one = PreviewFacts(records: 0, days: 0, total: 0, past: 0, today: nil, last7: [245], dates: ["2026-10-18"])
        #expect(C.last7Label(one, connection: Self.draft("fm.teal.alpha.feed.play", "sum", field: "duration"), unit: "seconds",
                             locale: Self.locale) == "Last 7 days: 2026-10-18: 245 seconds")

        w = Self.words(f, s, connectedAt: oct6, backfilledAt: oct7)
        #expect(w.past.contains("before it was connected on ") && w.past.contains(". They were brought in on ") && !w.past.contains("only if"))
        w = Self.words(f, s, connectedAt: oct6, backfilledAt: oct7, changed: true)
        #expect(w.past == "" && w.headline == "8 posts on 5 days")
        #expect(Self.words(f, s, connectedAt: oct6, changed: true).past.contains("only if you bring in past history"))
        var again = Self.facts
        again.past = 4
        w = Self.words(again, s, counted: true)
        #expect(w.past == "" && w.today == "Today: 3 posts.")
    }

    // MARK: §5.15 Summary rows

    @Test func theConnectedSummary() {
        let rows = C.summaryRows(Self.draft("fm.teal.alpha.feed.play", "distinct", field: "artistName", dateField: "playedTime",
                                            filters: [ConditionRow(path: "trackName", op: "contains", equals: "Live")],
                                            connectedAt: "2026-10-06T09:00:00.000Z"), cal: Self.cal, locale: Self.locale)
        #expect(rows.map(\.id) == ["source", "metric", "field", "filters", "since", "past"])
        #expect(rows.prefix(4).map(\.value) == ["teal.fm plays", "How many new ones", "artistName", "trackName contains Live"])
        #expect(rows[5].value == "Not brought in")
        let odd = C.summaryRows(Self.draft("app.bsky.feed.post", "count", dateField: "indexedAt", connectedAt: "2026-10-06T09:00:00.000Z"),
                                cal: Self.cal, locale: Self.locale)
        #expect(odd.first { $0.id == "date" }?.value == "indexedAt" && odd[1].value == "How many posts")
        let plain = C.summaryRows(Self.draft("app.bsky.feed.post", "count", connectedAt: "2026-10-06T09:00:00.000Z",
                                             backfilledAt: "2026-10-07T09:00:00.000Z"), cal: Self.cal, locale: Self.locale)
        #expect(plain.map(\.id) == ["source", "metric", "since", "past"] && plain[3].value.hasPrefix("Brought in "))
        #expect(C.summaryRows(nil, cal: Self.cal, locale: Self.locale).isEmpty)
        #expect(C.changesSource(Self.draft("a.b.c"), Self.draft("a.b.d")))
        #expect(!C.changesSource(Self.draft("a.b.c"), Self.draft(" a.b.c ")))
        #expect(!C.changesSource(nil, Self.draft("a.b.c")))
        #expect(C.connectedDay(Self.draft(connectedAt: ISOTime.string(Self.cal.make(2026, 9, 6, 9))), cal: Self.cal) == "2026-10-06")
        #expect(C.connectedDay(nil, cal: Self.cal) == "")
    }

    // MARK: §5.15 Settings

    static func tracker(_ inputMethod: String) -> TrackerRef {
        TrackerRef(uri: "at://did:plc:x/to.atpota.tracker.number/t", rkey: "t", collection: TrackerCollection.number.nsid,
                   value: ["name": "X", "inputMethod": .string(inputMethod)])
    }

    @Test func whereItCanBeConnectedAndWhatASaveDoes() {
        #expect(C.connectOffer(Self.tracker("counter"), entryCount: 0) == ConnectOffer(can: true, why: ""))
        #expect(C.connectOffer(Self.tracker("value"), entryCount: 7) == ConnectOffer(can: false, why: "logged"))
        #expect(C.connectOffer(Self.tracker("rating"), entryCount: 0) == ConnectOffer(can: false, why: "rating"))
        #expect(C.connectOffer(Self.tracker("value"), entryCount: 7, handCount: 0) == ConnectOffer(can: true, why: "again"))
        #expect(C.connectOffer(Self.tracker("value"), entryCount: 7, handCount: 1) == ConnectOffer(can: false, why: "logged"))
        #expect(C.connectOffer(Self.tracker("rating"), entryCount: 7, handCount: 0) == ConnectOffer(can: false, why: "rating"))
        #expect(C.sourceLocked(3) && !C.sourceLocked(0))

        let e = { (date: String) in
            EntryRef(uri: "at://did:plc:x/\(TrackerCollection.entry.nsid)/\(date)", rkey: date, collection: TrackerCollection.entry.nsid,
                     value: ["date": .string(date), "value": 1, "auto": true])
        }
        let days = [e("2026-09-30"), e("2026-10-05"), e("2026-10-06"), e("2026-10-18")]
        let at = Self.draft("app.bsky.feed.post", "count", connectedAt: ISOTime.string(Self.cal.make(2026, 9, 6, 9)))
        #expect(C.keptDays(days, connection: at, now: Self.now, cal: Self.cal) == 2)
        #expect(C.keptDays(days, connection: nil, now: Self.now, cal: Self.cal) == 3)
        #expect(C.keptDays([], connection: at, now: Self.now, cal: Self.cal) == 0 && C.keptDays(nil, now: Self.now, cal: Self.cal) == 0)
        var sum = at
        sum.metric = "sum"
        sum.field = "x"
        #expect(C.metricChanged(at, sum))
        #expect(!C.metricChanged(at, at) && !C.metricChanged(nil, Self.draft(nil, "sum")))
        #expect(!C.metricChanged(Self.draft("a.b.c"), Self.draft("a.b.c", "count")))
        #expect(C.shapeScale("sum", chosen: 2) == 2 && C.shapeScale("count", chosen: 2) == 0 && C.shapeScale("distinct", chosen: 3) == 0)
        #expect(C.shapeScale("sum", chosen: 2, storedScale: 0, kept: 4) == 0)
        #expect(C.shapeScale("count", chosen: 0, storedScale: 2, kept: 1) == 2)
        #expect(C.shapeScale("sum", chosen: 1, storedScale: 0, kept: 0) == 1)

        let stored = Self.draft("app.bsky.feed.post", "count", connectedAt: "2026-10-06T09:00:00.000Z")
        #expect(!C.definitionChanged(stored, C.editableConnection(stored, newId: Self.ids())))
        var blank = C.editableConnection(stored, newId: Self.ids())
        blank.filters = [ConditionRow(id: "a", path: "", op: "eq", equals: "")]
        #expect(!C.definitionChanged(stored, blank))
        blank.filters = [ConditionRow(id: "a", path: "embed.$type", op: "eq", equals: "app.bsky.embed.external")]
        #expect(C.definitionChanged(stored, blank))
        #expect(C.definitionChanged(nil, Self.draft("app.bsky.feed.post")) && !C.definitionChanged(nil, Self.draft(nil, "count")))
        var distinct = stored
        distinct.metric = "distinct"
        distinct.field = "langs"
        let recount = C.recountWords(stored, distinct, cal: Self.cal, locale: Self.locale)
        #expect(recount.hasPrefix("Saving counts the days since ") && recount.hasSuffix(" again, the new way.") && recount != "")
        var imported = stored
        imported.backfilledAt = "2026-10-07T09:00:00.000Z"
        #expect(C.recountWords(imported, distinct, cal: Self.cal, locale: Self.locale)
            .hasSuffix("keep the old count unless you bring them in again."))
        var like = stored
        like.collection = "app.bsky.feed.like"
        #expect(C.recountWords(stored, C.editableConnection(stored, newId: Self.ids()), cal: Self.cal, locale: Self.locale) == "")
        #expect(C.recountWords(stored, like, cal: Self.cal, locale: Self.locale) == "")
        #expect(C.checkinStopWords(["Morning"]) == "The Morning check-in stops asking for it.")
        #expect(C.checkinStopWords(["Morning check-in", "Evening"]) == "The Morning and Evening check-ins stop asking for it.")
        #expect(C.checkinStopWords([]) == "")
    }

    // MARK: The two exports of ConnectionFields.jsx, and the constants

    @Test func theScreenFilesExportsAndTheConstants() throws {
        let fixture = try JSReadersFixture.load("js-readers-connectionform", as: JSConnectionFormFixture.self)
        #expect(C.connectionHonesty == fixture.constants.honesty)
        #expect(C.metrics.map(\.rawValue) == fixture.constants.metrics)
        #expect(C.knownSources.map(\.collection) == fixture.constants.known.map { $0.objectValue?["collection"]?.stringValue ?? "" })
        #expect(C.autoUnitHint(Self.posts) == "posts" && C.autoUnitHint(Self.draft("a.b.c")) == "records")
        #expect(C.autoUnitHint(Self.draft("app.bsky.feed.post", "sum")) == "" && C.autoUnitHint(nil) == "records")
    }

    // MARK: The hand matches of the regular expressions

    @Test func theRegularExpressionsByHand() {
        // /^-?\d+(\.\d+)?$/
        for (s, want) in [("245", true), ("-1", true), ("1.5", true), ("-0.25", true), ("1.", false), (".5", false), ("12a", false),
                          ("\u{663}", false), ("", false), ("-", false), ("1e5", false), (" 5", false), ("5\n", false), ("1.2.3", false)] {
            #expect(C.isNumeric(s) == want, "\(s)")
        }
        // /(^|\.)\$type$/
        for (s, want) in [("$type", true), ("a.$type", true), ("x$type", false), ("$typed", false), ("a.$type.b", false), ("", false)] {
            #expect(C.isTypeTag(s) == want, "\(s)")
        }
        // /\s*check-?in$/i: ASCII case only; the whole run of space before it.
        for (s, want) in [("Morning check-in", "Morning"), ("Evening CheckIn", "Evening"), ("a\u{A0} \u{2028}check-in", "a"),
                          ("Weekend check in", "Weekend check in"), ("\u{212A}check-in", "\u{212A}"), ("Chec\u{212A}-in", "Chec\u{212A}-in"),
                          ("check-ins", "check-ins"), ("check--in", "check--in"), ("x check-in check-in", "x check-in")] {
            #expect(C.stripCheckin(s) == want, "\(s)")
        }
    }

    // MARK: js-readers-connectionform.json

    static func connection(_ json: JSONValue?) -> ConnectionDraft? {
        json?.objectValue.map { ConnectionDraft(ConnectionConfig(raw: $0)) }
    }

    /// `short()` of readers.mjs, written from a Swift draft.
    static func short(_ c: ConnectionDraft?) -> JSONValue {
        guard let c else { return .null }
        let text = { (s: String?) in s.map(JSONValue.string) ?? .null }
        let rows: [JSONValue] = c.filters.map { [text($0.id), text($0.path), text($0.op), text($0.equals)] }
        return .array([text(c.collection), text(c.metric), text(c.field), text(c.dateField), text(c.connectedAt), text(c.backfilledAt), .array(rows)])
    }

    /// The draft a short form stands for (the ids are masked; nothing here
    /// reads them).
    static func fromShort(_ json: JSONValue?) -> ConnectionDraft? {
        guard let parts = json?.arrayValue, parts.count == 7 else { return nil }
        let rows = (parts[6].arrayValue ?? []).map { row -> ConditionRow in
            let cell = { (i: Int) in row.arrayValue?[i].stringValue }
            return ConditionRow(id: cell(0) ?? "", path: cell(1) ?? "", op: cell(2) ?? "", equals: cell(3))
        }
        return ConnectionDraft(collection: parts[0].stringValue, metric: parts[1].stringValue, field: parts[2].stringValue,
                               dateField: parts[3].stringValue, filters: rows, connectedAt: parts[4].stringValue, backfilledAt: parts[5].stringValue)
    }

    static func source(_ s: ConnectionSource) -> JSONValue {
        ["collection": .string(s.collection), "name": .string(s.name), "one": .string(s.one), "many": .string(s.many),
         "about": .string(s.about), "known": .bool(s.known), "dateField": .string(s.dateField)]
    }

    static func option(_ o: MetricOption) -> JSONValue {
        ["value": .string(o.value.rawValue), "title": .string(o.title), "description": .string(o.description)]
    }

    static let w = JSReadersFixture.written

    @Test func matchesTheJS() throws {
        let fixture = try JSReadersFixture.load("js-readers-connectionform", as: JSConnectionFormFixture.self)
        #expect(fixture.zone == "Europe/London")
        var m = Mismatches()
        let star = { "*" }
        for row in fixture.sources {
            let c = row.c
            let what = "sources \(c.map { "\"\($0)\"" } ?? "null")"
            m.check(C.isHiddenSource(c), row.hidden, "\(what) hidden")
            m.checkText(C.hiddenWhy(c), row.why, "\(what) why")
            m.checkText(C.authorityOf(c), row.authority, "\(what) authority")
            m.checkText(Self.w(Self.source(C.sourceOf(c))), Self.w(row.source), "\(what) source")
            m.checkText(C.typedError(c), row.typed, "\(what) typed")
            m.checkText(C.namePlaceholderFor(c.map { ConnectionDraft(collection: $0) }), row.placeholder, "\(what) placeholder")
            m.checkText(Self.w(.array(C.metricOptions(C.sourceOf(c)).map(Self.option))), Self.w(row.metrics), "\(what) metrics")
            m.checkText(C.autoUnitHint(ConnectionDraft(collection: c, metric: "count")), row.hint, "\(what) hint")
        }
        for row in fixture.records {
            m.checkText(C.recordsWords(row.n, row.c.map(C.sourceOf), locale: Self.locale), row.words, "recordsWords(\(row.n), \(row.c ?? "null"))")
        }
        for (i, row) in fixture.choices.enumerated() {
            let got = C.sourceChoices(row.list, query: row.query).map { c -> JSONValue in
                ["value": .string(c.value), "title": .string(c.title), "description": .string(c.description), "known": .bool(c.known)]
            }
            m.checkText(Self.w(.array(got)), Self.w(row.result), "choices \(i) \(row.query)")
        }
        for (i, row) in fixture.samples.enumerated() {
            let fields = row.fields.map { SamplePath(path: $0.path, preview: $0.preview, array: $0.array ?? false) }
            let choices = C.fieldChoices(fields, metric: row.metric, max: row.max ?? 10).map { c -> JSONValue in
                ["value": .string(c.value), "label": .string(c.label), "sub": .string(c.sub ?? "")]
            }
            m.checkText(Self.w(.array(choices)), Self.w(row.choices), "samples \(i) fieldChoices")
            let dates = C.dateChoices(fields, max: row.dmax ?? 6).map { c -> JSONValue in ["value": .string(c.value), "label": .string(c.label)] }
            m.checkText(Self.w(.array(dates)), Self.w(row.dates), "samples \(i) dateChoices")
        }
        for row in fixture.dateLike { m.check(C.isDateLike(row.p), row.r, "isDateLike(\(row.p))") }

        for (i, row) in fixture.drafts.enumerated() {
            let c = Self.connection(row.c)
            let what = "drafts \(i)"
            let patch = ConditionPatch(path: row.patch["path"]?.stringValue, op: row.patch["op"]?.stringValue, equals: row.patch["equals"]?.stringValue)
            m.checkText(Self.w(Self.short(C.editableConnection(c, newId: star))), Self.w(row.editable), "\(what) editable")
            m.checkText(Self.w(Self.short(C.chooseSource(c, row.coll, newId: star))), Self.w(row.chosen), "\(what) chooseSource")
            m.checkText(Self.w(Self.short(C.chooseMetric(c, row.metric, newId: star))), Self.w(row.metricChosen), "\(what) chooseMetric")
            m.checkText(Self.w(Self.short(C.addCondition(c, newId: star))), Self.w(row.added), "\(what) addCondition")
            m.checkText(Self.w(Self.short(C.updateCondition(c, id: row.id, patch, newId: star))), Self.w(row.updated), "\(what) updateCondition")
            m.checkText(Self.w(Self.short(C.removeCondition(c, id: row.id, newId: star))), Self.w(row.removed), "\(what) removeCondition")
            m.checkText(C.connectionBlocker(c), row.blocker, "\(what) blocker")
            m.checkText(Self.w(C.readyConnection(c).map { .object($0.raw) } ?? .null), Self.w(row.ready ?? .null), "\(what) ready")
            m.checkText(C.metricTitle(c), row.title, "\(what) metricTitle")
            m.checkText(C.refineMeta(c), row.refine, "\(what) refineMeta")
            m.checkText(C.refineMeta(c, source: C.sourceOf(row.coll)), row.refineWith, "\(what) refineMeta with a source")
            let summary = C.summaryRows(c, cal: Self.cal, locale: Self.locale).map { r -> JSONValue in [.string(r.id), .string(r.title), .string(r.value)] }
            m.checkText(Self.w(.array(summary)), Self.w(row.summary), "\(what) summaryRows")
            m.checkText(C.connectedDay(c, cal: Self.cal), row.day, "\(what) connectedDay")
            m.checkText(C.autoUnitHint(c), row.hint, "\(what) autoUnitHint")
            m.checkText(C.namePlaceholderFor(c), row.placeholder, "\(what) namePlaceholderFor")
            m.check(c?.filters.map(C.conditionError) ?? [], row.errors, "\(what) conditionError")
            m.check(c?.filters.map(C.conditionWords) ?? [], row.words, "\(what) conditionWords")
        }
        for (i, row) in fixture.pairs.enumerated() {
            let stored = Self.connection(row.stored)
            let draft = Self.fromShort(row.draft)
            let what = "pairs \(i)"
            m.check(C.definitionChanged(stored, draft), row.definitionChanged, "\(what) definitionChanged")
            m.check(C.metricChanged(stored, draft), row.metricChanged, "\(what) metricChanged")
            m.check(C.changesSource(stored, draft), row.changesSource, "\(what) changesSource")
            m.checkText(C.recountWords(stored, draft, cal: Self.cal, locale: Self.locale), row.recount, "\(what) recountWords")
            m.checkText(C.followUnit(row.unit, before: stored, after: draft), row.followUnit, "\(what) followUnit")
        }
        for (i, row) in fixture.trackerDrafts.enumerated() {
            let name = row.d["name"]?.stringValue
            let unit = row.d["config"]?.objectValue?["unit"]?.stringValue
            let connection = Self.connection(row.d["connection"])
            let text = { (s: String?) in s.map(JSONValue.string) ?? .null }
            let sourced = C.withSource(name: name, unit: unit, connection: connection, collection: row.coll, newId: star)
            let got: JSONValue = ["name": text(sourced.name ?? name), "unit": text(sourced.unit ?? unit), "connection": Self.short(sourced.connection)]
            m.checkText(Self.w(got), Self.w(Self.normalized(row.source)), "trackerDrafts \(i) withSource")
            let metered = C.withMetric(unit: unit, connection: connection, metric: row.metric, newId: star)
            let gotMetric: JSONValue = ["name": text(name), "unit": text(metered.unit ?? unit), "connection": Self.short(metered.connection)]
            m.checkText(Self.w(gotMetric), Self.w(Self.normalized(row.metered)), "trackerDrafts \(i) withMetric")
        }
        m.report("connectionForm")
        #expect(m.checked > 2500, "the fixture has lost rows (\(m.checked) checked)")
    }

    /// `{ name, unit, connection }` with a missing name or unit as null.
    static func normalized(_ v: JSONObject) -> JSONValue {
        ["name": v["name"] ?? .null, "unit": v["unit"] ?? .null, "connection": v["connection"] ?? .null]
    }

    // MARK: js-readers-connectionform-preview.json

    static func facts(_ v: JSONObject) -> PreviewFacts {
        PreviewFacts(records: v["records"]?.intValue ?? 0, capped: v["capped"]?.boolValue ?? false, days: v["days"]?.intValue ?? 0,
                     total: v["total"]?.doubleValue ?? 0, past: v["past"]?.intValue ?? 0, today: v["today"]?.doubleValue,
                     last7: (v["last7"]?.arrayValue ?? []).map(\.doubleValue), dates: (v["dates"]?.arrayValue ?? []).compactMap(\.stringValue),
                     firstDate: v["firstDate"]?.stringValue ?? "")
    }

    static func json(_ f: PreviewFacts) -> JSONValue {
        let figure = { (x: Double?) in x.map(JSONValue.double) ?? .null }
        return ["records": .int(f.records), "capped": .bool(f.capped), "days": .int(f.days), "total": .double(f.total), "past": .int(f.past),
                "today": figure(f.today), "last7": .array(f.last7.map(figure)), "dates": .array(f.dates.map(JSONValue.string)),
                "firstDate": .string(f.firstDate)]
    }

    static func json(_ w: PreviewWords) -> JSONValue {
        ["headline": .string(w.headline), "today": .string(w.today), "past": .string(w.past), "capped": .string(w.capped), "empty": .bool(w.empty)]
    }

    @Test func thePreviewMatchesTheJS() throws {
        let fixture = try JSReadersFixture.load("js-readers-connectionform-preview", as: JSConnectionPreviewFixture.self)
        #expect(fixture.zone == "Europe/London")
        let cal = Self.cal
        var m = Mismatches()
        for (i, row) in fixture.facts.enumerated() {
            let entries = row.res.entries.map { e in
                SyntheticEntry(date: e.value.date, value: e.value.value)
            }
            let res = ConnectionPreview(records: row.res.records, entries: entries, capped: row.res.capped)
            let now = try #require(JSDate.parse(row.now, cal: cal))
            let got = C.previewFacts(res, scale: row.scale, connectedAt: row.connectedAt, now: now, cal: cal)
            m.checkText(Self.w(got.map(Self.json) ?? .null), Self.w(row.facts), "facts \(i)")
        }
        for (i, row) in fixture.words.enumerated() {
            let f = Self.facts(row.facts)
            let c = Self.connection(row.connection)
            let unit = row.opts["unit"]?.stringValue ?? ""
            let got = C.previewWords(f, connection: c, unit: unit, connectedAt: row.opts["connectedAt"]?.stringValue,
                                     backfilledAt: row.opts["backfilledAt"]?.stringValue, changed: row.opts["changed"]?.boolValue ?? false,
                                     counted: row.opts["counted"]?.boolValue ?? false, cal: cal, locale: Self.locale)
            m.checkText(Self.w(Self.json(got)), Self.w(row.words), "words \(i)")
            m.checkText(C.last7Label(f, connection: c, unit: unit, locale: Self.locale), row.last7, "words \(i) last7Label")
            m.checkText(C.last7Label(f, locale: Self.locale), row.last7Bare, "words \(i) last7Label bare")
        }
        m.checkText(Self.w(Self.json(C.previewWords(nil, connection: nil, cal: cal, locale: Self.locale))), Self.w(fixture.none.words), "none words")
        m.checkText(C.last7Label(nil, locale: Self.locale), fixture.none.last7, "none last7")
        m.check(C.previewFacts(nil, now: Self.now, cal: cal) == nil, fixture.none.facts == nil, "none facts")
        for (i, row) in fixture.offers.enumerated() {
            let tracker = try row.tracker.map { try JSReadersFixture.tracker($0) }
            let got = C.connectOffer(tracker, entryCount: row.entryCount, handCount: row.handCount)
            m.checkText("\(got.can) \(got.why)", "\(row.result.can) \(row.result.why)", "offers \(i)")
        }
        for (i, row) in fixture.kept.enumerated() {
            let now = try #require(JSDate.parse(row.now, cal: cal))
            m.check(C.keptDays(try JSReadersFixture.entries(row.entries), connection: Self.connection(row.connection), now: now, cal: cal),
                    row.result, "kept \(i)")
        }
        for row in fixture.scales {
            m.check(C.shapeScale(row.metric, chosen: row.chosen, storedScale: row.storedScale, kept: row.kept), row.result,
                    "shapeScale(\(row.metric ?? "null"), \(row.chosen), \(row.storedScale), \(row.kept))")
        }
        for row in fixture.locked { m.check(C.sourceLocked(row.n), row.result, "sourceLocked(\(row.n))") }
        for row in fixture.stops { m.checkText(C.checkinStopWords(row.names), row.result, "checkinStopWords(\(row.names))") }
        m.report("connectionForm preview and settings")
        #expect(m.checked > 400, "the fixture has lost rows (\(m.checked) checked)")
    }
}

/// `js-readers-connectionform.json`.
struct JSConnectionFormFixture: Decodable {
    var zone: String
    var constants: Constants
    var sources: [Source]
    var records: [Record]
    var choices: [Choices]
    var samples: [Sample]
    var dateLike: [DateLike]
    var drafts: [Draft]
    var pairs: [Pair]
    var trackerDrafts: [TrackerDraftRow]

    struct Constants: Decodable { var known: [JSONValue]; var metrics: [String]; var honesty: String }
    struct Source: Decodable {
        var c: String?
        var hidden: Bool
        var why: String
        var authority: String
        var source: JSONValue
        var typed: String
        var placeholder: String
        var metrics: JSONValue
        var hint: String
    }
    struct Record: Decodable { var n: Double; var c: String?; var words: String }
    struct Choices: Decodable { var list: [String]; var query: String; var result: JSONValue }
    struct Field: Decodable { var path: String; var preview: String; var array: Bool? }
    struct Sample: Decodable {
        var fields: [Field]
        var metric: String?
        var max: Int?
        var dmax: Int?
        var choices: JSONValue
        var dates: JSONValue
    }
    struct DateLike: Decodable { var p: String; var r: Bool }
    struct Draft: Decodable {
        var c: JSONValue?
        var coll: String?
        var metric: String?
        var id: String
        var patch: JSONObject
        var editable: JSONValue
        var chosen: JSONValue
        var metricChosen: JSONValue
        var added: JSONValue
        var updated: JSONValue
        var removed: JSONValue
        var blocker: String
        var ready: JSONValue?
        var title: String
        var refine: String
        var refineWith: String
        var summary: JSONValue
        var day: String
        var hint: String
        var placeholder: String
        var errors: [String]
        var words: [String]
    }
    struct Pair: Decodable {
        var stored: JSONValue?
        var draft: JSONValue?
        var unit: String?
        var definitionChanged: Bool
        var metricChanged: Bool
        var changesSource: Bool
        var recount: String
        var followUnit: String
    }
    struct TrackerDraftRow: Decodable {
        var d: JSONObject
        var coll: String?
        var metric: String?
        var source: JSONObject
        var metered: JSONObject
    }
}

/// `js-readers-connectionform-preview.json`.
struct JSConnectionPreviewFixture: Decodable {
    var zone: String
    var facts: [Facts]
    var words: [Words]
    var none: None
    var offers: [Offer]
    var kept: [Kept]
    var scales: [Scale]
    var locked: [Locked]
    var stops: [Stop]

    struct Entry: Decodable { var value: Day }
    struct Day: Decodable { var date: String; var value: Int }
    struct Res: Decodable { var records: Int; var entries: [Entry]; var capped: Bool }
    struct Facts: Decodable { var res: Res; var scale: Int; var connectedAt: String?; var now: String; var facts: JSONValue }
    struct Words: Decodable {
        var facts: JSONObject
        var connection: JSONValue?
        var opts: JSONObject
        var words: JSONValue
        var last7: String
        var last7Bare: String
    }
    struct None: Decodable { var words: JSONValue; var last7: String; var facts: JSONValue? }
    struct OfferResult: Decodable { var can: Bool; var why: String }
    struct Offer: Decodable { var tracker: JSONValue?; var entryCount: Int; var handCount: Int?; var result: OfferResult }
    struct Kept: Decodable { var entries: [JSONValue]; var connection: JSONValue?; var now: String; var result: Int }
    struct Scale: Decodable { var metric: String?; var chosen: Int; var storedScale: Int; var kept: Int; var result: Int }
    struct Locked: Decodable { var n: Int; var result: Bool }
    struct Stop: Decodable { var names: [String]; var result: String }
}
