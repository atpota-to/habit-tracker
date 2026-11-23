import Foundation
import Testing
@testable import TrackerKit

/// `Connections` against utils/connection.js: 05 §5.15's vectors, which are
/// check-connection's and check-social-models' own, then every row of
/// `js-leaves-connection*.json`.
@Suite struct ConnectionTests {
    static let london = JSCoreFixture.london
    /// check-connection's NOW: Sunday 18 October 2026, 20:20 in London.
    static let now = london.make(2026, 9, 18, 20, 20)
    static let files = ["js-leaves-connection", "js-leaves-connection-los-angeles"]

    static let post = "app.bsky.feed.post"
    static let play = "fm.teal.alpha.feed.play"

    static func config(_ json: JSONValue?) -> ConnectionConfig? {
        json.flatMap { ConnectionConfig(json: $0) }
    }

    static func tracker(_ value: JSONObject) -> TrackerRef {
        TrackerRef(uri: "at://did:plc:x/to.atpota.tracker.number/t", rkey: "t", collection: TrackerCollection.number.nsid, value: value)
    }

    /// `new Date(y, m0, d, h).toISOString()` in London.
    static func iso(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 12) -> JSONValue {
        .string(ISOTime.string(london.make(y, m0, d, h)))
    }

    static func pairs(_ entries: [SyntheticEntry]) -> [String] {
        entries.map { "\($0.date)=\($0.value)" }
    }

    // MARK: 05 §5.1: the JS number semantics the modules of 05 lean on

    @Test func theSharedHelpers() {
        // `String(1 / 10 ** s)` for s = 1...6: never `1e-6`.
        #expect((1...6).map { jsNumberString(1 / pow(10, Double($0))) } == ["0.1", "0.01", "0.001", "0.0001", "0.00001", "0.000001"])
        // `Math.round`: half toward +infinity.
        #expect(jsRound(2.675 * 1000) / 1000 == 2.675)
        #expect(jsRound(-2.5) == -2)
        #expect(jsRound(2.5) == 3)
        #expect(jsRound((20 - 14.1) * 1e6) / 1e6 == 5.9)
        // `toFixed`: the exact binary value, ties up, and the minus kept on a negative zero.
        #expect(jsToFixed(1.005, 2) == "1.00")
        #expect(jsToFixed(2.345, 2) == "2.35")
        #expect(jsToFixed(14.05, 1) == "14.1")
        #expect(jsToFixed(0.5, 0) == "1")
        #expect(jsToFixed(1.5, 0) == "2")
        #expect(jsToFixed(-0.04, 1) == "-0.0")
        // `Number(x)`.
        #expect(jsNumber("") == 0)
        #expect(jsNumber(" 3 ") == 3)
        #expect(jsNumber("0x10") == 16)
        #expect(jsNumber("1e2") == 100)
        #expect(jsNumber("2.") == 2)
        #expect(jsNumber(.null) == 0)
        #expect(jsNumber(nil).isNaN)
        // The two rows left are `fmtReal` and `fmtShort`, which are 04's `Readings`.
    }

    @Test func aSumReadsItsFieldAsNumberDoes() {
        // The same seven, as a `sum` meets them: an empty string and a null add 0 (and make the day
        // exist), a missing field is skipped.
        let at = Self.iso(2026, 9, 1)
        let values: [JSONValue?] = ["", " 3 ", "0x10", "1e2", "2.", .null, nil]
        let records = values.map { value -> JSONValue in
            var record: JSONObject = ["createdAt": at]
            record["n"] = value
            return .object(record)
        }
        let sum = ConnectionConfig(raw: ["collection": "a.b.c", "metric": "sum", "field": "n"])
        #expect(Self.pairs(Connections.deriveEntries(records, sum, cal: Self.london)) == ["2026-10-01=121"])
        #expect(Self.pairs(Connections.deriveEntries([["createdAt": at, "n": .null]], sum, cal: Self.london)) == ["2026-10-01=0"])
        #expect(Connections.deriveEntries([["createdAt": at]], sum, cal: Self.london).isEmpty)
    }

    // MARK: 05 §5.15 (check-connection)

