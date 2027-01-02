// ConnectionForm: `src/utils/connectionForm.js` (docs/ios/port/
// 05-utils-trackers.md §2.22, vectors §5.15; scripts/check-connection.mjs).
// Europe/London, en_US, NOW Sunday 18 October 2026, 20:20. The groups are the
// bench's; its rows over `trackerForm.js` (`createBlocker`) and
// `trackerDraft.js` (`withConnection`) are those modules' suites'. The rows
// marked Node were printed by Node 22 from the web module as it is.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ConnectionFormTests {
    typealias C = ConnectionForm
    static let london = ConnectionTests.london
    static let us = Locale(identifier: "en_US")
    static let now = ConnectionTests.D(2026, 9, 18, 20, 20)
    static let emDash = "—"

    static func config(_ raw: JSONObject) -> ConnectionConfig { ConnectionConfig(raw: raw) }
    static func iso(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 12) -> String { ConnectionTests.iso(y, m0, d, h) }

    static let posts = config(["collection": "app.bsky.feed.post", "metric": "count"])
    static let plays = config(["collection": "fm.teal.alpha.feed.play", "metric": "count"])
    static func plays(_ metric: String, _ field: String? = nil) -> ConnectionConfig {
        var c = plays
        c.raw["metric"] = .string(metric)
        c.field = field
        return c
    }

    // MARK: Sources

    @Test func knownAppsFirstOursAndSingletonsHidden() {
        let repo = ["app.ethogram.number", "app.ethogram.entry", "app.bsky.actor.profile", "xyz.statusphere.status",
                    "app.bsky.feed.like", "app.bsky.feed.post", "fm.teal.alpha.feed.play", "chat.bsky.actor.declaration",
                    "app.bsky.graph.follow", "app.bsky.feed.post", "not-an-nsid"]
        let choices = C.sourceChoices(repo)
        #expect(choices.map(\.value) == ["app.bsky.feed.post", "fm.teal.alpha.feed.play", "app.bsky.feed.like",
                                         "app.bsky.graph.follow", "xyz.statusphere.status"])
        #expect(choices[0] == SourceChoice(value: "app.bsky.feed.post", title: "Bluesky posts", description: "Each post you write", known: true))
        #expect(choices[1].title == "teal.fm plays")
        #expect(choices[4] == SourceChoice(value: "xyz.statusphere.status", title: "xyz.statusphere.status",
                                           description: "From statusphere.xyz", known: false))
        #expect(C.isHiddenSource("app.ethogram.entry") && C.isHiddenSource("app.ethogram") && C.isHiddenSource("app.bsky.actor.profile"))
        #expect(!C.isHiddenSource("app.bsky.feed.post") && !C.isHiddenSource("app.ethograms.x") && !C.isHiddenSource(nil))
        #expect(C.sourceChoices(repo, query: "teal").map(\.value) == ["fm.teal.alpha.feed.play"])
        #expect(C.sourceChoices(repo, query: "statusphere").map(\.value) == ["xyz.statusphere.status"])
        #expect(C.sourceChoices(repo, query: "like").map(\.value) == ["app.bsky.feed.like"])
        #expect(C.sourceChoices(repo, query: " TEAL.FM ").map(\.value) == ["fm.teal.alpha.feed.play"])
        #expect(C.sourceChoices([]) == [] && C.sourceChoices(nil) == [])
        #expect(C.authorityOf("fm.teal.alpha.feed.play") == "feed.alpha.teal.fm" && C.authorityOf("a.b") == "" && C.authorityOf(nil) == "")
    }

    /// teal.fm's plays are in two collections (the one it writes now, and the
    /// older alpha one): both by the same name, the newer first, and the
    /// older one's line says which it is, since an account can hold both.
    @Test func tealFmPlaysInBothCollections() {
        let stable = C.sourceOf("fm.teal.feed.play")
        #expect(stable == KnownSource(collection: "fm.teal.feed.play", name: "teal.fm plays", one: "play", many: "plays",
                                      about: "Each song you play", dateField: "playedTime"))
        #expect(stable.known)
        let alpha = C.sourceOf("fm.teal.alpha.feed.play")
        #expect(alpha.known && alpha.name == "teal.fm plays" && alpha.one == "play" && alpha.many == "plays"
            && alpha.dateField == "playedTime")
        #expect(alpha.about == "Each song you play, in the older collection" && alpha.about != stable.about)
        let repo = ["app.ethogram.number", "app.ethogram.entry", "app.bsky.actor.profile", "xyz.statusphere.status",
                    "app.bsky.feed.like", "app.bsky.feed.post", "fm.teal.alpha.feed.play", "chat.bsky.actor.declaration",
                    "app.bsky.graph.follow", "app.bsky.feed.post", "not-an-nsid", "fm.teal.feed.play"]
        let both = C.sourceChoices(repo)
        #expect(both.map(\.value) == ["app.bsky.feed.post", "fm.teal.feed.play", "fm.teal.alpha.feed.play", "app.bsky.feed.like",
                                      "app.bsky.graph.follow", "xyz.statusphere.status"])
        #expect(both[1].title == "teal.fm plays" && both[2].title == "teal.fm plays" && both[1].description != both[2].description)
        #expect(C.sourceChoices(repo, query: "teal").map(\.value) == ["fm.teal.feed.play", "fm.teal.alpha.feed.play"])
        #expect(C.sourceChoices(repo, query: "older").map(\.value) == ["fm.teal.alpha.feed.play"])
        #expect(C.namePlaceholderFor(Self.config(["collection": "fm.teal.feed.play"])) == "teal.fm plays")
        #expect(C.recordsWords(1, stable, locale: Self.us) == "1 play" && C.recordsWords(3, stable, locale: Self.us) == "3 plays")
        #expect(!C.isHiddenSource("fm.teal.feed.play") && C.typedError("fm.teal.feed.play") == "")
        #expect(C.metricOptions(stable) == C.metricOptions(alpha))
        #expect(C.metricTitle(Self.config(["collection": "fm.teal.feed.play", "metric": "count"])) == "How many plays")
        #expect(C.editableConnection(Self.config(["collection": "fm.teal.feed.play", "metric": "count"])).dateField == "playedTime")
        // From the newer collection to the older is another source: the date
        // stays playedTime, the field and conditions start over.
        var now = C.chooseSource(nil, "fm.teal.feed.play")
        #expect(now.collection == "fm.teal.feed.play" && now.dateField == "playedTime")
        now = C.chooseMetric(now, .distinct)
        now.field = "artists.artistName"
        now = C.addCondition(now)
        now = C.updateCondition(now, id: now.filters[0].id, path: "trackName", op: .contains, equals: "Live")
        let moved = C.chooseSource(now, "fm.teal.alpha.feed.play")
        #expect(moved.collection == "fm.teal.alpha.feed.play" && moved.dateField == "playedTime" && moved.field == nil
            && moved.filters == [])
        #expect(C.refineMeta(Self.config(["collection": "fm.teal.feed.play", "dateField": "playedTime"])) == "None")
        #expect(C.refineMeta(Self.config(["collection": "fm.teal.feed.play", "dateField": "createdAt"])) == "createdAt")
    }

    /// The known ones in their own order (all ten of them), then the rest by NSID.
    @Test func theOrderOfTheChoices() {
        #expect(C.sourceChoices(["zz.app.thing", "social.popfeed.feed.log", "app.bsky.feed.post", "buzz.bookhive.book", "app.bsky.graph.follow"])
            .map(\.value) == ["app.bsky.feed.post", "app.bsky.graph.follow", "buzz.bookhive.book", "social.popfeed.feed.log", "zz.app.thing"])
        // Node: every known one ahead of an app sorting before them all.
        #expect(C.sourceChoices(["b.b.b", "a.a.a", "B.b.a"] + C.knownSources.map(\.collection).reversed()).map(\.value)
            == C.knownSources.map(\.collection) + ["a.a.a", "B.b.a", "b.b.b"])
    }

    @Test func recordsInWords() {
        let posts = C.sourceOf("app.bsky.feed.post")
        #expect(C.recordsWords(1, posts, locale: Self.us) == "1 post")
        #expect(C.recordsWords(1200, posts, locale: Self.us) == "1,200 posts")
        #expect(C.recordsWords(2, C.sourceOf("xyz.statusphere.status"), locale: Self.us) == "2 records")
        #expect(C.recordsWords(1, nil, locale: Self.us) == "1 record")
    }

    @Test func aCollectionInWords() {
        #expect(C.sourceOf("buzz.bookhive.book") == KnownSource(
            collection: "buzz.bookhive.book", name: "Bookhive books", one: "book", many: "books",
            about: "Each book on your Bookhive shelf", dateField: "finishedAt", known: true))
        #expect(C.sourceOf("social.popfeed.feed.log") == KnownSource(
            collection: "social.popfeed.feed.log", name: "Popfeed diary", one: "entry", many: "entries",
            about: "Each film, show or book in your Popfeed diary", dateField: "experiencedOn", known: true,
            units: [.init(one: "film", many: "films"), .init(one: "episode", many: "episodes")]))
        #expect(C.sourceOf(" xyz.statusphere.status ") == KnownSource(
            collection: "xyz.statusphere.status", name: "xyz.statusphere.status", one: "record", many: "records",
            about: "From statusphere.xyz", dateField: "createdAt", known: false))
        #expect(C.sourceOf(nil) == KnownSource(collection: "", name: "", one: "record", many: "records", about: "",
                                               dateField: "createdAt", known: false))
    }

    @Test func typingACollectionName() {
        #expect(C.typedError("") == "" && C.typedError("  ") == "" && C.typedError(nil) == "")
        #expect(C.typedError("posts") == "Write it like app.bsky.feed.post")
        #expect(C.typedError("app.bsky") == "Write it like app.bsky.feed.post")
        #expect(C.typedError(" xyz.statusphere.status ") == "")
        // What the list hides can't be typed in either.
        #expect(C.typedError("app.ethogram.entry") == "That's this app's own records, so it would count itself")
        #expect(C.typedError("app.bsky.actor.profile") == "There's one of those per account, so there's nothing to count")
        #expect(C.connectionBlocker(Self.config(["collection": "app.ethogram.entry", "metric": "count"])) == "Pick records from another app")
        #expect(C.readyConnection(Self.config(["collection": "app.bsky.actor.profile", "metric": "count"])) == nil)
    }

    // MARK: What it counts

    @Test func threeWaysInWords() {
        let posts = C.metricOptions(C.sourceOf("app.bsky.feed.post"))
        #expect(posts == [
            MetricOption(value: .count, title: "How many posts", description: "Each post counts once, on its day."),
            MetricOption(value: .distinct, title: "How many new ones",
                         description: "A value counts the first time it shows up, like a new language."),
            MetricOption(value: .sum, title: "A total", description: "Adds up a number in each post."),
        ])
        #expect(C.needsField(.distinct) && C.needsField(.sum) && !C.needsField(.count) && !C.needsField(nil))
        let plays = C.metricOptions(C.sourceOf("fm.teal.alpha.feed.play"))
        #expect(plays[1].description == "A value counts the first time it shows up, like a new artist.")
        #expect(plays[2].description == "Adds up a number in each play, like the seconds played.")
        let other = C.metricOptions(C.sourceOf("xyz.statusphere.status"))
        #expect(other[1].description == "A value counts the first time it shows up.")
        #expect(other[2].description == "Adds up a number in each record.")
        #expect(C.metricOptions(nil) == other)
        #expect(C.metricTitle(Self.posts) == "How many posts")
        #expect(C.metricTitle(Self.plays("distinct")) == "How many new ones" && C.metricTitle(Self.plays("sum")) == "A total")
        #expect(C.metricTitle(Self.config(["metric": "nonsense"])) == "How many records" && C.metricTitle(nil) == "How many records")
        #expect((posts + plays).allSatisfy { !($0.title + $0.description).contains(Self.emDash) })
        #expect(C.metrics.map(\.rawValue) == ["count", "distinct", "sum"])
    }

    static let sample = [
        SamplePath(path: "$type", preview: "fm.teal.alpha.feed.play"),
        SamplePath(path: "artists", preview: "[1]", array: true),
        SamplePath(path: "artists.artistName", preview: "Nick Drake"),
        SamplePath(path: "duration", preview: "245"),
        SamplePath(path: "playedTime", preview: "2026-10-18T19:02:00.000Z"),
        SamplePath(path: "createdAt", preview: "2026-10-18T19:02:05.000Z"),
        SamplePath(path: "trackName", preview: "A very long track name that goes on and on"),
        SamplePath(path: "empty", preview: ""),
    ]

    /// A connection stored with a play's old field opens on the path it reads,
    /// and opening it is no change (check-connection's "a play's old field is
    /// the path it meant"; 05 §2.22, §5.15).
    @Test func aPlaysOldFieldInTheForm() {
        let new = "fm.teal.feed.play", older = "fm.teal.alpha.feed.play"
        let raw: JSONObject = ["collection": .string(older), "metric": "distinct", "field": "artistName",
                               "dateField": "playedTime", "connectedAt": "2026-10-06T09:00:00.000Z"]
        let stored = Self.config(raw)
        let elsewhere = Self.config(raw.merging(["collection": "app.bsky.feed.post"]) { $1 })
        var draft = C.editableConnection(stored)
        #expect(draft.field == "artists.artistName" && draft.collection == older && draft.connectedAt == "2026-10-06T09:00:00.000Z")
        #expect(!C.definitionChanged(stored, draft))
        draft.field = "trackName"
        #expect(C.definitionChanged(stored, draft))
        #expect(C.editableConnection(elsewhere).field == "artistName")
        #expect(C.editableConnection(Self.config(["collection": .string(new), "metric": "count"])).field == nil)
        // Typed by hand, it is the path too.
        var typed = C.chooseSource(nil, new)
        typed.field = "artistName"
        #expect(C.chooseMetric(typed, .distinct).field == "artists.artistName")
        // What the settings say it reads.
        let row = C.summaryRows(stored, cal: Self.london, locale: Self.us)[2]
        #expect(row == SummaryRow(id: "field", title: "Reads", value: "artists.artistName"))
        #expect(C.summaryRows(elsewhere, cal: Self.london, locale: Self.us)[2].value == "artistName")
    }

    @Test func fieldsASampleOffers() {
        #expect(C.fieldChoices(Self.sample, .sum) == [FieldChoice(value: "duration", label: "duration", sub: "245")])
        let distinct = C.fieldChoices(Self.sample, .distinct)
        #expect(distinct.map(\.value) == ["artists.artistName", "duration", "trackName"])
        #expect(distinct[2].sub == "A very long track name …")
        #expect(C.fieldChoices(Self.sample, .distinct, max: 2).count == 2)
        #expect(C.dateChoices(Self.sample) == [FieldChoice(value: "createdAt", label: "createdAt"), FieldChoice(value: "playedTime", label: "playedTime")])
        #expect(C.isDateLike("2026-10-18T19:02:00Z") && !C.isDateLike("2026-10-18") && !C.isDateLike("245") && !C.isDateLike(nil))
        // Node: a count's fields skip only the lists and the type tags; what is a number.
        #expect(C.fieldChoices(Self.sample, .count).map(\.value)
            == ["artists.artistName", "duration", "playedTime", "createdAt", "trackName", "empty"])
        let numbers = ["-1", "2.50", "1.", ".5", "1e3", "+1", "- 1", "1.2.3", "٣", "007", "-"].map { SamplePath(path: "p\($0)", preview: $0) }
        #expect(C.fieldChoices(numbers, .sum).map(\.sub) == ["-1", "2.50", "007"])
        #expect(C.fieldChoices([SamplePath(path: "embed.$type", preview: "x"), SamplePath(path: "my$type", preview: "x")], .count).map(\.value) == ["my$type"])
        let dates = ["z", "b", "createdAt", "B", "a", "y", "x"].map { SamplePath(path: $0, preview: "2026-10-18T19:02") }
        #expect(C.dateChoices(dates).map(\.value) == ["createdAt", "a", "b", "B", "x", "y"])
        #expect(C.fieldChoices(nil, .sum) == [] && C.dateChoices(nil) == [])
    }

    // MARK: The draft

    @Test func aStoredConnectionAsTheFormEditsIt() {
        let fresh = C.editableConnection(nil)
        #expect(fresh.metric == .count && fresh.dateField == "createdAt" && fresh.filters == [] && fresh.collection == nil)
        #expect(C.editableConnection(Self.config(["collection": "app.bsky.feed.post"]))
            == ConnectionDraft(collection: "app.bsky.feed.post", metric: .count, dateField: "createdAt"))
        #expect(C.editableConnection(Self.plays).dateField == "playedTime")
        let stored = Self.config(["collection": "app.bsky.feed.post", "metric": "count",
                                  "filters": [["path": "embed.$type", "op": "eq", "equals": "app.bsky.embed.external"]],
                                  "connectedAt": "2026-10-06T09:00:00.000Z"])
        let ed = C.editableConnection(stored)
        #expect(!ed.filters[0].id.isEmpty && ed.filters[0].path == "embed.$type" && ed.connectedAt == stored.connectedAt)
        // Row ids never reach the record; editing again keeps them.
        #expect(Connections.cleanConnection(ed) == Connections.cleanConnection(stored))
        #expect(C.editableConnection(ed) == ed && C.editableConnection(ed.config) == ed)
        let two = C.editableConnection(Self.config(["collection": "a.b.c", "filters": [["path": "a"], ["path": "b"]]]))
        #expect(two.filters[0].id != two.filters[1].id)
    }

    /// Node: a metric and an operator a newer app wrote survive an edit.
    @Test func whatThisBuildDoesNotKnowIsKept() {
        let stored = Self.config(["collection": "a.b.c", "metric": "median", "field": "n",
                                  "filters": [["path": "n", "op": "startsWith", "equals": 5]]])
        let ed = C.editableConnection(stored)
        #expect(ed.metric == .count && ed.metricRaw == "median" && ed.filters[0].op == .eq && ed.filters[0].opRaw == "startsWith")
        #expect(!C.definitionChanged(stored, ed) && C.conditionWords(ed.filters[0]) == "")
        #expect(C.readyConnection(ed)?.raw == ["collection": "a.b.c", "metric": "median", "field": "n",
                                               "filters": [["path": "n", "op": "startsWith", "equals": "5"]]])
    }

    @Test func sourceMetricAndConditions() {
        var c = C.chooseSource(nil, "fm.teal.alpha.feed.play")
        #expect(c.collection == "fm.teal.alpha.feed.play" && c.dateField == "playedTime")
        c = C.chooseMetric(c, .distinct)
        c.field = "artists.artistName"
        c = C.addCondition(c)
        c = C.updateCondition(c, id: c.filters[0].id, path: "trackName", op: .contains, equals: "Live")
        #expect(c.filters.count == 1 && c.filters[0].path == "trackName" && c.filters[0].op == .contains && c.filters[0].equals == "Live")
        let back = C.chooseSource(c, "app.bsky.feed.post")
        #expect(back.dateField == "createdAt" && back.field == nil && back.filters == [] && back.metric == .distinct)
        var custom = c
        custom.dateField = "endedAt"
        #expect(C.chooseSource(custom, "app.bsky.feed.post").dateField == "endedAt")
        #expect(C.chooseSource(c, "fm.teal.alpha.feed.play") == c)
        #expect(C.chooseMetric(c, .count).field == nil && C.chooseMetric(c, .sum).field == "artists.artistName")
        let nonsense = C.chooseMetric(c, ConnectionMetric(rawValue: "nonsense"))
        #expect(nonsense.metric == .count && nonsense.field == nil)
        let two = C.addCondition(c)
        let gone = C.removeCondition(two, id: two.filters[0].id)
        #expect(gone.filters.map(\.id) == [two.filters[1].id])
        #expect(C.updateCondition(two, id: "nobody", path: "x") == two && C.removeCondition(two, id: "nobody") == two)
        // Only what the patch names changes.
        #expect(C.updateCondition(c, id: c.filters[0].id, op: .absent).filters[0].equals == "Live")
    }

    // MARK: What stops a save

    @Test func whatStopsASave() {
        #expect(C.connectionBlocker(nil) == "" && C.readyConnection(nil) == nil)
        #expect(C.connectionBlocker(Self.config(["metric": "count"])) == "Pick where it counts from")
        #expect(C.connectionBlocker(Self.config(["collection": "posts"])) == "Name the records like app.bsky.feed.post")
        #expect(C.connectionBlocker(Self.posts) == "")
        #expect(C.connectionBlocker(Self.plays("distinct")) == "Choose the field it reads")
        #expect(C.connectionBlocker(Self.plays("sum", " ")) == "Choose the field it reads")
        #expect(C.connectionBlocker(Self.plays("distinct", "artists.artistName")) == "")
        let when = { (f: JSONValue) in C.connectionBlocker(Self.config(["collection": "app.bsky.feed.post", "filters": [f]])) }
        #expect(when(["path": "", "op": "eq", "equals": ""]) == "")
        #expect(when(["path": "langs", "op": "eq", "equals": ""]) == "Finish or remove the condition")
        #expect(when(["path": "reply", "op": "absent"]) == "")
        #expect(C.conditionError(ConditionRow(id: "a", equals: "en")) == "Name the field this checks")
        #expect(C.conditionError(ConditionRow(id: "a", path: "langs", op: .contains)) == "Give it a value to match")
        #expect(C.conditionError(ConditionRow(id: "a", path: "langs", op: .exists)) == "")
        #expect(C.conditionError(ConditionRow(id: "a")) == "" && C.conditionError(nil) == "")
        #expect(C.readyConnection(Self.config(["collection": "app.bsky.feed.post", "metric": "sum"])) == nil)
        #expect(C.readyConnection(Self.config(["collection": "app.bsky.feed.post", "metric": "count", "dateField": "createdAt",
                                               "filters": []]))?.raw == ["collection": "app.bsky.feed.post", "metric": "count"])
        // The empty draft New tracker starts from.
        #expect(C.connectionBlocker(ConnectionDraft()) == "Pick where it counts from")
    }

    @Test func conditionsAndTheDisclosureInWords() {
        let words = { (f: JSONObject) in C.conditionWords(ConnectionFilter(raw: f)) }
        #expect(words(["path": "embed.$type", "op": "eq", "equals": "app.bsky.embed.external"]) == "embed.$type is app.bsky.embed.external")
        #expect(words(["path": "reply", "op": "absent"]) == "reply is empty")
        #expect(words(["path": "", "op": "eq", "equals": "x"]) == "" && C.conditionWords(nil) == "")
        #expect(words(["path": "langs"]) == "langs is")
        let meta = { (c: JSONObject) in C.refineMeta(Self.config(c)) }
        #expect(meta(["collection": "app.bsky.feed.post", "filters": []]) == "None")
        #expect(meta(["collection": "app.bsky.feed.post", "filters": [["path": "langs"], ["path": ""]]]) == "1 condition")
        #expect(meta(["collection": "app.bsky.feed.post", "dateField": "indexedAt", "filters": [["path": "a"], ["path": "b"]]])
            == "2 conditions · indexedAt")
        #expect(meta(["collection": "fm.teal.alpha.feed.play", "dateField": "playedTime"]) == "None")
        #expect(C.refineMeta(nil) == "None")
        // Node: against another source's own date.
        #expect(C.refineMeta(Self.config(["dateField": "playedTime"]), C.sourceOf("app.bsky.feed.post")) == "playedTime")
    }

    // MARK: The name and the unit follow the source until typed

    /// The part of 05's `TrackerDraft` (K2.5) `withSource` reads.
    struct Draft: ConnectableDraft, Equatable {
        var name = ""
        var connectionUnit: String?
        var connection: ConnectionConfig?
    }

    @Test func aDraftFollowsItsSource() {
        // `pickKind(EMPTY_DRAFT, 'auto')`: a count with nowhere to count from.
        let auto = Draft(connection: Self.config(["metric": "count", "dateField": "createdAt"]))
        var d = C.withSource(auto, "app.bsky.feed.post")
        #expect(d.name == "Bluesky posts" && d.connectionUnit == "posts" && d.connection?.collection == "app.bsky.feed.post")
        d = C.withSource(d, "fm.teal.alpha.feed.play")
        #expect(d.name == "teal.fm plays" && d.connectionUnit == "plays" && d.connection?.dateField == "playedTime")
        // The collection teal.fm writes now fills in the same.
        let newer = C.withSource(C.withSource(auto, "app.bsky.feed.post"), "fm.teal.feed.play")
        #expect(newer.name == "teal.fm plays" && newer.connectionUnit == "plays"
            && newer.connection?.collection == "fm.teal.feed.play" && newer.connection?.dateField == "playedTime")
        d.name = "Songs"
        d = C.withSource(d, "app.bsky.feed.like")
        #expect(d.name == "Songs" && d.connectionUnit == "likes")
        d = C.withSource(d, "xyz.statusphere.status")
        #expect(d.name == "Songs" && d.connectionUnit == "")
        var m = C.withMetric(C.withSource(auto, "fm.teal.alpha.feed.play"), .distinct)
        #expect(m.connection?.metric == .distinct && m.connectionUnit == "")
        m.connectionUnit = "artists"
        m = C.withMetric(m, .sum)
        #expect(m.connectionUnit == "artists")
        m.connectionUnit = ""
        m = C.withMetric(m, .count)
        #expect(m.connectionUnit == "plays")
        // Node: an unknown source fills nothing in, and an absent unit stays absent.
        #expect(C.withSource(auto, "xyz.statusphere.status").connectionUnit == nil && C.withSource(auto, "xyz.statusphere.status").name == "")
        #expect(C.withSource(Draft(name: " "), "app.bsky.feed.post").name == "Bluesky posts")
    }

    @Test func theUnitAndTheNameToSuggest() {
        let distinct = Self.config(["collection": "app.bsky.feed.post", "metric": "distinct"])
        #expect(C.followUnit("", before: nil, after: Self.posts) == "posts")
        #expect(C.followUnit("posts", before: Self.posts, after: Self.plays) == "plays")
        #expect(C.followUnit("posts", before: Self.posts, after: distinct) == "")
        #expect(C.followUnit("", before: distinct, after: Self.posts) == "posts")
        #expect(C.followUnit("links", before: Self.posts, after: Self.plays) == "links")
        #expect(C.followUnit(nil, before: nil, after: nil) == "")
        let name = { (c: String) in C.namePlaceholderFor(Self.config(["collection": .string(c)])) }
        #expect(C.namePlaceholderFor(Self.posts) == "Bluesky posts" && name("xyz.statusphere.status") == "Status")
        #expect(C.namePlaceholderFor(nil) == "Posts" && name("not") == "Posts")
        #expect(name("buzz.bookhive.book") == "Bookhive books" && name("social.popfeed.feed.log") == "Popfeed diary")
        // `ConnectionFields.jsx#autoUnitHint` (Node).
        #expect(C.autoUnitHint(Self.posts) == "posts" && C.autoUnitHint(distinct) == "" && C.autoUnitHint(nil) == "records")
    }

    // MARK: The preview

    @Test func thePreviewsFigures() throws {
        #expect(C.previewFacts(nil, now: Self.now, cal: Self.london) == nil)
        let day = { (off: Int, h: Int) -> JSONValue in ["text": "x", "createdAt": .string(Self.iso(2026, 9, 18 - off, h))] }
        let posts = [day(0, 12), day(0, 9), day(0, 8), day(1, 12), day(3, 12), day(3, 12), day(10, 12), day(40, 12)]
        let res = ConnectionPreview(records: posts.count, entries: Connections.deriveEntries(posts, connection: Self.posts, cal: Self.london),
                                    capped: false)
        #expect(C.previewFacts(res, now: Self.now, cal: Self.london) == PreviewFacts(
            records: 8, capped: false, days: 5, total: 8, past: 4, today: 3, last7: [nil, nil, nil, 2, nil, 1, 3],
            dates: ["2026-10-12", "2026-10-13", "2026-10-14", "2026-10-15", "2026-10-16", "2026-10-17", "2026-10-18"],
            firstDate: "2026-09-08"))
        #expect(C.previewFacts(res, connectedAt: Self.iso(2026, 9, 15, 9), now: Self.now, cal: Self.london)?.past == 2)
        let scaled = C.previewFacts(ConnectionPreview(records: 1, entries: [ConnectionTests.entry("2026-10-18", 25)], capped: true),
                                    scale: 1, now: Self.now, cal: Self.london)
        #expect(scaled?.today == 2.5 && scaled?.total == 2.5 && scaled?.capped == true)
        let none = C.previewFacts(ConnectionPreview(records: 0, entries: [], capped: false), now: Self.now, cal: Self.london)
        #expect(none?.days == 0 && none?.today == nil && none?.firstDate == "")
    }

    static let facts = PreviewFacts(records: 8, days: 5, total: 8, past: 4, today: 3)

    static func words(_ change: (inout PreviewFacts) -> Void = { _ in }, _ connection: ConnectionConfig = posts, unit: String = "",
                      connectedAt: String? = nil, backfilledAt: String? = nil, changed: Bool = false, counted: Bool = false) -> PreviewWords {
        var f = facts
        change(&f)
        return C.previewWords(f, connection: connection, unit: unit, connectedAt: connectedAt, backfilledAt: backfilledAt,
                              changed: changed, counted: counted, cal: london, locale: us)
    }

    @Test func thePreviewInWords() {
        #expect(Self.words(unit: "posts") == PreviewWords(
            headline: "8 posts on 5 days", today: "Today: 3 posts.",
            past: "4 of those days are before today, so they come in only if you bring in past history."))
        #expect(Self.words(unit: "kg").today == "Today: 3 posts.")
        #expect(Self.words({ $0.past = 5 }).past == "All of those days are before today, so they come in only if you bring in past history.")
        #expect(Self.words({ $0.days = 1; $0.past = 1 }).past
            == "That day is before today, so it comes in only if you bring in past history.")
        let nothing = Self.words({ $0.past = 0; $0.today = nil })
        #expect(nothing.past == "" && nothing.today == "Today: none yet.")
        #expect(Self.words({ $0.past = 1 }).past == "1 of those days is before today, so it comes in only if you bring in past history.")
        #expect(Self.words({ $0.capped = true; $0.records = 4000 }).capped == "It read your latest 4,000 posts. Older ones aren't counted.")
        let artists = Self.words({ $0.total = 57 }, Self.plays("distinct", "artists.artistName"), unit: "artists")
        #expect(artists.headline == "57 different values over 5 days" && artists.today == "Today: 3 artists.")
        #expect(Self.words({ $0.total = 1; $0.days = 1 }, Self.plays("distinct", "artists.artistName")).headline == "1 different value over 1 day")
        #expect(Self.words({ $0.total = 1234.5 }, Self.plays("sum", "duration"), unit: "seconds").headline == "1,234.5 seconds in all, over 5 days")
        #expect(C.previewWords(nil, connection: Self.posts, cal: Self.london, locale: Self.us) == PreviewWords())
    }

    @Test func aPreviewOfNothing() {
        #expect(Self.words({ $0.records = 0; $0.days = 0 })
            == PreviewWords(headline: "No posts in your account yet", today: "It starts counting with the next one.", empty: true))
        var filtered = Self.posts
        filtered.raw["filters"] = [["path": "langs", "op": "eq", "equals": "fr"]]
        #expect(Self.words({ $0.days = 0 }, filtered)
            == PreviewWords(headline: "None of your 8 posts count", today: "Check the conditions, or the field it reads.", empty: true))
        // Node.
        #expect(Self.words({ $0.days = 0 }, Self.plays("sum", "x")).today == "Check the field it reads.")
        #expect(Self.words({ $0.days = 0 }).today == "Check the date field.")
    }

    @Test func thePastOnceItIsConnected() {
        let oct6 = Self.iso(2026, 9, 6, 9), oct7 = Self.iso(2026, 9, 7, 9)
        #expect(Self.words({ $0.past = 2 }, connectedAt: oct6).past
            == "2 of those days are before it was connected on Oct 6, so they come in only if you bring in past history.")
        #expect(Self.words({ $0.past = 2 }, connectedAt: oct6, backfilledAt: oct7).past
            == "2 of those days are before it was connected on Oct 6. They were brought in on Oct 7.")
        #expect(Self.words({ $0.past = 1 }, connectedAt: oct6, backfilledAt: oct7).past
            == "1 of those days is before it was connected on Oct 6. It was brought in on Oct 7.")
        // Brought in, then counted another way: those days hold the old count.
        let changed = Self.words({ $0.past = 2 }, connectedAt: oct6, backfilledAt: oct7, changed: true)
        #expect(changed.past == "" && changed.headline == "8 posts on 5 days")
        #expect(Self.words({ $0.past = 2 }, connectedAt: oct6, changed: true).past.hasSuffix("only if you bring in past history."))
        // Connecting again: some of those days are already counted.
        let again = Self.words(counted: true)
        #expect(again.past == "" && again.today == "Today: 3 posts.")
    }

    @Test func theSevenBarsInWords() {
        let bars = { (dates: [String], last7: [Double?]) in PreviewFacts(records: 1, days: 1, total: 1, last7: last7, dates: dates) }
        let two = ["2026-10-17", "2026-10-18"]
        #expect(C.last7Label(bars(two, [nil, 2]), locale: Self.us) == "Last 7 days: 2026-10-17: none, 2026-10-18: 2")
        #expect(C.last7Label(bars(two, [1, 2]), connection: Self.posts, locale: Self.us)
            == "Last 7 days: 2026-10-17: 1 post, 2026-10-18: 2 posts")
        #expect(C.last7Label(bars(["2026-10-18"], [245]), connection: Self.plays("sum", "duration"), unit: "seconds", locale: Self.us)
            == "Last 7 days: 2026-10-18: 245 seconds")
        let dates = Dates(cal: Self.london, words: DateWords(locale: Self.us, cal: Self.london))
        #expect(C.last7Label(bars(two, [1, nil]), dayName: { dates.dayName($0) }, connection: Self.posts, locale: Self.us)
            == "Last 7 days: Sat 17: 1 post, Sun 18: none")
        #expect(C.last7Label(nil, locale: Self.us) == "")
    }

    // MARK: A tracker's settings

    @Test func theConnectedSummary() {
        let rows = { (c: JSONObject?) in C.summaryRows(c.map(Self.config), cal: Self.london, locale: Self.us) }
        let songs = rows(["collection": "fm.teal.alpha.feed.play", "metric": "distinct", "field": "artists.artistName", "dateField": "playedTime",
                          "filters": [["path": "trackName", "op": "contains", "equals": "Live"]], "connectedAt": "2026-10-06T09:00:00.000Z"])
        #expect(songs == [
            SummaryRow(id: "source", title: "Counts", value: "teal.fm plays"),
            SummaryRow(id: "metric", title: "As", value: "How many new ones"),
            SummaryRow(id: "field", title: "Reads", value: "artists.artistName"),
            SummaryRow(id: "filters", title: "Only when", value: "trackName contains Live"),
            SummaryRow(id: "since", title: "Since", value: "Oct 6"),
            SummaryRow(id: "past", title: "The days before", value: "Not brought in"),
        ])
        let odd = rows(["collection": "app.bsky.feed.post", "metric": "count", "dateField": "indexedAt", "connectedAt": "2026-10-06T09:00:00.000Z"])
        #expect(odd.first { $0.id == "date" } == SummaryRow(id: "date", title: "Day from", value: "indexedAt") && odd[1].value == "How many posts")
        let plain = rows(["collection": "app.bsky.feed.post", "metric": "count", "connectedAt": "2026-10-06T09:00:00.000Z",
                          "backfilledAt": "2026-10-07T09:00:00.000Z"])
        #expect(plain.map(\.id) == ["source", "metric", "since", "past"] && plain[3].value == "Brought in Oct 7")
        #expect(rows(nil) == [] && rows(["metric": "count"]) == [])
        // Node: two conditions, one unknown; no date it was connected.
        let two = rows(["collection": "app.bsky.feed.post", "filters": [["path": "a", "equals": "b"], ["path": "c", "op": "exists"], ["path": "d", "op": "odd"]]])
        #expect(two.map(\.value) == ["Bluesky posts", "How many posts", "a is b; c exists", "It was connected", "Not brought in"])
    }

    /// "From 1 Dec", of the days a part import brought in.
    @Test func aPastBroughtInInPart() {
        let plays: JSONObject = ["collection": "fm.teal.feed.play", "metric": "count", "dateField": "playedTime",
                                 "connectedAt": "2026-12-31T18:00:00.000Z"]
        func day(_ date: String, _ more: JSONObject = ["backfill": true]) -> EntryRef {
            StoreVectors.row("entry", date, more.merging(["date": .string(date), "value": 3, "auto": true]) { held, _ in held })
        }
        let entries = [day("2026-12-31", [:]), day("2026-12-12"), day("2026-12-01"), day("2026-12-20")]
        #expect(C.pastFrom(Self.config(plays), entries) == "2026-12-01")
        #expect(C.pastFrom(Self.config(plays), [day("2026-12-31", [:])]).isEmpty)
        #expect(C.pastFrom(Self.config(plays), [day("2026-11-02", ["backfill": true, "auto": false])]).isEmpty, "edited by hand, it isn't its doing")
        let whole = plays.merging(["backfilledAt": "2026-12-31T18:05:00.000Z"]) { $1 }
        #expect(C.pastFrom(Self.config(whole), entries).isEmpty && C.pastFrom(nil as ConnectionConfig?, entries).isEmpty)
        func past(_ c: JSONObject, _ from: String) -> String? {
            C.summaryRows(Self.config(c), pastFrom: from, cal: Self.london, locale: Self.us).last?.value
        }
        #expect(past(plays, "2026-12-01") == "From Dec 1" && past(plays, "") == "Not brought in")
        #expect(past(whole, "2026-12-01") == "Brought in Dec 31", "the whole past wins")
    }

    @Test func aNewSourceIsAChange() {
        let c = { (s: String) in Self.config(["collection": .string(s)]) }
        #expect(C.changesSource(c("a.b.c"), c("a.b.d")) && !C.changesSource(c("a.b.c"), c(" a.b.c ")) && !C.changesSource(nil, c("a.b.c")))
        #expect(C.connectedDay(Self.config(["connectedAt": .string(Self.iso(2026, 9, 6, 9))]), cal: Self.london) == "2026-10-06")
        #expect(C.connectedDay(nil, cal: Self.london) == "" && C.connectedDay(Self.posts, cal: Self.london) == "")
    }

    static func tracker(_ input: String) -> TrackerRef { ConnectionTests.tracker(["name": "X", "inputMethod": .string(input)]) }

    static func entry(_ date: JSONValue) -> EntryRef {
        EntryRef(uri: "at://did:plc:x/app.ethogram.entry/e", rkey: "e", collection: "app.ethogram.entry",
                 value: ["date": date, "value": 1, "auto": true])
    }

    @Test func whereItCanBeConnected() {
        #expect(C.connectOffer(Self.tracker("counter"), 0) == ConnectOffer(can: true, why: ""))
        #expect(C.connectOffer(Self.tracker("value"), 7) == ConnectOffer(can: false, why: "logged"))
        #expect(C.connectOffer(Self.tracker("rating"), 0) == ConnectOffer(can: false, why: "rating"))
        #expect(C.connectOffer(Self.tracker("value"), 7, handCount: 0) == ConnectOffer(can: true, why: "again"))
        #expect(C.connectOffer(Self.tracker("value"), 7, handCount: 1) == ConnectOffer(can: false, why: "logged"))
        #expect(C.connectOffer(Self.tracker("rating"), 7, handCount: 0) == ConnectOffer(can: false, why: "rating"))
        #expect(C.connectOffer(nil) == ConnectOffer(can: true, why: ""))
        #expect(C.sourceLocked(3) && !C.sourceLocked(0) && !C.sourceLocked())
    }

    static let connectedOct6 = config(["collection": "app.bsky.feed.post", "metric": "count", "connectedAt": .string(iso(2026, 9, 6, 9))])

    @Test func theDaysAndThePrecisionASaveKeeps() {
        let days = [Self.entry("2026-09-30"), Self.entry("2026-10-05"), Self.entry("2026-10-06"), Self.entry("2026-10-18")]
        let kept = { (entries: [EntryRef]?, c: ConnectionConfig?) in C.keptDays(entries, c, now: Self.now, cal: Self.london) }
        #expect(kept(days, Self.connectedOct6) == 2 && kept(days, nil) == 3)
        #expect(kept([], Self.connectedOct6) == 0 && kept(nil, nil) == 0)
        #expect(kept([Self.entry(.null), Self.entry("")], nil) == 0)
        #expect(C.shapeScale(.sum, 2) == 2 && C.shapeScale(.count, 2) == 0 && C.shapeScale(.distinct, 3) == 0)
        #expect(C.shapeScale(.sum, 2, storedScale: 0, kept: 4) == 0 && C.shapeScale(.count, 0, storedScale: 2, kept: 1) == 2)
        #expect(C.shapeScale(.sum, 1, storedScale: 0, kept: 0) == 1 && C.shapeScale(.sum, -1) == 0)
    }

    @Test func whatCountsDifferently() {
        let at = Self.connectedOct6
        #expect(C.metricChanged(at, Self.config(at.raw.merging(["metric": "sum", "field": "x"]) { $1 })))
        #expect(!C.metricChanged(at, Self.config(at.raw.merging(["filters": []]) { $1 })))
        #expect(!C.metricChanged(nil, Self.config(["metric": "sum"])) && !C.metricChanged(at, nil))
        #expect(!C.metricChanged(Self.config(["collection": "a.b.c"]), Self.config(["collection": "a.b.c", "metric": "count"])))
        let stored = Self.config(["collection": "app.bsky.feed.post", "metric": "count", "connectedAt": "2026-10-06T09:00:00.000Z"])
        var draft = C.editableConnection(stored)
        #expect(!C.definitionChanged(stored, draft))
        draft.filters = [ConditionRow(id: "a")]
        #expect(!C.definitionChanged(stored, draft))
        draft.filters = [ConditionRow(id: "a", path: "embed.$type", equals: "app.bsky.embed.external")]
        #expect(C.definitionChanged(stored, draft))
        #expect(C.definitionChanged(nil, Self.config(["collection": "app.bsky.feed.post"])) && !C.definitionChanged(nil, Self.config(["metric": "count"])))
    }

    @Test func whatASaveRecounts() {
        let stored = Self.config(["collection": "app.bsky.feed.post", "metric": "count", "connectedAt": "2026-10-06T09:00:00.000Z"])
        let langs: JSONObject = ["collection": "app.bsky.feed.post", "metric": "distinct", "field": "langs"]
        let words = { (a: ConnectionConfig?, b: JSONObject) in C.recountWords(a, Self.config(b), cal: Self.london, locale: Self.us) }
        #expect(words(stored, langs) == "Saving counts the days since Oct 6 again, the new way.")
        var imported = stored
        imported.backfilledAt = "2026-10-07T09:00:00.000Z"
        #expect(words(imported, langs) == "Saving counts the days since Oct 6 again, the new way. The days brought in before that keep the old count unless you bring them in again.")
        #expect(C.recountWords(stored, C.editableConnection(stored), cal: Self.london, locale: Self.us) == "")
        #expect(words(stored, ["collection": "app.bsky.feed.like", "metric": "count"]) == "" && words(nil, langs) == "")
        #expect(words(Self.posts, langs) == "Saving counts the days since it was connected again, the new way.")
    }

    @Test func theCheckinsThatStopAsking() {
        #expect(C.checkinStopWords(["Morning"]) == "The Morning check-in stops asking for it.")
        #expect(C.checkinStopWords(["Morning check-in", "Evening"]) == "The Morning and Evening check-ins stop asking for it.")
        #expect(C.checkinStopWords([]) == "" && C.checkinStopWords(nil) == "")
        // Node.
        #expect(C.checkinStopWords(["A", " B  CheckIn ", "check-in", "Check-ins"]) == "The A, B and Check-ins check-ins stop asking for it.")
        #expect(C.checkinStopWords(["My\u{A0}CHECK-IN", ""]) == "The My check-in stops asking for it.")
    }

    @Test func theHonestLine() {
        #expect(C.honesty == "It reads your own public records and catches up each time you open the app, not in the background.")
    }
}
