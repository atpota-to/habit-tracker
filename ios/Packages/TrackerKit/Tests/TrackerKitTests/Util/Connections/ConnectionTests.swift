// Connections: `src/utils/connection.js` (docs/ios/port/05-utils-trackers.md
// §2.21, vectors §5.15; scripts/check-connection.mjs,
// check-social-models.mjs' "connection · the preview" and check-library.mjs'
// two connection groups). Europe/London and en_US unless a row says Los
// Angeles, as check-library pins. The rows marked Node were printed by Node 22
// from the web module as it is, with TZ set to the zone.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ConnectionTests {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let losAngeles = JSCalendar(timeZone: TimeZone(identifier: "America/Los_Angeles")!)
    static let post = "app.bsky.feed.post"
    static let play = "fm.teal.alpha.feed.play"
    /// The collection teal.fm's scrobblers write now; `play` is the older one.
    static let stablePlay = "fm.teal.feed.play"
    static let bookhive = "buzz.bookhive.book"
    static let popfeed = "social.popfeed.feed.log"

    /// `new Date(y, m0, d, h, mi)` in London, and as an ISO string.
    static func D(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date { london.make(y, m0, d, h, mi) }
    static func iso(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 12, _ mi: Int = 0) -> String { ISOTime.string(D(y, m0, d, h, mi)) }

    static func config(_ raw: JSONObject) -> ConnectionConfig { ConnectionConfig(raw: raw) }

    static func tracker(_ value: JSONObject, substrate: String = "number") -> TrackerRef {
        TrackerRef(uri: "at://did:plc:x/app.ethogram.\(substrate)/t", rkey: "t",
                   collection: "app.ethogram.\(substrate)", value: value)
    }

    /// The entries as `[[date, value]]`, the shape the bench compares.
    static func pairs(_ entries: [SyntheticEntry]) -> [String] { entries.map { "\($0.date) \($0.value)" } }

    /// 14's `LIBRARIES[id].connection` (`utils/library.js`), as literals.
    static let books = config(["collection": "buzz.bookhive.book", "metric": "count", "dateField": "finishedAt",
                               "filters": [["path": "status", "op": "eq", "equals": "buzz.bookhive.defs#finished"]]])
    static let films = config(["collection": "social.popfeed.feed.log", "metric": "count", "dateField": "experiencedOn",
                               "filters": [["path": "creativeWorkType", "op": "eq", "equals": "movie"]]])

    // MARK: The apps we can name

    @Test func theKnownSources() {
        #expect(Connections.knownSources.count == 10)
        #expect(Connections.knownSources.map(\.collection) == [
            "app.bsky.feed.post", "fm.teal.feed.play", "fm.teal.alpha.feed.play", "app.bsky.feed.like",
            "app.bsky.feed.repost", "app.bsky.graph.follow", "buzz.bookhive.book", "social.popfeed.feed.log",
            "app.rocksky.scrobble", "network.cosmik.card",
        ])
        #expect(Connections.knownSources.map { "\($0.name)|\($0.one)|\($0.many)|\($0.about)|\($0.dateField)" } == [
            "Bluesky posts|post|posts|Each post you write|createdAt",
            "teal.fm plays|play|plays|Each song you play|playedTime",
            "teal.fm plays|play|plays|Each song you play, in the older collection|playedTime",
            "Bluesky likes|like|likes|Each post you like|createdAt",
            "Bluesky reposts|repost|reposts|Each post you repost|createdAt",
            "Bluesky follows|follow|follows|Each account you follow|createdAt",
            "Bookhive books|book|books|Each book on your Bookhive shelf|finishedAt",
            "Popfeed diary|entry|entries|Each film, show or book in your Popfeed diary|experiencedOn",
            "Rocksky scrobbles|scrobble|scrobbles|Each song Rocksky scrobbled|createdAt",
            "Semble cards|card|cards|Each link or note you save in Semble|createdAt",
        ])
        #expect(Connections.knownSource(" app.bsky.feed.post ")?.name == "Bluesky posts")
        #expect(Connections.knownSource("xyz.statusphere.status") == nil && Connections.knownSource(nil) == nil)
    }

    @Test func usualDateFields() {
        #expect(Connections.usualDateField(Self.play) == "playedTime")
        #expect(Connections.usualDateField(Self.stablePlay) == "playedTime")
        #expect(Connections.usualDateField(" fm.teal.feed.play ") == "playedTime")
        #expect(Connections.usualDateField("xyz.statusphere.status") == "createdAt")
        #expect(Connections.usualDateField(Self.bookhive) == "finishedAt")
        #expect(Connections.usualDateField(Self.popfeed) == "experiencedOn")
        #expect(Connections.usualDateField(" buzz.bookhive.book ") == "finishedAt")
        #expect(Connections.usualDateField(nil) == "createdAt")
    }

    @Test func theConditionOperators() {
        #expect(ConnectionFilterOp.allCases.map { "\($0.rawValue) \($0.label) \($0.needsValue)" } == [
            "eq is true", "neq is not true", "contains contains true", "exists exists false", "absent is empty false",
        ])
    }

    // MARK: A connected tracker

    @Test func connectedOrNot() {
        #expect(Connections.hasConnection(Self.tracker(["connection": ["collection": "a.b.c"]])))
        #expect(Connections.hasConnection(Self.tracker(["connection": ["collection": "a.b.c"]], substrate: "list")))
        #expect(!Connections.hasConnection(Self.tracker(["connection": ["collection": ""]])))
        #expect(!Connections.hasConnection(Self.tracker(["connection": ["metric": "count"]])))
        #expect(!Connections.hasConnection(Self.tracker(["connection": .null])))
        #expect(!Connections.hasConnection(Self.tracker([:])) && !Connections.hasConnection(nil))
        #expect(Connections.hasConnection(value: ["connection": ["collection": "a.b.c"]]) && !Connections.hasConnection(value: nil))
    }

    /// 05 §3.3a's `logsItself` rows (C-8, C-214), over the link in force.
    @Test func logsItselfWhenItsLinkReads() {
        let link = { (direction: String) in HealthLink(raw: ["metric": "steps", "direction": .string(direction)]) }
        let steps = Self.tracker(["unit": "steps"])
        #expect(!Connections.logsItself(steps, link: nil) && !Connections.logsItself(nil, link: link("read")))
        #expect(Connections.logsItself(steps, link: link("read")) && Connections.logsItself(steps, link: link("both")))
        #expect(!Connections.logsItself(steps, link: link("write")) && !Connections.logsItself(steps, link: link("sideways")))
        #expect(Connections.logsItself(Self.tracker(["connection": ["collection": "a.b.c"]]), link: nil))
        // A workout's link fills it in, but it is still logged by hand.
        let run = Self.tracker(["entryMode": "workout", "sport": "run", "fields": []], substrate: "dataset")
        #expect(!Connections.logsItself(run, link: link("read")) && !Connections.logsItself(run, link: link("both")))
        // A plain form is no workout.
        #expect(Connections.logsItself(Self.tracker(["fields": []], substrate: "dataset"), link: link("read")))
    }

    /// The same rows by the record and this device's entry (25 §9.4).
    @Test func logsItselfByThisDevicesLink() {
        let steps = Self.tracker(["unit": "steps", "health": ["metric": "steps", "direction": "read"]])
        #expect(Connections.logsItself(steps, device: nil))
        #expect(Connections.logsItself(steps, device: HealthDeviceEntry(syncHere: true, metric: "steps")))
        // A sensitive type's link is only here.
        let mood = Self.tracker(["inputMethod": "rating"])
        let held = HealthDeviceEntry(syncHere: true, metric: "stateOfMind",
                                     localLink: ["metric": "stateOfMind", "direction": "read"])
        #expect(!Connections.logsItself(mood, device: nil) && Connections.logsItself(mood, device: held))
        #expect(!Connections.logsItself(Self.tracker(["health": ["metric": "water", "direction": "write"]]), device: nil))
        let run = Self.tracker(["entryMode": "workout", "sport": "run", "fields": [],
                                "health": ["metric": "workout", "direction": "read"]], substrate: "dataset")
        #expect(!Connections.logsItself(run, device: HealthDeviceEntry(syncHere: true, metric: "workout")))
        #expect(!Connections.logsItself(nil, device: held))
    }

    @Test func aConnectedCountReadsInItsOwnWords() {
        let posts = Self.tracker(["unit": "posts", "connection": ["collection": "app.bsky.feed.post", "metric": "count"]])
        #expect(Connections.unitFor(posts, 1) == "post")
        #expect(Connections.unitFor(posts, 2) == "posts" && Connections.unitFor(posts, 0) == "posts")
        #expect(Connections.unitFor(Self.tracker(["unit": "kg"]), 1) == "kg")
        let artists = Self.tracker(["unit": "artists", "connection": ["collection": "fm.teal.alpha.feed.play", "metric": "distinct"]])
        #expect(Connections.unitFor(artists, 1) == "artists")
        // Popfeed's plural is "entries"; a Films tracker's own unit is "films".
        let books = Self.tracker(["unit": "books", "connection": Self.books.json])
        let films = Self.tracker(["unit": "films", "connection": Self.films.json])
        #expect(Connections.unitFor(books, 1) == "book" && Connections.unitFor(books, 2) == "books")
        #expect(Connections.unitFor(films, 1) == "film" && Connections.unitFor(films, 2) == "films")
        // Every other unit the app writes on a tracker it suggests or offers as an idea.
        for (source, many, one) in [("app.rocksky.scrobble", "plays", "play"), ("social.popfeed.feed.log", "episodes", "episode"),
                                    ("network.cosmik.card", "links", "link"), ("site.standard.document", "articles", "article"),
                                    ("app.bsky.feed.post", "replies", "reply")] {
            let t = Self.tracker(["unit": .string(many), "connection": ["collection": .string(source), "metric": "count"]])
            #expect(Connections.unitFor(t, 1) == one && Connections.unitFor(t, 2) == many)
        }
        let typed = Self.tracker(["unit": "shows", "connection": ["collection": "site.standard.document", "metric": "count"]])
        #expect(Connections.unitFor(typed, 1) == "shows", "a unit of your own is your word")
        // Node: an app we don't know counts records; no metric is a count.
        let records = Self.tracker(["unit": "records", "connection": ["collection": "xyz.statusphere.status"]])
        #expect(Connections.unitFor(records, 1) == "record" && Connections.unitFor(records, 1.5) == "records")
        #expect(Connections.unitFor(records, nil) == "records" && Connections.unitFor(nil, 1) == "")
        #expect(Connections.unitFor(Self.tracker(["connection": ["collection": "app.bsky.feed.post"]]), 1) == "")
    }

    @Test func whatCountsRecords() {
        let counts = { (c: JSONObject) in Connections.countsRecords(Self.tracker(["connection": .object(c)])) }
        #expect(counts(["collection": "app.bsky.feed.post", "metric": "count"]))
        #expect(counts(["collection": "a.b.c", "metric": "distinct"]))
        #expect(!counts(["collection": "a.b.c", "metric": "sum"]))
        #expect(counts(["collection": "a.b.c"]) && !counts(["metric": "count"]))
        #expect(!Connections.countsRecords(Self.tracker([:])) && !Connections.countsRecords(nil))
    }

    // MARK: Reading a record (Node)

    @Test func dotPaths() {
        let rec: JSONValue = ["a": ["b": ["c": 5]], "langs": ["en", "fr"], "text": "héy🙂", "": ["x": 1], "n": .null]
        #expect(Connections.getByPath(rec, "a.b.c") == 5)
        #expect(Connections.getByPath(rec, "a.b") == ["c": 5])
        #expect(Connections.getByPath(rec, "langs.0") == "en" && Connections.getByPath(rec, "langs.1") == "fr")
        #expect(Connections.getByPath(rec, "langs.2") == nil && Connections.getByPath(rec, "langs.01") == nil)
        #expect(Connections.getByPath(rec, "langs.-1") == nil && Connections.getByPath(rec, "langs.+1") == nil)
        #expect(Connections.getByPath(rec, "langs.length") == 2 && Connections.getByPath(rec, "text.length") == 5)
        #expect(Connections.getByPath(rec, ".x") == 1)
        #expect(Connections.getByPath(rec, "n") == .null && Connections.getByPath(rec, "n.x") == nil)
        #expect(Connections.getByPath(rec, "a.z.c") == nil && Connections.getByPath(rec, "a.b.c.d") == nil)
        #expect(Connections.getByPath(rec, "") == nil && Connections.getByPath(rec, nil) == nil)
        #expect(Connections.getByPath(nil, "a") == nil)
        // A text in a list has no parts, and an inherited JS name is nothing.
        #expect(Connections.getByPath(rec, "langs.x") == nil && Connections.getByPath(rec, "langs.map") == nil)
        // Inherited names a JS object answers to are nil here (05 §6, question 7).
        #expect(Connections.getByPath(rec, "a.constructor") == nil)
    }

    /// A list on the way is read through: a part that is not the list's own
    /// (an index, `length`) is read from each thing it holds (the web's
    /// `hop`; check-connection's "a path through a list reads each thing in
    /// it"; 05 §2.21.2, §5.15).
    static let listed: JSONValue = [
        "artists": [["artistName": "Blood Orange", "artistMbId": "mbid:1"], ["artistName": "Samantha Urbani"]],
        "facets": [["index": ["byteStart": 0, "byteEnd": 5], "features": [["$type": "x"], ["$type": "y"]]], ["later": 1],
                   ["features": [["$type": "z"]]]],
        "pairs": [[["a": 1]], [["a": 2]], [3]],
        "mixed": [["v": .null], ["v": ""], ["w": 1], "text", .null, ["v": 0]],
        "empty": [],
    ]

    @Test func aPathThroughAList() {
        let at = { (path: String) in Connections.getByPath(Self.listed, path) }
        #expect(at("artists.artistName") == ["Blood Orange", "Samantha Urbani"])
        #expect(at("artists.artistMbId") == ["mbid:1"])
        #expect(at("artists.0.artistName") == "Blood Orange" && at("artists.1.artistMbId") == nil && at("artists.length") == 2)
        #expect(at("artists.missing") == nil && at("artists.5.artistName") == nil && at("empty.x") == nil && at("empty.length") == 0)
        #expect(at("facets.index.byteStart") == [0] && at("facets.later") == [1])
        #expect(at("facets.features") == [["$type": "x"], ["$type": "y"], ["$type": "z"]])
        #expect(at("facets.features.$type") == ["x", "y", "z"])
        #expect(at("pairs.a") == [1, 2] && at("pairs.0") == [["a": 1]] && at("pairs.0.a") == [1])
        // Nothing missing or null is kept; a blank and a zero are.
        #expect(at("mixed.v") == ["", 0] && at("mixed.w") == [1])
    }

    /// Every path Suggest fields offers from a sample can be read.
    @Test func whatASampleOffersReads() throws {
        let play = #"{"$type":"fm.teal.feed.play","trackName":"Norupo","artists":[{"artistName":"Heilung","artistMbId":"mbid:2"}],"duration":307,"playedTime":"2026-12-31T20:45:18Z"}"#
        let post = #"{"text":"x","langs":["en"],"facets":[{"index":{"byteStart":0,"byteEnd":5},"features":[{"$type":"x"},{"$type":"y"}]},{"later":1},{"features":[{"$type":"z"}]}],"embed":{"images":[{"alt":"A hill","aspectRatio":{"width":4,"height":3}},{"alt":""}]}}"#
        let offered = Connections.flattenPaths(try OrderedJSON.parse(Data(play.utf8))).map(\.path)
        #expect(offered == ["$type", "trackName", "artists", "artists.artistName", "artists.artistMbId", "duration", "playedTime"])
        for json in [play, post] {
            let record = try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))
            for path in Connections.flattenPaths(try OrderedJSON.parse(Data(json.utf8))).map(\.path) {
                #expect(Connections.getByPath(record, path) != nil, "\(path)")
            }
        }
    }

    /// A condition passes on any of them, as it does on a list.
    @Test func conditionsThroughAList() {
        func passes(_ path: String, _ op: String, _ equals: JSONValue? = nil) -> Bool {
            var f: JSONObject = ["path": .string(path), "op": .string(op)]
            if let equals { f["equals"] = equals }
            return Connections.matchesFilters(Self.listed, [.object(f)])
        }
        #expect(passes("artists.artistName", "eq", "Samantha Urbani") && !passes("artists.artistName", "eq", "Heilung"))
        #expect(passes("artists.artistName", "neq", "Heilung") && !passes("artists.artistName", "neq", "Blood Orange"))
        #expect(passes("artists.artistName", "contains", "Orange") && passes("facets.features.$type", "eq", "z"))
        #expect(passes("artists.artistMbId", "exists") && !passes("artists.artistMbId", "absent"))
        #expect(passes("artists.isrc", "absent") && !passes("artists.isrc", "exists"))
    }

    /// A total and a date read one value: a list of one is it, of several is
    /// neither.
    @Test func aTotalAndADateThroughAList() {
        let sets: [JSONValue] = [
            ["parts": [["secs": 100]], "createdAt": .string(Self.iso(2026, 9, 1))],
            ["parts": [["secs": 100], ["secs": 50]], "createdAt": .string(Self.iso(2026, 9, 2))],
            ["parts": [], "createdAt": .string(Self.iso(2026, 9, 3))],
        ]
        let sum = Self.config(["collection": "a.b.c", "metric": "sum", "field": "parts.secs"])
        #expect(Self.pairs(Connections.deriveEntries(sets, connection: sum, cal: Self.london)) == ["2026-10-01 100"])
        #expect(Connections.recordLocalDate(["items": [["at": "2026-10-18T12:00:00Z"]]], dateField: "items.at", cal: Self.london)
            == "2026-10-18")
        #expect(Connections.recordLocalDate(["items": [["at": "2026-10-18T12:00:00Z"], ["at": "2026-10-19T12:00:00Z"]]],
                                            dateField: "items.at", cal: Self.london) == nil)
    }

    /// 05 §5.15's table (check-library L68 to L71, and the rows past it).
    @Test func aBareDayIsTheDayItNames() {
        func day(_ rec: JSONValue, _ field: String, _ la: String?, _ uk: String?, _ at: SourceLocation = #_sourceLocation) {
            #expect(Connections.recordLocalDate(rec, dateField: field, cal: Self.losAngeles) == la, sourceLocation: at)
            #expect(Connections.recordLocalDate(rec, dateField: field, cal: Self.london) == uk, sourceLocation: at)
        }
        day(["experiencedOn": "2026-08-15"], "experiencedOn", "2026-08-15", "2026-08-15")
        day(["experiencedOn": "2026-02-30"], "experiencedOn", nil, nil)
        day(["finishedAt": "2026-12-17T02:00:00.000Z"], "finishedAt", "2026-12-16", "2026-12-17")
        day(["experiencedOn": " 2026-08-15 "], "experiencedOn", "2026-08-15", "2026-08-15")
        day(["experiencedOn": "2026-8-15"], "experiencedOn", "2026-08-15", "2026-08-15")
        day(["experiencedOn": "2024-02-29"], "experiencedOn", "2024-02-29", "2024-02-29")
        for none in ["2025-02-29", "2026-13-01", "2026-00-10", "0050-01-01", "0099-12-31"] {
            day(["experiencedOn": .string(none)], "experiencedOn", nil, nil)
        }
        day(["experiencedOn": "0100-01-01"], "experiencedOn", "0100-01-01", "0100-01-01")
        day(["experiencedOn": "2026-08-15T00:00:00Z"], "experiencedOn", "2026-08-14", "2026-08-15")
        day(["experiencedOn": "2026-08-15", "createdAt": "2026-08-16T01:00:00Z"], "experiencedOn", "2026-08-15", "2026-08-15")
        day(["createdAt": "2026-08-15"], "experiencedOn", "2026-08-15", "2026-08-15")
        day(["experiencedOn": 20260815], "experiencedOn", "1969-12-31", "1970-01-01")
        day(["experiencedOn": "", "createdAt": "2026-08-15"], "experiencedOn", nil, nil)
    }

    /// Node: the fallbacks, and what else `new Date(raw)` takes.
    @Test func aRecordsLocalDay() {
        let day = { (rec: JSONValue?) in Connections.recordLocalDate(rec, cal: Self.losAngeles) }
        #expect(day(["createdAt": .null, "indexedAt": "2026-10-18T03:00:00Z"]) == "2026-10-17")
        #expect(Connections.recordLocalDate(["at": .null, "createdAt": "2026-10-18T12:00:00Z", "indexedAt": "2026-01-01"],
                                            dateField: "at", cal: Self.losAngeles) == "2026-10-18")
        #expect(day([:]) == nil && day(nil) == nil && day("2026-10-18") == nil && day(["createdAt": 0]) == nil)
        #expect(day(["createdAt": 1792364400000]) == "2026-10-18" && day(["createdAt": true]) == "1969-12-31")
        #expect(day(["createdAt": 8640000000000001]) == nil && day(["createdAt": ["$date": 5]]) == nil)
        // A list reads as its text, never as a bare day.
        #expect(day(["createdAt": ["2026-08-15"]]) == "2026-08-14")
        // Dates another app may write: a space for the T, an offset with no
        // colon, RFC 1123.
        #expect(day(["createdAt": "2026-10-18 02:30:00Z"]) == "2026-10-17")
        #expect(day(["createdAt": "2026-10-18T02:30:00+0200"]) == "2026-10-17")
        #expect(day(["createdAt": "2026-10-18T02:30:00.123-0730"]) == "2026-10-18")
        #expect(day(["createdAt": "Sun, 18 Oct 2026 02:30:00 GMT"]) == "2026-10-17")
        #expect(day(["createdAt": "2026-2-30"]) == "2026-03-02" && day(["createdAt": "2026-8-32"]) == nil)
        #expect(day(["createdAt": "yesterday"]) == nil && day(["createdAt": "20261018"]) == nil)
    }

    @Test func aTimestampsLocalDay() {
        #expect(Connections.localDateOf("2026-10-18T02:00:00.000Z", cal: Self.losAngeles) == "2026-10-17")
        #expect(Connections.localDateOf("2026-10-18T02:00:00.000Z", cal: Self.london) == "2026-10-18")
        // Node: here a bare day is UTC midnight, as `new Date` reads it.
        #expect(Connections.localDateOf("2026-10-18", cal: Self.losAngeles) == "2026-10-17")
        #expect(Connections.localDateOf(nil, cal: Self.london) == nil && Connections.localDateOf("", cal: Self.london) == nil)
        #expect(Connections.localDateOf("soon", cal: Self.london) == nil && Connections.localDateOf("2026-02-30", cal: Self.london) == nil)
    }

    /// The day a read that stopped at its limit stopped in, whatever the last
    /// record it read is dated.
    @Test func theDayACappedReadStoppedIn() {
        let config = Self.config(["collection": "a.b.c", "dateField": "at"])
        let record = { (day: String) in JSONValue.object(["at": .string("\(day)T10:00:00.000Z")]) }
        let read = ["2026-10-18", "2026-10-17", "2026-10-15"].flatMap { Array(repeating: record($0), count: 10) }
        #expect(Connections.reachedDay(read, connection: config, cal: Self.london) == "2026-10-15")
        #expect(Connections.reachedDay(read + [record("2026-08-03"), [:]], connection: config, cal: Self.london) == "2026-10-15")
        #expect(Connections.reachedDay([], connection: config, cal: Self.london) == nil)
        #expect(Connections.reachedDay([["createdAt": "2026-10-18T10:00:00.000Z"]], connection: nil, cal: Self.london) == "2026-10-18")
    }

    /// Node: every operator over a text, a number, a list, null and nothing.
    @Test func conditions() {
        let rec: JSONValue = ["lang": "en", "n": 12, "langs": ["en", "pt-BR", .null], "none": .null, "blank": "", "list": [],
                              "embed": ["$type": "app.bsky.embed.external"], "yes": true]
        func passes(_ path: String, _ op: String?, _ equals: JSONValue? = nil) -> Bool {
            var f: JSONObject = ["path": .string(path)]
            if let op { f["op"] = .string(op) }
            if let equals { f["equals"] = equals }
            return Connections.matchesFilters(rec, [.object(f)])
        }
        #expect(passes("lang", "eq", "en") && passes("lang", nil, "en") && !passes("lang", "eq", "EN"))
        #expect(passes("n", "eq", "12") && passes("n", "eq", 12) && passes("yes", "eq", "true"))
        #expect(passes("embed.$type", "eq", "app.bsky.embed.external"))
        #expect(passes("embed", "eq", "[object Object]"))
        #expect(passes("langs", "eq", "en") && passes("langs", "eq", "") && !passes("langs", "eq", "pt"))
        #expect(!passes("langs", "neq", "en") && passes("langs", "neq", "fr") && passes("missing", "neq", "x"))
        #expect(passes("lang", "neq", "fr") && !passes("missing", "neq", "") && passes("list", "neq", ""))
        #expect(passes("langs", "contains", "pt") && !passes("langs", "contains", "fr") && !passes("list", "contains", ""))
        #expect(passes("lang", "contains", "n") && passes("missing", "contains", "") && passes("n", "contains", 2))
        #expect(passes("lang", "exists") && !passes("none", "exists") && !passes("blank", "exists") && passes("list", "exists"))
        #expect(passes("list", "absent") && passes("none", "absent") && passes("blank", "absent") && passes("missing", "absent"))
        #expect(!passes("lang", "absent") && !passes("langs", "absent"))
        // An operator a newer app writes reads as eq.
        #expect(passes("lang", "startsWith", "en") && !passes("lang", "startsWith", "e"))
        // Text compares by its characters as stored: "é" is not "e" and a mark.
        #expect(!Connections.matchesFilters(["t": "caf\u{E9}"], [["path": "t", "equals": "cafe\u{301}"]]))
        #expect(Connections.matchesFilters(["t": "cafe\u{301}"], [["path": "t", "op": "contains", "equals": "cafe"]]))
    }

    /// Node: AND-ed; no list, or an empty one, passes; a null one fails.
    @Test func everyConditionMustPass() {
        let rec: JSONValue = ["a": 1, "b": 2]
        #expect(Connections.matchesFilters(rec, nil) && Connections.matchesFilters(rec, []))
        #expect(Connections.matchesFilters(rec, "x") && Connections.matchesFilters(rec, .null))
        #expect(Connections.matchesFilters(rec, [["path": "a", "equals": "1"], ["path": "b", "equals": "2"]]))
        #expect(!Connections.matchesFilters(rec, [["path": "a", "equals": "1"], ["path": "b", "equals": "3"]]))
        #expect(!Connections.matchesFilters(rec, [["path": "a", "equals": "1"], .null]))
        #expect(!Connections.matchesFilters(nil, [["path": "a", "equals": "1"]]))
        #expect(Connections.matchesFilters(nil, [["path": "a", "op": "absent"]]))
    }

    /// Node: a post with a card, in its own key order.
    @Test func aSampleRecordsPaths() throws {
        let json = """
        {"text":"A post long enough that its preview has to be cut short","$type":"app.bsky.feed.post","langs":["en","fr"],
         "facets":[{"index":{"byteStart":0,"byteEnd":5},"features":[{"$type":"x"}]},{"later":1}],
         "embed":{"external":{"uri":"https://x.y","thumb":null}},"empty":[],"pairs":[[1]],"ok":true,"n":1.5,"2":"two","1":"one"}
        """
        let paths = Connections.flattenPaths(try OrderedJSON.parse(Data(json.utf8)))
        #expect(paths == [
            SamplePath(path: "1", preview: "one"),
            SamplePath(path: "2", preview: "two"),
            SamplePath(path: "text", preview: "A post long enough that its preview has…"),
            SamplePath(path: "$type", preview: "app.bsky.feed.post"),
            SamplePath(path: "langs", preview: "[2]", array: true),
            SamplePath(path: "facets", preview: "[2]", array: true),
            SamplePath(path: "facets.index.byteStart", preview: "0"),
            SamplePath(path: "facets.index.byteEnd", preview: "5"),
            SamplePath(path: "facets.features", preview: "[1]", array: true),
            SamplePath(path: "facets.features.$type", preview: "x"),
            SamplePath(path: "embed.external.uri", preview: "https://x.y"),
            SamplePath(path: "embed.external.thumb", preview: ""),
            SamplePath(path: "empty", preview: "[0]", array: true),
            SamplePath(path: "pairs", preview: "[1]", array: true),
            SamplePath(path: "ok", preview: "true"),
            SamplePath(path: "n", preview: "1.5"),
        ])
        #expect(Connections.flattenPaths(nil) == [] && Connections.flattenPaths(.string("x")) == [])
        #expect(Connections.flattenPaths(try OrderedJSON.parse(Data(#"[{"a":1}]"#.utf8))) == [SamplePath(path: "a", preview: "1")])
        // Five levels: what a sixth holds isn't offered.
        let deep = try OrderedJSON.parse(Data(#"{"a":{"b":{"c":{"d":{"e":{"f":1},"g":2}}}}}"#.utf8))
        #expect(Connections.flattenPaths(deep) == [SamplePath(path: "a.b.c.d.g", preview: "2")])
        // 40 units is not cut.
        let forty = String(repeating: "x", count: 40)
        #expect(Connections.flattenPaths(.object([.init("t", .string(forty))])) == [SamplePath(path: "t", preview: forty)])
    }

    // MARK: Records into days

    @Test func newOnesAreNewAcrossTheWholeCollection() {
        // A play as teal.fm writes it: its artists are a list of objects.
        let conn: JSONObject = ["collection": "fm.teal.alpha.feed.play", "metric": "distinct", "field": "artists.artistName",
                                "dateField": "playedTime"]
        let play = { (artist: String, m0: Int, d: Int) -> JSONValue in
            ["trackName": "A song", "artists": [["artistName": .string(artist)]], "playedTime": .string(Self.iso(2026, m0, d))]
        }
        let plays = [play("Nick Drake", 8, 1), play("Bon Iver", 9, 10), play("Nick Drake", 9, 12), play("Neil Young", 9, 12),
                     play("Bon Iver", 9, 14)]
        let derive = { (c: JSONObject, since: String?) in
            Self.pairs(Connections.deriveEntries(plays, connection: Self.config(c), since: since, cal: Self.london))
        }
        #expect(derive(conn, nil) == ["2026-09-01 1", "2026-10-10 1", "2026-10-12 1"])
        // Played before connecting, so not new after it.
        #expect(derive(conn, "2026-10-11") == ["2026-10-12 1"])
        #expect(derive(conn.merging(["metric": "count"]) { $1 }, "2026-10-11") == ["2026-10-12 2", "2026-10-14 1"])
        // Whatever order the records come in.
        #expect(Connections.deriveEntries(plays.reversed(), connection: Self.config(conn), cal: Self.london)
            == Connections.deriveEntries(plays, connection: Self.config(conn), cal: Self.london))
    }

    /// New artists, on plays as teal.fm writes them (check-connection's "new
    /// artists on real plays"; 05 §5.15).
    @Test func newArtistsOnRealPlays() {
        let at = { (d: Int) -> JSONValue in .string(Self.iso(2026, 9, d)) }
        let conn: JSONObject = ["collection": "fm.teal.feed.play", "metric": "distinct", "field": "artists.artistName",
                                "dateField": "playedTime"]
        let plays: [JSONValue] = [
            // Two artists on one play: each is new once.
            ["trackName": "It is What It Is", "playedTime": at(1),
             "artists": [["artistMbId": "mbid:3d254f1e", "artistName": "Blood Orange"],
                         ["artistMbId": "mbid:258a0a6a", "artistName": "Samantha Urbani"]]],
            // The same artist, named once with an id and once without.
            ["trackName": "Norupo", "artists": [["artistName": "Heilung"]], "playedTime": at(2)],
            ["trackName": "Galgaldr", "artists": [["artistName": "Heilung", "artistMbId": "mbid:6d5a0a5b"]], "playedTime": at(3)],
            ["trackName": "Champagne Coast", "artists": [["artistName": "Blood Orange"]], "playedTime": at(3)],
            // No artists at all: the lexicon requires only the track's name.
            ["trackName": "River Man", "playedTime": at(4)],
            ["trackName": "Pink Moon", "artists": [], "playedTime": at(4)],
            ["trackName": "Hazey Jane", "artists": [["artistName": "Nick Drake"], ["artistName": ""]], "playedTime": at(5)],
        ]
        let days = { (c: JSONObject, since: String?) in
            Self.pairs(Connections.deriveEntries(plays, connection: Self.config(c), since: since, cal: Self.london))
        }
        let with = { (changes: JSONObject) in conn.merging(changes) { $1 } }
        #expect(days(conn, nil) == ["2026-10-01 2", "2026-10-02 1", "2026-10-05 1"])
        // Heard before connecting, not new after.
        #expect(days(conn, "2026-10-03") == ["2026-10-05 1"])
        #expect(days(with(["collection": "fm.teal.alpha.feed.play"]), nil) == days(conn, nil))
        // By the first artist only, by an index.
        #expect(days(with(["field": "artists.0.artistName"]), nil) == ["2026-10-01 1", "2026-10-02 1", "2026-10-05 1"])
        // A play carries no artistName of its own. A tracker stored with it,
        // before the list was read through, is read as the path it meant, on
        // either collection; on any other it is the part it names.
        let old = with(["field": "artistName"])
        #expect(days(old, nil) == days(conn, nil) && days(old, "2026-10-03") == ["2026-10-05 1"])
        #expect(days(old.merging(["collection": "fm.teal.alpha.feed.play"]) { $1 }, nil) == days(conn, nil))
        let elsewhere = old.merging(["collection": "com.example.feed.play"]) { $1 }
        #expect(days(elsewhere, nil) == [])
        let named: [JSONValue] = [["artistName": "Solo", "artists": [["artistName": "Heilung"]], "playedTime": at(1)]]
        for c in [old, elsewhere] {
            #expect(Self.pairs(Connections.deriveEntries(named, connection: Self.config(c), cal: Self.london)) == ["2026-10-01 1"])
        }
        // Plays by one artist, by a condition.
        #expect(days(with(["metric": "count", "filters": [["path": "artists.artistName", "op": "eq", "equals": "Heilung"]]]), nil)
            == ["2026-10-02 1", "2026-10-03 1"])
    }

    /// A tracker made before 2026-12-31 from "Discover 100 new artists", or by
    /// the field's old placeholder, is stored with `artistName`. It is read
    /// and, the next time its connection is saved, stored as
    /// `artists.artistName` (check-connection's "a play's old field is the
    /// path it meant"; 05 §2.21.2, §5.15). The form's half is
    /// `ConnectionFormTests`', the store's `ConnectedSyncTests`'.
    @Test func aPlaysOldFieldIsThePathItMeant() {
        let new = "fm.teal.feed.play", older = "fm.teal.alpha.feed.play"
        for collection in [new, older, " fm.teal.feed.play "] {
            #expect(Connections.fieldPath(collection, "artistName") == "artists.artistName")
        }
        for collection in ["app.bsky.feed.post", "", nil] {
            #expect(Connections.fieldPath(collection, "artistName") == "artistName")
        }
        // Only that field, as written; and a name every JS object answers to.
        for field in ["artists.artistName", "trackName", "artistname", " artistName ", "", "constructor", "toString"] {
            #expect(Connections.fieldPath(new, field) == field)
        }
        // What a save stores.
        let stored: JSONObject = ["collection": .string(older), "metric": "distinct", "field": "artistName",
                                  "dateField": "playedTime", "connectedAt": "2026-10-06T09:00:00.000Z"]
        let clean = { (changes: JSONObject) in Connections.cleanConnection(Self.config(stored.merging(changes) { $1 }))?.raw }
        #expect(clean([:]) == ["collection": .string(older), "metric": "distinct", "field": "artists.artistName",
                               "dateField": "playedTime"])
        #expect(clean(["field": " artistName "])?["field"] == "artists.artistName")
        #expect(clean(["metric": "sum"])?["field"] == "artists.artistName" && clean(["metric": "count"])?["field"] == nil)
        // Another collection keeps what was typed.
        #expect(clean(["collection": "app.bsky.feed.post"])?["field"] == "artistName")
        // The idea, then and now, is one connection.
        #expect(clean(["collection": .string(new)]) == clean(["collection": .string(new), "field": "artists.artistName"]))
        #expect(clean([:]) != clean(["field": "trackName"]))
    }

    /// teal.fm keeps plays in two collections, and a play carries no
    /// `createdAt` in either: it is dated by `playedTime` alone. The records
    /// are as the network holds them (check-connection's group "teal.fm
    /// plays, in both collections: on the day they played"; 05 §5.15).
    @Test func tealFmPlaysOnTheDayTheyPlayed() {
        #expect(Connections.knownSources.filter { $0.name == "teal.fm plays" }.map(\.collection) == [Self.stablePlay, Self.play])
        #expect(Connections.knownSource(Self.stablePlay)?.dateField == "playedTime")
        #expect(Connections.knownSource(Self.play)?.dateField == "playedTime")
        #expect(Connections.knownSource("fm.teal.feed") == nil)
        let plays: [JSONValue] = [
            // piper, as it plays: no fraction on the time, two artists.
            ["$type": "fm.teal.feed.play", "trackName": "It is What It Is (feat. Samantha Urbani)",
             "artists": [["artistMbId": "mbid:3d254f1e-7d18-431b-baeb-68e57695dfdb", "artistName": "Blood Orange"],
                         ["artistMbId": "mbid:258a0a6a-0a7a-4963-a1dc-46e76686797c", "artistName": "Samantha Urbani"]],
             "duration": 307, "isrc": "GBCEL1300471", "musicServiceUri": "https://music.apple.com",
             "playedTime": "2026-12-31T20:45:18Z", "releaseName": "Cupid Deluxe", "submissionClientAgent": "piper/v0.3.0"],
            // An import of old listens, written today and played years ago.
            ["$type": "fm.teal.feed.play", "trackName": "Norupo", "artists": [["artistName": "Heilung"]],
             "musicServiceUri": "https://www.last.fm/", "originUri": "https://www.last.fm/music/Heilung/_/Norupo",
             "playedTime": "2019-12-12T14:04:45.000Z", "releaseName": "Futha", "submissionClientAgent": "malachite/v0.29.3"],
            ["$type": "fm.teal.feed.play", "trackName": "Galgaldr", "artists": [["artistName": "Heilung"]],
             "playedTime": "2019-12-12T13:23:58.000Z", "submissionClientAgent": "malachite/v0.29.3"],
            // Half past eleven at night in UTC is the next morning in London's summer.
            ["$type": "fm.teal.feed.play", "trackName": "Pink Moon", "artists": [["artistName": "Nick Drake"]],
             "playedTime": "2026-07-04T23:30:00Z"],
            // The lexicon requires only the track's name: a play with no time has no day.
            ["$type": "fm.teal.feed.play", "trackName": "River Man"],
        ]
        #expect(plays.allSatisfy { $0.objectValue?["createdAt"] == nil })
        let usual = Connections.usualDateField(Self.stablePlay)
        #expect(Connections.recordLocalDate(plays[0], dateField: usual, cal: Self.london) == "2026-12-31")
        #expect(Connections.recordLocalDate(plays[3], dateField: usual, cal: Self.london) == "2026-07-05")
        #expect(Connections.recordLocalDate(plays[0], dateField: "createdAt", cal: Self.london) == nil)
        #expect(Connections.recordLocalDate(plays[4], dateField: "playedTime", cal: Self.london) == nil)
        // What New tracker and a tracker's settings store for it, then what it counts.
        let stored = Connections.cleanConnection(ConnectionForm.chooseSource(nil, Self.stablePlay))
        #expect(stored?.raw == ["collection": "fm.teal.feed.play", "metric": "count", "dateField": "playedTime"])
        let derive = { (c: ConnectionConfig?, since: String?) in
            Self.pairs(Connections.deriveEntries(plays, connection: c, since: since, cal: Self.london))
        }
        #expect(derive(stored, nil) == ["2019-12-12 2", "2026-07-05 1", "2026-12-31 1"])
        // Read by createdAt, as a source that isn't known is, none of them count.
        #expect(derive(Self.config(["collection": "fm.teal.feed.play", "metric": "count"]), nil) == [])
        // An import written today but played before it was connected stays in the past.
        #expect(derive(stored, "2026-07-05") == ["2026-07-05 1", "2026-12-31 1"])
        #expect(derive(Self.config(["collection": "fm.teal.feed.play", "metric": "sum", "field": "duration", "dateField": "playedTime"]), nil)
            == ["2026-12-31 307"])
        // The older collection, unchanged: the same name, the same date, the same count.
        let old: [JSONValue] = [
            ["$type": "fm.teal.alpha.feed.play", "trackName": "Cellophane", "artists": [["artistName": "bootleg gizzard"]],
             "duration": 325, "isrc": "AU2ZC2402016", "musicServiceBaseDomain": "music.apple.com",
             "playedTime": "2026-12-31T18:17:02.409Z", "submissionClientAgent": "multi-scrobbler/0.14.2"],
        ]
        let before = Connections.cleanConnection(ConnectionForm.chooseSource(nil, Self.play))
        #expect(before?.raw == ["collection": "fm.teal.alpha.feed.play", "metric": "count", "dateField": "playedTime"])
        #expect(Self.pairs(Connections.deriveEntries(old, connection: before, cal: Self.london)) == ["2026-12-31 1"])
        let counting = { (collection: String) in
            Self.tracker(["unit": "plays", "connection": ["collection": .string(collection), "metric": "count"]])
        }
        #expect(Connections.unitFor(counting(Self.stablePlay), 1) == "play" && Connections.unitFor(counting(Self.stablePlay), 2) == "plays")
        #expect(Connections.unitFor(counting(Self.play), 1) == "play")
    }

    @Test func aListCountsItsValues() {
        let post = { (langs: [JSONValue], d: Int) -> JSONValue in
            ["text": "x", "langs": .array(langs), "createdAt": .string(Self.iso(2026, 9, d))]
        }
        let posts = [post(["en"], 1), post(["en"], 2), post(["en", "fr"], 3), post(["fr"], 4), post([], 5)]
        let langs = Self.config(["collection": "app.bsky.feed.post", "metric": "distinct", "field": "langs"])
        #expect(Self.pairs(Connections.deriveEntries(posts, connection: langs, cal: Self.london)) == ["2026-10-01 1", "2026-10-03 1"])
    }

    @Test func aValueIsItsText() {
        let rec = { (n: JSONValue, d: Int) -> JSONValue in ["n": n, "createdAt": .string(Self.iso(2026, 9, d))] }
        let distinct = Self.config(["collection": "a.b.c", "metric": "distinct", "field": "n"])
        let derive = { (records: [JSONValue]) in Self.pairs(Connections.deriveEntries(records, connection: distinct, cal: Self.london)) }
        #expect(derive([rec(1, 1), rec("1", 2)]) == ["2026-10-01 1"])
        // Node: an object is its JSON, null and "" are nothing, and two
        // spellings of one letter are two values.
        #expect(derive([rec(["a": 1], 1), rec(["a": 1], 2), rec(["a": 2], 2), rec([["a": 1]], 3)]) == ["2026-10-01 1", "2026-10-02 1"])
        #expect(derive([rec(.null, 1), rec("", 2), rec([.null, ""], 3), rec(false, 4), rec(0, 5)]) == ["2026-10-04 1", "2026-10-05 1"])
        #expect(derive([rec("caf\u{E9}", 1), rec("cafe\u{301}", 2)]) == ["2026-10-01 1", "2026-10-02 1"])
    }

    /// Node: a total reads numbers as `Number(x)` does, rounded once a day.
    @Test func aTotalAddsUpItsField() {
        let rec = { (v: JSONValue?, d: Int) -> JSONValue in
            var o: JSONObject = ["createdAt": .string(Self.iso(2026, 9, d))]
            if let v { o["secs"] = v }
            return .object(o)
        }
        let sum = Self.config(["collection": "a.b.c", "metric": "sum", "field": "secs"])
        let records = [rec(1.25, 1), rec("2.3", 1), rec(true, 2), rec(.null, 3), rec("", 4), rec("abc", 5), rec(nil, 6),
                       rec([7], 7), rec([1, 2], 8), rec(-0.04, 9)]
        #expect(Self.pairs(Connections.deriveEntries(records, connection: sum, scale: 1, cal: Self.london))
            == ["2026-10-01 36", "2026-10-02 10", "2026-10-03 0", "2026-10-04 0", "2026-10-07 70", "2026-10-09 0"])
        // A total no stored integer holds has no day (the JS makes a record no PDS takes).
        #expect(Connections.deriveEntries([rec(1e300, 1)], connection: sum, cal: Self.london) == [])
    }

    @Test func whatADerivedEntryIs() {
        let records: [JSONValue] = [["createdAt": "2026-10-18T12:00:00Z"], ["createdAt": "never"], .null, "x"]
        let count = Self.config(["collection": "a.b.c"])
        #expect(Connections.deriveEntries(records, connection: count, scale: 2, cal: Self.london)
            == [SyntheticEntry(rkey: "conn-2026-10-18", date: "2026-10-18", value: 100)])
        // Node: an unknown metric counts; no collection is nothing.
        #expect(Self.pairs(Connections.deriveEntries(records, connection: Self.config(["collection": "a.b.c", "metric": "median"]), cal: Self.london))
            == ["2026-10-18 1"])
        #expect(Connections.deriveEntries(records, connection: nil, cal: Self.london) == [])
        #expect(Connections.deriveEntries(records, connection: Self.config(["metric": "count"]), cal: Self.london) == [])
        #expect(Connections.deriveEntries([], connection: count, cal: Self.london) == [])
        // A condition that isn't an object passes nothing (the raw list is read).
        #expect(Connections.deriveEntries(records, connection: Self.config(["collection": "a.b.c", "filters": [.null]]), cal: Self.london) == [])
    }

    /// check-library L72 to L87.
    @Test func booksAndFilmsOnTheirDays() {
        let film = { (kind: String, on: String, at: String) -> JSONValue in
            ["creativeWorkType": .string(kind), "experiencedOn": .string(on), "createdAt": .string(at)]
        }
        let logs = [film("movie", "2026-12-01", "2026-12-02T01:00:00Z"), film("movie", "2026-12-01", "2026-12-02T01:00:00Z"),
                    film("tv_show", "2026-12-01", "2026-12-02T01:00:00Z"), film("movie", "2026-12-03", "2026-12-04T01:00:00Z")]
        for cal in [Self.losAngeles, Self.london] {
            #expect(Connections.deriveEntries(logs, connection: Self.films, cal: cal) == [
                SyntheticEntry(rkey: "conn-2026-12-01", date: "2026-12-01", value: 2),
                SyntheticEntry(rkey: "conn-2026-12-03", date: "2026-12-03", value: 1),
            ])
        }
        let shelf: [JSONValue] = [
            ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-12-10T20:00:00Z"],
            ["status": "buzz.bookhive.defs#reading", "startedAt": "2026-12-10T20:00:00Z"],
            ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-12-11T04:00:00Z"],
        ]
        #expect(Self.pairs(Connections.deriveEntries(shelf, connection: Self.books, cal: Self.losAngeles)) == ["2026-12-10 2"])
        #expect(Self.pairs(Connections.deriveEntries(shelf, connection: Self.books, cal: Self.london)) == ["2026-12-10 1", "2026-12-11 1"])
    }

    /// check-library L345 to L357: record values, never a listing's rows.
    @Test func recordValuesNeverWholeRows() {
        let rows: [JSONValue] = [
            ["uri": "at://did:plc:me/buzz.bookhive.book/a",
             "value": ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-10-07T19:00:00.000Z"]],
            ["uri": "at://did:plc:me/buzz.bookhive.book/b",
             "value": ["status": "buzz.bookhive.defs#reading", "startedAt": "2026-10-01T19:00:00.000Z"]],
        ]
        let values = rows.compactMap { $0.objectValue?["value"] }
        #expect(Self.pairs(Connections.deriveEntries(values, connection: Self.books, cal: Self.losAngeles)) == ["2026-10-07 1"])
        #expect(Connections.deriveEntries(rows, connection: Self.books, cal: Self.losAngeles) == [])
    }

    // MARK: A storable connection

    @Test func whatIsStored() {
        let clean = { (raw: JSONObject) in Connections.cleanConnection(Self.config(raw))?.raw }
        #expect(clean(["collection": "fm.teal.alpha.feed.play", "metric": "count", "dateField": " "])
            == ["collection": "fm.teal.alpha.feed.play", "metric": "count", "dateField": "playedTime"])
        #expect(clean(["collection": "fm.teal.feed.play", "metric": "count", "dateField": " "])
            == ["collection": "fm.teal.feed.play", "metric": "count", "dateField": "playedTime"])
        #expect(clean(["collection": "app.bsky.feed.post", "metric": "count", "dateField": ""])
            == ["collection": "app.bsky.feed.post", "metric": "count"])
        #expect(clean(["collection": "buzz.bookhive.book",
                       "filters": [["path": "status", "op": "eq", "equals": "buzz.bookhive.defs#finished"]]])
            == ["collection": "buzz.bookhive.book", "metric": "count", "dateField": "finishedAt",
                "filters": [["path": "status", "op": "eq", "equals": "buzz.bookhive.defs#finished"]]])
        #expect(clean(["collection": "social.popfeed.feed.log"])
            == ["collection": "social.popfeed.feed.log", "metric": "count", "dateField": "experiencedOn"])
        #expect(Connections.cleanConnection(nil) == nil && clean(["metric": "count"]) == nil && clean(["collection": "  "]) == nil)
        // Node: text trimmed, a count's field dropped, blank and half-filled
        // conditions dropped, a value stored as text and never for "is empty",
        // the stamps left out.
        #expect(clean(["collection": " a.b.c ", "metric": "sum", "field": " secs ", "dateField": " at ",
                       "connectedAt": "2026-10-06T09:00:00.000Z", "backfilledAt": "2026-10-07T09:00:00.000Z",
                       "filters": [["id": "c1", "path": " langs ", "equals": 5], ["path": "", "equals": "x"], ["path": "x"], .null,
                                   ["path": "y", "op": "contains", "equals": ""], ["path": "reply", "op": "absent", "equals": "z"],
                                   ["path": "z", "op": "startsWith", "equals": "a"]]])
            == ["collection": "a.b.c", "metric": "sum", "field": "secs", "dateField": "at",
                "filters": [["path": "langs", "op": "eq", "equals": "5"], ["path": "reply", "op": "absent"],
                            ["path": "z", "op": "startsWith", "equals": "a"]]])
        #expect(clean(["collection": "a.b.c", "metric": "count", "field": "secs"]) == ["collection": "a.b.c", "metric": "count"])
    }

    @Test func anNsidByItsShape() {
        #expect(Connections.looksLikeNsid("app.bsky.feed.post") && Connections.looksLikeNsid(" fm.teal.alpha.feed.play "))
        #expect(!Connections.looksLikeNsid("app.bsky") && !Connections.looksLikeNsid("1app.bsky.x"))
        #expect(!Connections.looksLikeNsid("") && !Connections.looksLikeNsid(nil))
        // Node.
        #expect(Connections.looksLikeNsid("A.b-2.C9") && !Connections.looksLikeNsid("a..b.c") && !Connections.looksLikeNsid("a.b.c."))
        #expect(!Connections.looksLikeNsid("a.b.c d") && !Connections.looksLikeNsid("a.b.\u{212A}") && !Connections.looksLikeNsid("a.b.-c"))
    }

    // MARK: The preview (check-social-models; NOW is 18 October 2026, 20:12)

    static let now = D(2026, 9, 18, 20, 12)

    static func entry(_ date: String, _ value: Int) -> SyntheticEntry {
        SyntheticEntry(rkey: "conn-" + date, date: date, value: value)
    }

    @Test func whereThePastEnds() {
        let start = { (c: ConnectionConfig?) in Connections.previewWindowStart(c, now: Self.now, cal: Self.london) }
        #expect(start(Self.config(["connectedAt": .string(Self.iso(2026, 9, 10))])) == "2026-10-10")
        #expect(start(Self.config([:])) == "2026-10-18" && start(nil) == "2026-10-18")
        #expect(start(Self.config(["connectedAt": "soon"])) == "2026-10-18")
    }

    @Test func aPreviewsFigures() throws {
        let res = ConnectionPreview(records: 9, entries: [Self.entry("2026-10-09", 25), Self.entry("2026-10-10", 15),
                                                          Self.entry("2026-10-18", 10)], capped: false)
        let connected = Self.config(["metric": "sum", "connectedAt": .string(Self.iso(2026, 9, 10))])
        #expect(Connections.summarizePreview(res, connected, scale: 1, now: Self.now, cal: Self.london)
            == PreviewSummary(records: 9, entries: res.entries, capped: false, days: 3, total: 5, past: 1))
        #expect(Connections.summarizePreview(res, Self.config([:]), now: Self.now, cal: Self.london)?.past == 2)
        #expect(Connections.summarizePreview(nil, Self.config([:]), now: Self.now, cal: Self.london) == nil)
        let none = ConnectionPreview(records: 0, entries: [], capped: false)
        #expect(Connections.summarizePreview(none, Self.config([:]), now: Self.now, cal: Self.london)?.days == 0)
        #expect(Connections.summarizeEntries(res.entries, metric: "sum") == EntriesSummary(days: 3, total: 50, metric: "sum"))
        #expect(Connections.summarizeEntries([]) == EntriesSummary(days: 0, total: 0, metric: "count"))
    }
}