    @Test func theConstantsAreTheWebs() throws {
        let fixture: JSConnectionFixture = try JSLeavesFixture.load("js-leaves-connection")
        let sources = try #require(fixture.knownSources)
        #expect(Connections.knownSources.map(\.collection) == sources.map(\.collection))
        #expect(Connections.knownSources.map(\.name) == sources.map(\.name))
        #expect(Connections.knownSources.map(\.one) == sources.map(\.one))
        #expect(Connections.knownSources.map(\.many) == sources.map(\.many))
        #expect(Connections.knownSources.map(\.about) == sources.map(\.about))
        #expect(Connections.knownSources.map(\.dateField) == sources.map(\.dateField))

        let ops = try #require(fixture.filterOps)
        #expect(Connections.filterOps.map(\.rawValue) == ops.map(\.op))
        #expect(Connections.filterOps.map(\.label) == ops.map(\.label))
        #expect(Connections.filterOps.map(\.needsValue) == ops.map(\.needsValue))
    }

    @Test func aBlankDateFieldIsTheSourcesUsualOne() {
        #expect(Connections.usualDateField(Self.play) == "playedTime")
        #expect(Connections.usualDateField("xyz.statusphere.status") == "createdAt")
        #expect(Connections.cleanConnection(ConnectionConfig(raw: ["collection": .string(Self.play), "metric": "count", "dateField": " "]))?.raw
            == ["collection": .string(Self.play), "metric": "count", "dateField": "playedTime"])
        #expect(Connections.cleanConnection(ConnectionConfig(raw: ["collection": .string(Self.post), "metric": "count", "dateField": ""]))?.raw
            == ["collection": .string(Self.post), "metric": "count"])
    }

    @Test func rowIdsNeverReachTheRecord() {
        let condition: JSONObject = ["path": "embed.$type", "op": "eq", "equals": "app.bsky.embed.external"]
        let stored = ConnectionConfig(raw: [
            "collection": .string(Self.post), "metric": "count", "filters": [.object(condition)], "connectedAt": "2026-10-06T09:00:00.000Z",
        ])
        var editing = stored
        editing.raw["filters"] = [.object(condition.merging(["id": "row-1"]) { _, new in new })]
        let clean = Connections.cleanConnection(stored)
        #expect(clean == Connections.cleanConnection(editing))
        #expect(clean?.raw == ["collection": .string(Self.post), "metric": "count", "filters": [.object(condition)]])
        #expect(clean?.connectedAt == nil)
    }

    @Test func aReadyConnectionKeepsOnlyWhatItNeeds() {
        // readyConnection({ posts, count, dateField: 'createdAt', filters: [] }) → { collection, metric }.
        let draft = ConnectionConfig(raw: ["collection": .string(Self.post), "metric": "count", "dateField": "createdAt", "filters": []])
        #expect(Connections.cleanConnection(draft)?.raw == ["collection": .string(Self.post), "metric": "count"])
        #expect(Connections.cleanConnection(nil) == nil)
        #expect(Connections.cleanConnection(ConnectionConfig(raw: ["metric": "count"])) == nil)
    }

    @Test func whereTheJSThrowsThePortReadsBlank() {
        // `(5).trim` is no function: the JS throws on each of these.
        #expect(Connections.cleanConnection(ConnectionConfig(raw: ["collection": 5])) == nil)
        #expect(Connections.cleanConnection(ConnectionConfig(raw: ["collection": .string(Self.post), "metric": "sum", "field": 5]))?.raw
            == ["collection": .string(Self.post), "metric": "sum"])
        #expect(Connections.cleanConnection(ConnectionConfig(raw: ["collection": .string(Self.play), "dateField": 5]))?.raw
            == ["collection": .string(Self.play), "metric": "count", "dateField": "playedTime"])
        #expect(Connections.cleanConnection(ConnectionConfig(raw: ["collection": .string(Self.post), "filters": [["path": 5, "op": "exists"]]]))?.raw
            == ["collection": .string(Self.post), "metric": "count"])
        #expect(Connections.cleanConnection(ConnectionConfig(raw: ["collection": .string(Self.post), "filters": 5]))?.raw
            == ["collection": .string(Self.post), "metric": "count"])
    }

    @Test func newOnesAreNewAcrossTheWholeCollection() {
        func play(_ artist: String, _ y: Int, _ m0: Int, _ d: Int) -> JSONValue {
            ["artistName": .string(artist), "playedTime": Self.iso(y, m0, d)]
        }
        let plays = [play("Nick Drake", 2026, 8, 1), play("Bon Iver", 2026, 9, 10), play("Nick Drake", 2026, 9, 12), play("Neil Young", 2026, 9, 12),
                     play("Bon Iver", 2026, 9, 14)]
        let conn = ConnectionConfig(raw: ["collection": .string(Self.play), "metric": "distinct", "field": "artistName", "dateField": "playedTime"])
        #expect(Self.pairs(Connections.deriveEntries(plays, conn, cal: Self.london)) == ["2026-09-01=1", "2026-10-10=1", "2026-10-12=1"])
        // The forward sync's window must not call an old artist new.
        #expect(Self.pairs(Connections.deriveEntries(plays, conn, since: "2026-10-11", cal: Self.london)) == ["2026-10-12=1"])

        // A list field counts its values, not each record's list.
        func post(_ langs: JSONValue, _ d: Int) -> JSONValue {
            ["text": "x", "langs": langs, "createdAt": Self.iso(2026, 9, d)]
        }
        let langs = Connections.deriveEntries(
            [post(["en"], 1), post(["en"], 2), post(["en", "fr"], 3), post(["fr"], 4), post([], 5)],
            ConnectionConfig(raw: ["collection": .string(Self.post), "metric": "distinct", "field": "langs"]), cal: Self.london)
        #expect(Self.pairs(langs) == ["2026-10-01=1", "2026-10-03=1"])

        // A value is its text: 1 and "1" are one value.
        let numbers = Connections.deriveEntries(
            [["n": 1, "createdAt": Self.iso(2026, 9, 1)], ["n": "1", "createdAt": Self.iso(2026, 9, 2)]],
            ConnectionConfig(raw: ["collection": "a.b.c", "metric": "distinct", "field": "n"]), cal: Self.london)
        #expect(numbers.count == 1)

        // A count still just drops the days before the window.
        var counting = conn
        counting.metric = .count
        #expect(Self.pairs(Connections.deriveEntries(plays, counting, since: "2026-10-11", cal: Self.london)) == ["2026-10-12=2", "2026-10-14=1"])
    }

    @Test func anObjectIsToldByItsKeysInAFixedOrder() {
        // The web keys an object by `JSON.stringify`, in the record's own key order, so `{ a, b }` and
        // `{ b, a }` are two values there. A record's value has no key order here: they are one (05 §2.21.2).
        let records: [JSONValue] = [
            ["n": ["a": 1, "b": [1, 2]], "createdAt": Self.iso(2026, 9, 1)],
            ["n": ["b": [1, 2], "a": 1], "createdAt": Self.iso(2026, 9, 2)],
            ["n": ["a": 1, "b": [2, 1]], "createdAt": Self.iso(2026, 9, 3)],
        ]
        let conn = ConnectionConfig(raw: ["collection": "a.b.c", "metric": "distinct", "field": "n"])
        #expect(Self.pairs(Connections.deriveEntries(records, conn, cal: Self.london)) == ["2026-10-01=1", "2026-10-03=1"])
    }

    @Test func thePreviewsPostsFallOnTheirLocalDays() {
        // check-connection "the preview: figures": day(off, h) = new Date(2026, 9, 18 - off, h).
        let posts: [JSONValue] = [(0, 12), (0, 9), (0, 8), (1, 12), (3, 12), (3, 12), (10, 12), (40, 12)].map { off, hour in
            ["text": "x", "createdAt": Self.iso(2026, 9, 18 - off, hour)]
        }
        let entries = Connections.deriveEntries(posts, ConnectionConfig(raw: ["collection": .string(Self.post), "metric": "count"]), cal: Self.london)
        #expect(Self.pairs(entries) == ["2026-09-08=1", "2026-10-08=1", "2026-10-15=2", "2026-10-17=1", "2026-10-18=3"])
        #expect(entries.map(\.rkey) == ["conn-2026-09-08", "conn-2026-10-08", "conn-2026-10-15", "conn-2026-10-17", "conn-2026-10-18"])
    }

    @Test func aConnectedCountReadsInItsOwnWords() {
        let posts = Self.tracker(["unit": "posts", "connection": ["collection": .string(Self.post), "metric": "count"]])
        #expect(Connections.unitFor(posts, 1) == "post")
        #expect(Connections.unitFor(posts, 2) == "posts")
        #expect(Connections.unitFor(posts, 0) == "posts")
        #expect(Connections.unitFor(Self.tracker(["unit": "kg"]), 1) == "kg")
        let artists = Self.tracker(["unit": "artists", "connection": ["collection": .string(Self.play), "metric": "distinct"]])
        #expect(Connections.unitFor(artists, 1) == "artists")

        #expect(Connections.countsRecords(posts))
        #expect(Connections.countsRecords(Self.tracker(["connection": ["collection": "a.b.c", "metric": "distinct"]])))
        #expect(!Connections.countsRecords(Self.tracker(["connection": ["collection": "a.b.c", "metric": "sum"]])))
        #expect(!Connections.countsRecords(Self.tracker([:])))
        #expect(Connections.hasConnection(posts))
        #expect(!Connections.hasConnection(Self.tracker([:])))
        #expect(!Connections.hasConnection(nil))
    }

    // MARK: 00 C-8 (amended by 25 §11.1): a tracker that logs itself

    static func health(_ direction: String, metric: String = "steps") -> JSONValue {
        ["metric": .string(metric), "direction": .string(direction), "linkedAt": "2026-10-12T08:00:00.000Z"]
    }

    @Test func aConnectionOrAnAppleHealthLinkThatReadsLogsItself() {
        let none = Self.tracker(["unit": "steps"])
        #expect(!Connections.logsItself(none, device: nil))
        #expect(!Connections.logsItself(nil, device: nil))
        // A connection, as hasConnection reads it, on any substrate.
        #expect(Connections.logsItself(Self.tracker(["connection": ["collection": .string(Self.post)]]), device: nil))
        #expect(!Connections.logsItself(Self.tracker(["connection": ["collection": ""]]), device: nil))
        #expect(!Connections.logsItself(Self.tracker(["connection": "app.bsky.feed.post"]), device: nil))
        // The record's link: read and both fill it in; write is logged by hand.
        #expect(Connections.logsItself(Self.tracker(["health": Self.health("read")]), device: nil))
        #expect(Connections.logsItself(Self.tracker(["health": Self.health("both")]), device: nil))
        #expect(!Connections.logsItself(Self.tracker(["health": Self.health("write")]), device: nil))
        // A direction this build does not know, none, or a `health` that is no object, reads nothing.
        #expect(!Connections.logsItself(Self.tracker(["health": ["metric": "steps", "direction": "sideways"]]), device: nil))
        #expect(!Connections.logsItself(Self.tracker(["health": ["metric": "steps"]]), device: nil))
        #expect(!Connections.logsItself(Self.tracker(["health": "read"]), device: nil))
        #expect(!Connections.logsItself(Self.tracker(["health": .null]), device: nil))
        // hasConnection keeps its JS meaning: a Health link is no connection.
        #expect(!Connections.hasConnection(Self.tracker(["health": Self.health("read")])))
        // A connection logs itself whatever the link says.
        #expect(Connections.logsItself(
            Self.tracker(["connection": ["collection": .string(Self.post)], "health": Self.health("write")]), device: nil))
    }

    @Test func theDevicesLinkIsTheOneInEffect() throws {
        // A sensitive type's link is in no record, only in this device's file.
        let mood = try #require(Self.health("read", metric: "stateOfMind").objectValue)
        let held = HealthDeviceEntry(syncHere: true, metric: "stateOfMind", localLink: mood)
        let bare = Self.tracker(["unit": ""])
        #expect(Connections.logsItself(bare, device: held))
        #expect(!Connections.logsItself(bare, device: HealthDeviceEntry(syncHere: true, metric: "stateOfMind")))
        // Synced by another device, it still fills in: no one logs it by hand.
        #expect(Connections.logsItself(bare, device: HealthDeviceEntry(syncHere: false, localLink: mood)))
        // The device's link wins over the record's, both ways (HealthGate.effectiveLink).
        let saving = try #require(Self.health("write", metric: "stateOfMind").objectValue)
        #expect(!Connections.logsItself(Self.tracker(["health": Self.health("read")]),
                                        device: HealthDeviceEntry(syncHere: true, localLink: saving)))
        #expect(Connections.logsItself(Self.tracker(["health": Self.health("write")]), device: held))
        // An entry with no link of its own leaves the record's.
        #expect(Connections.logsItself(Self.tracker(["health": Self.health("both")]), device: HealthDeviceEntry(syncHere: true)))
        #expect(!Connections.logsItself(nil, device: held))
        // A draft's value reads the same.
        #expect(Connections.logsItself(value: ["health": Self.health("read")], device: nil))
        #expect(Connections.logsItself(value: [:], device: held))
        #expect(!Connections.logsItself(value: nil, device: held))
    }

    // MARK: 05 §5.15 (check-social-models, "connection · the preview")

    @Test func looksLikeNsid() {
        #expect(Connections.looksLikeNsid("app.bsky.feed.post"))
        #expect(Connections.looksLikeNsid(" fm.teal.alpha.feed.play "))
        #expect(!Connections.looksLikeNsid("app.bsky"))
        #expect(!Connections.looksLikeNsid("1app.bsky.x"))
        #expect(!Connections.looksLikeNsid(""))
    }

    @Test func thePastEndsAtConnectedAtElseToday() {
        // check-social-models' NOW is 20:12 on the same day; `at(10, 12, 0)` is noon on 10 October.
        let now = Self.london.make(2026, 9, 18, 20, 12)
        let connected = ConnectionConfig(raw: ["connectedAt": Self.iso(2026, 9, 10, 12)])
        #expect(Connections.previewWindowStart(connected, now: now, cal: Self.london) == "2026-10-10")
        #expect(Connections.previewWindowStart(ConnectionConfig(), now: now, cal: Self.london) == "2026-10-18")
        #expect(Connections.previewWindowStart(nil, now: now, cal: Self.london) == "2026-10-18")

        let res = ConnectionPreview(
            records: 9, entries: [SyntheticEntry(date: "2026-10-09", value: 25), SyntheticEntry(date: "2026-10-10", value: 15),
                                  SyntheticEntry(date: "2026-10-18", value: 10)], capped: false)
        var sum = ConnectionConfig(raw: ["connectedAt": Self.iso(2026, 9, 10, 12)])
        sum.metric = .sum
        let summary = Connections.summarizePreview(res, sum, scale: 1, now: now, cal: Self.london)
        #expect(summary?.days == 3)
        #expect(summary?.total == 5)
        #expect(summary?.past == 1)
        #expect(summary?.records == 9)
        #expect(summary?.capped == false)
        #expect(Connections.summarizePreview(res, ConnectionConfig(), now: now, cal: Self.london)?.past == 2)
        #expect(Connections.summarizePreview(nil, ConnectionConfig(), now: now, cal: Self.london) == nil)
        #expect(Connections.summarizePreview(ConnectionPreview(records: 0, entries: [], capped: false), ConnectionConfig(), now: now,
                                             cal: Self.london)?.days == 0)
    }

    // MARK: The fixture, row by row

    @Test func sourcesByCollection() throws {
        let fixture: JSConnectionFixture = try JSLeavesFixture.load("js-leaves-connection")
        var mismatches = Mismatches()
        for row in try #require(fixture.sources) {
            mismatches.checkText(Connections.knownSource(row.c)?.name, row.name, "knownSource(\(row.c ?? "nil"))")
            mismatches.checkText(Connections.usualDateField(row.c), row.dateField, "usualDateField(\(row.c ?? "nil"))")
        }
        mismatches.report("knownSource, usualDateField")
    }

    @Test func aTrackersConnection() throws {
        let fixture: JSConnectionFixture = try JSLeavesFixture.load("js-leaves-connection")
        var mismatches = Mismatches()
        for (index, row) in try #require(fixture.trackers).enumerated() {
            let n: Double? = row.zero == true ? 0 : row.n
            let what = "tracker \(index) \(row.t.map { "\($0.value)" } ?? "nil"), n \(n.map { "\($0)" } ?? "nil")"
            mismatches.check(Connections.hasConnection(row.t), row.has, "hasConnection: \(what)")
            mismatches.check(Connections.countsRecords(row.t), row.counts, "countsRecords: \(what)")
            mismatches.checkText(Connections.unitFor(row.t, n), row.unit, "unitFor: \(what)")
        }
        mismatches.report("hasConnection, countsRecords, unitFor")
    }

    @Test func aPathIntoARecord() throws {
        let fixture: JSConnectionFixture = try JSLeavesFixture.load("js-leaves-connection")
        let paths = try #require(fixture.paths)
        var mismatches = Mismatches()
        var beyond = 0
        for row in paths.rows {
            let got = Connections.getByPath(paths.objects[row.of].o, row.path)
            let want: JSONValue? = row.undef == true ? nil : (row.r ?? .null)
            mismatches.check(got, want, "getByPath(object \(row.of), \(row.path ?? "nil"))")
            if row.beyond == true { beyond += 1 }
        }
        mismatches.report("getByPath")
        // What a value inherits is nil here (05 open question 7); the fixture says which rows those are.
        #expect(beyond > 0)
        #expect(Connections.getByPath(["text": "abc"], "text.constructor") == nil)
        #expect(Connections.getByPath(["text": "abc"], "text.0") == nil)
        #expect(Connections.getByPath(["text": "a😀"], "text.length") == 3)
    }

    @Test(arguments: files)
    func aRecordsLocalDay(_ file: String) throws {
        let fixture: JSConnectionFixture = try JSLeavesFixture.load(file)
        let cal = try JSLeavesFixture.calendar(fixture.zone)
        var mismatches = Mismatches()
        var onlyV8 = 0
        for (index, row) in fixture.dates.enumerated() {
            let got = row.field.map { Connections.recordLocalDate(row.rec, dateField: $0, cal: cal) } ?? Connections.recordLocalDate(row.rec, cal: cal)
            if row.v8 == true {
                // V8's older parser reads it; `JSDate.parse` does not (01 §3.6), so the record has no day.
                onlyV8 += 1
                mismatches.checkText(got, nil, "recordLocalDate row \(index), only V8 reads it")
            } else {
                mismatches.checkText(got, row.r, "recordLocalDate row \(index): \(row.rec.map { "\($0)" } ?? "nil"), \(row.field ?? "default")")
            }
        }
        for row in fixture.localDates {
            let got = Connections.localDateOf(row.iso, cal: cal)
            mismatches.checkText(got, row.v8 == true ? nil : row.r, "localDateOf(\(row.iso ?? "nil"))")
        }
        mismatches.report("recordLocalDate, localDateOf in \(fixture.zone)")
        #expect(onlyV8 > 0)
    }

    @Test func conditions() throws {
        let fixture: JSConnectionFixture = try JSLeavesFixture.load("js-leaves-connection")
        let filters = try #require(fixture.filters)
        var mismatches = Mismatches()
        for (i, record) in filters.records.enumerated() {
            for (j, list) in filters.lists.enumerated() {
                let want = filters.matches[i][j]
                mismatches.check(Connections.matches(record.rec, filters: list.filters), want, "matchesFilters(record \(i), list \(j))")
                // The typed way in, for a list a lens reads whole: every item an object.
                if let items = list.filters?.arrayValue, items.allSatisfy({ $0.objectValue != nil }) {
                    let typed = items.compactMap { ConnectionFilter(json: $0) }
                    mismatches.check(Connections.matchesFilters(record.rec, typed), want, "matchesFilters(record \(i), typed list \(j))")
                }
            }
        }
        mismatches.report("matchesFilters")
        #expect(Connections.matchesFilters(["a": 1], nil))
        #expect(Connections.matchesFilters(nil, []))
    }

    @Test func aSampleRecordsFields() throws {
        let fixture: JSConnectionFixture = try JSLeavesFixture.load("js-leaves-connection")
        var mismatches = Mismatches()
        var lone = 0
        for row in try #require(fixture.flatten) {
            let got = Connections.flattenPaths(try OrderedJSON.parse(Data(row.text.utf8)))
            let short = String(row.text.prefix(60))
            mismatches.check(got.map(\.path), row.r.map(\.path), "flattenPaths paths of \(short)")
            mismatches.check(got.map(\.array), row.r.map { $0.array ?? false }, "flattenPaths lists of \(short)")
            for (index, want) in row.r.enumerated() where index < got.count {
                mismatches.checkText(got[index].preview, want.preview, "flattenPaths preview of \(want.path) in \(short)")
            }
            if row.lone == true { lone += 1 }
        }
        mismatches.report("flattenPaths")
        // A cut inside a surrogate pair: the JS keeps half of it, the port drops it.
        #expect(lone > 0)
        #expect(Connections.flattenPaths(nil).isEmpty)
        #expect(Connections.flattenPaths(.object([.init("a", .int(1))]), prefix: "pre") == [SamplePath(path: "pre.a", preview: "1")])
    }

    @Test(arguments: files)
    func recordsToEntries(_ file: String) throws {
        let fixture: JSConnectionFixture = try JSLeavesFixture.load(file)
        let cal = try JSLeavesFixture.calendar(fixture.zone)
        var mismatches = Mismatches()
        var left = 0
        for (index, row) in fixture.derive.enumerated() {
            let pool = row.pool.flatMap { fixture.pools[$0] }
            let records = try #require(row.records ?? pool, "derive row \(index) names no records")
            let got = Connections.deriveEntries(records, Self.config(row.connection), scale: row.scale ?? 0, since: row.since, cal: cal)
            let what = "deriveEntries row \(index) (\(row.pool ?? "its own records"), \(row.connection.map { "\($0)" } ?? "nil"), since \(row.since ?? "nil"))"
            mismatches.check(got.map { "\($0.date)=\(Double($0.value))" }, row.entries.map { "\($0.date)=\($0.value)" }, what)
            left += row.left?.count ?? 0
        }
        mismatches.report("deriveEntries in \(fixture.zone)")
        // Days whose figure no record can store: the JS has a number there, the port leaves the day out.
        #expect(left > 0)
    }

    @Test func aConnectionToStore() throws {
        let fixture: JSConnectionFixture = try JSLeavesFixture.load("js-leaves-connection")
        var mismatches = Mismatches()
        for (index, row) in try #require(fixture.clean).enumerated() {
            let got = Connections.cleanConnection(Self.config(row.draft))
            mismatches.check(got?.json, row.r, "cleanConnection row \(index): \(row.draft.map { "\($0)" } ?? "nil")")
        }
        mismatches.report("cleanConnection")
    }

    @Test func nsids() throws {
        let fixture: JSConnectionFixture = try JSLeavesFixture.load("js-leaves-connection")
        var mismatches = Mismatches()
        for row in try #require(fixture.nsid) {
            mismatches.check(Connections.looksLikeNsid(row.s), row.r, "looksLikeNsid(\(row.s.map { "\"\($0)\"" } ?? "nil"))")
        }
        mismatches.report("looksLikeNsid")
    }

    @Test(arguments: files)
    func theWindow(_ file: String) throws {
        let fixture: JSConnectionFixture = try JSLeavesFixture.load(file)
        let cal = try JSLeavesFixture.calendar(fixture.zone)
        var mismatches = Mismatches()
        for (index, row) in fixture.windows.enumerated() {
            let now = JSCoreFixture.date(ms: row.now)
            let got = Connections.previewWindowStart(Self.config(row.connection), now: now, cal: cal)
            // A `connectedAt` only V8 reads is none here: the window starts today.
            mismatches.checkText(got, row.v8 == true ? cal.dayKey(now) : row.r, "previewWindowStart row \(index): \(row.connection.map { "\($0)" } ?? "nil")")
        }
        mismatches.report("previewWindowStart in \(fixture.zone)")
    }

    @Test func thePreviewsFigures() throws {
        let fixture: JSConnectionFixture = try JSLeavesFixture.load("js-leaves-connection")
        let cal = try JSLeavesFixture.calendar(fixture.zone)
        var mismatches = Mismatches()
        for (index, row) in try #require(fixture.previews).enumerated() {
            let res = try row.res.map { res in
                ConnectionPreview(
                    records: res.records ?? 0,
                    entries: try (res.entries ?? []).map { SyntheticEntry(date: $0.date, value: try #require(Int(exactly: $0.value))) },
                    capped: res.capped ?? false)
            }
            let got = Connections.summarizePreview(res, Self.config(row.connection), scale: row.scale ?? 0, now: JSCoreFixture.date(ms: row.now), cal: cal)
            let what = "summarizePreview row \(index)"
            mismatches.check(got == nil, row.r == nil, "\(what): nil")
            guard let got, let want = row.r else { continue }
            mismatches.check(got.days, want.days, "\(what): days")
            mismatches.check(got.total, want.total, "\(what): total")
            mismatches.check(got.past, want.past, "\(what): past")
            if let records = want.records { mismatches.check(got.records, records, "\(what): records") }
            if let capped = want.capped { mismatches.check(got.capped, capped, "\(what): capped") }
            mismatches.check(got.entries, res?.entries ?? [], "\(what): entries")
            let sum = Connections.summarizeEntries(res?.entries ?? [], metric: .sum)
            mismatches.check(sum.days, want.days, "\(what): summarizeEntries days")
            mismatches.check(sum.metric, .sum, "\(what): summarizeEntries metric")
        }
        mismatches.report("summarizePreview, summarizeEntries")
        #expect(Connections.summarizeEntries([]).metric == .count)
    }

    // MARK: Other apps' records never trap

    @Test func anyJSONIsOrdinaryInput() {
        let junk: [JSONValue?] = [
            nil, .null, true, false, 0, -1, 1.5, .double(.nan), .double(.infinity), .int(.max), .int(.min), "", "x", "2026-13-45", [], [.null], [[]],
            [:], ["createdAt": .null], ["createdAt": [:]], ["createdAt": .int(.max)], ["createdAt": .double(-.infinity)], ["a": ["b": ["c": ["d": ["e": ["f": 1]]]]]],
            ["filters": .null, "field": [:], "dateField": [], "metric": [:], "collection": true],
        ]
        let configs = junk.map(Self.config) + [ConnectionConfig(raw: ["collection": "a.b.c", "metric": "sum", "field": "createdAt", "filters": [.null, 5, [:]]]),
                                              ConnectionConfig(raw: ["collection": "a.b.c", "metric": "distinct", "field": "a.b.c.d.e.f", "dateField": 5])]
        let records = junk.compactMap { $0 }
        for value in junk {
            for path in [nil, "", ".", "a.b.c.d.e.f.g", "length", "0", "-1", "99999999999999999999", "createdAt.x"] as [String?] {
                _ = Connections.getByPath(value, path)
            }
            _ = Connections.recordLocalDate(value, cal: Self.london)
            _ = Connections.recordLocalDate(value, dateField: "a.b", cal: Self.london)
            _ = Connections.matches(value, filters: value)
            _ = Connections.flattenPaths(value.map { OrderedJSON($0) })
            for config in configs {
                _ = Connections.matches(value, filters: config?.raw["filters"])
                _ = Connections.cleanConnection(config)
                _ = Connections.previewWindowStart(config, now: Self.now, cal: Self.london)
            }
        }
        for config in configs {
            for scale in [-5, 0, 6, 99] {
                _ = Connections.deriveEntries(records, config, scale: scale, since: "x", cal: Self.london)
            }
        }
        for value in junk {
            let tracker = value?.objectValue.map(Self.tracker)
            _ = Connections.hasConnection(tracker)
            _ = Connections.countsRecords(tracker)
            _ = Connections.unitFor(tracker, .nan)
        }
        // A day's total past an Int, and one that is not finite, are left out and nothing traps.
        let big = ConnectionConfig(raw: ["collection": "a.b.c", "metric": "sum", "field": "n"])
        let at: JSONValue = "2026-10-01T10:00:00Z"
        #expect(Connections.deriveEntries([["createdAt": at, "n": 5e18], ["createdAt": at, "n": 5e18]], big, cal: Self.london).isEmpty)
        #expect(Connections.deriveEntries([["createdAt": at, "n": 1e308], ["createdAt": at, "n": 1e308]], big, scale: 6, cal: Self.london).isEmpty)
        #expect(Connections.deriveEntries([["createdAt": at, "n": .int(.max)], ["createdAt": at, "n": .int(.max)]], big, cal: Self.london).isEmpty)
        // A whole preview of the largest stored values sums without overflow.
        let huge = Array(repeating: SyntheticEntry(date: "2026-10-01", value: .max), count: 3)
        #expect(Connections.summarizeEntries(huge).total == 3 * Double(Int.max))
    }
}
