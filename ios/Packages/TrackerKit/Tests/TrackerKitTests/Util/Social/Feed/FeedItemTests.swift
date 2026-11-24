import Foundation
import Testing
import TrackerKit

/// `FeedItem` and `FeedWords` (06 §2.1, §2.2, §3.3): feed.js's buildFeed and
/// feedItem.js's rows and words, with 06 §5.7's vectors (check-social-models'
/// "feedItem" groups, its social fixture at NOW_SOCIAL) and the web's answers
/// for drawn inputs (`js-feed-item-*.json`).
@Suite struct FeedItemTests {
    private typealias F = JSAnalyticsFixture
    private static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    private static let en = Locale(identifier: "en_US")
    private static let de = Locale(identifier: "de_DE")
    private static let did = "did:plc:alex"
    private static let mira = "did:plc:mira"
    private static let ns = "to.atpota.tracker"
    /// NOW_SOCIAL: Sunday 18 October 2026, 20:12 in London.
    private static let now = cal.make(2026, 9, 18, 20, 12)

    /// check-social-models' `at(day, hh, mm)`: a local moment of October 2026, as ISO.
    private static func at(_ day: Int, _ hh: Int, _ mm: Int) -> String {
        ISOTime.string(cal.make(2026, 9, day, hh, mm))
    }

    // MARK: - The social fixture (06 §5.0), as the exporter wrote it

    private struct Account {
        let trackers: [TrackerRef]
        let entries: [String: [EntryRef]]

        func tracker(_ rkey: String) throws -> TrackerRef {
            try #require(trackers.first { $0.rkey == rkey })
        }
    }

    private static func account(_ c: JSONObject) throws -> Account {
        let trackers = try F.rows(c["trackers"]).map { try RepoRecord(persisted: $0, defaultCollection: "the.default", did: did) }
        var entries: [String: [EntryRef]] = [:]
        for (uri, list) in try F.object(c["entriesByTracker"]) {
            entries[uri] = try F.rows(list).map { try RepoRecord(persisted: $0, defaultCollection: TrackerCollection.entry.nsid, did: did) }
        }
        return Account(trackers: trackers, entries: entries)
    }

    private static func social() throws -> Account {
        let first = try #require(try F.rows(try Fixture.load("js-feed-item-accounts")["cases"]).first)
        #expect(first["name"]?.stringValue == "check-social-models")
        return try account(first)
    }

    /// `byId`: `mine(…, includeUnlisted: true)` keyed by `rkey ?? id`.
    private static func byId(_ a: Account) -> [String: FeedItem] {
        var out: [String: FeedItem] = [:]
        for it in FeedItem.mine(trackers: a.trackers, entriesByTracker: a.entries, did: did, handle: "alex.test", now: now,
                                includeUnlisted: true) {
            out[it.rkey ?? it.id] = it
        }
        return out
    }

    private static func item(_ row: JSONObject) -> FeedItem {
        var row = row
        if row["id"] == nil { row["id"] = "x" }
        return FeedItem(row: row)!
    }

    // MARK: - 06 §5.7: the words

    @Test func entryTextReadsAFigureAWordOrTheFirstWords() throws {
        let b = Self.byId(try Self.social())
        func text(_ key: String) -> String { FeedWords.entryText(b[key], locale: Self.en) }
        #expect(text("r2") == "5.9 km")
        #expect(text("w1") == "6 glasses")
        #expect(text("s1") == "Done" && text("s2") == "Not done")
        for (result, word) in [("win", "Won"), ("loss", "Lost"), ("draw", "Drew")] {
            #expect(FeedWords.entryText(Self.item(["substrate": "game", "result": .string(result)]), locale: Self.en) == word)
        }
        #expect(FeedWords.entryText(Self.item(["substrate": "dataset", "fields": [["key": "reps", "value": 5]]]), locale: Self.en) == "A row")
        #expect(text("t1") == "1h 06m" && text("t2") == "42m")
        #expect(text("g1") == "Beds" && text("g2") == "Mulched" && text("g3") == "A note")
        #expect(text("l1") == "Squat")
        let milestone = try #require(b.values.first { $0.type == .milestone })
        #expect(FeedWords.entryText(milestone, locale: Self.en) == "Pour the base")
        #expect(FeedWords.entryText(Self.item(["type": "milestone"]), locale: Self.en) == "Step done")
        #expect(FeedWords.entryText(Self.item(["substrate": "game"]), locale: Self.en) == "A match")
        #expect(FeedWords.entryText(Self.item(["substrate": "project"]), locale: Self.en) == "A step")
        let long = FeedWords.entryText(Self.item(["substrate": "list", "note": .string(String(repeating: "x", count: 40))]), locale: Self.en)
        #expect(long.utf16.count == 26 && long.hasSuffix("…"))
        #expect(FeedWords.entryText(nil, locale: Self.en) == "")
    }

    @Test func detailWhoTrackClockStampAndEngagement() throws {
        let b = Self.byId(try Self.social())
        #expect(FeedWords.detailText(b["g1"]) == "Beds · Canal loop, finally dry")
        #expect(FeedWords.detailText(b["l1"]) == "Felt good · Squat · 5")
        #expect(FeedWords.detailText(b["t1"]) == "Papers" && FeedWords.detailText(b["r2"]) == "Canal loop")

        #expect(FeedWords.who(Self.item(["actorDid": .string(Self.did)]), myDid: Self.did) == "you")
        #expect(FeedWords.who(Self.item(["actorHandle": "mira.test"]), myDid: nil) == "@mira.test")
        #expect(FeedWords.who(Self.item(["actorName": "Mira"]), myDid: nil) == "Mira")
        #expect(FeedWords.who(Self.item([:]), myDid: nil) == "someone")

        #expect(FeedWords.track(b["t1"]) == "Reading · Papers" && FeedWords.track(b["g1"]) == "Garden log")
        #expect(FeedWords.track(Self.item([:])) == "a tracker")

        #expect(FeedWords.clock(b["t1"], cal: Self.cal) == "18:00" && FeedWords.clock(b["r2"], cal: Self.cal) == "07:40")
        #expect(FeedWords.clock(Self.item([:]), cal: Self.cal) == "")
        #expect(FeedWords.stamp(Self.at(17, 7, 40), cal: Self.cal) == "Sat 07:40" && FeedWords.stamp("nope", cal: Self.cal) == "")

        #expect(FeedWords.engagementWord(Self.item(["likeCount": 2, "commentCount": 1])) == "2 likes · 1 reply")
        #expect(FeedWords.engagementWord(Self.item(["likeCount": 1, "commentCount": 3])) == "1 like · 3 replies")
        #expect(FeedWords.engagementWord(Self.item([:])) == "")

        let milestone = b.values.first { $0.type == .milestone }
        #expect(FeedWords.isTextPayload(b["g1"]) && FeedWords.isTextPayload(b["l1"]) && !FeedWords.isTextPayload(b["r2"]))
        #expect(FeedWords.isNotes(b["g1"]) && FeedWords.isNotes(milestone) && FeedWords.isNotes(Self.item(["substrate": "game"])))
        #expect(!FeedWords.isNotes(b["t1"]) && !FeedWords.isNotes(b["r2"]))
    }

    // MARK: - 06 §5.7: your own items, the privacy gate

    @Test func mineLeavesOutWhatTheFeedWouldNeverShow() throws {
        let a = try Self.social()
        let total: (TrackerRef, [EntryRef], String, Date) -> String? = { t, e, d, _ in "\(e.count) for \(t.value["name"]?.stringValue ?? "") on \(d)" }
        let all = FeedItem.mine(trackers: a.trackers, entriesByTracker: a.entries, did: Self.did, handle: "alex.test", now: Self.now,
                                includeUnlisted: true, totalOf: total)
        let pub = FeedItem.mine(trackers: a.trackers, entriesByTracker: a.entries, did: Self.did, handle: "alex.test", now: Self.now,
                                totalOf: total)
        func keys(_ list: [FeedItem]) -> [String] { list.map { $0.rkey ?? $0.id } }
        #expect(!keys(all).contains("r4"))
        #expect(keys(all).contains("r3") && keys(all).contains("m1") && keys(all).contains("x1"))
        #expect(!keys(pub).contains("r3") && !keys(pub).contains("m1") && !keys(pub).contains("x1"))
        #expect(keys(pub) == keys(all).filter { !["r3", "m1", "x1"].contains($0) })
        #expect(pub.allSatisfy { $0.mine && $0.actorDid == Self.did && $0.actorHandle == "alex.test" })
        #expect(all.allSatisfy { $0.mine && $0.actorDid == Self.did && $0.actorHandle == "alex.test" })
        #expect(pub.first { $0.rkey == "r2" }?.total == "4 for Run on 2026-10-18")
        let run = try a.tracker("run")
        #expect(FeedItem.mine(trackers: [run], entriesByTracker: a.entries, now: Self.now).allSatisfy { $0.total == "" })
        // Only r1, s2, t2, l1 and the step, in Node's order.
        let bounded = FeedItem.mine(trackers: a.trackers, entriesByTracker: a.entries, from: "2026-10-17", to: "2026-10-17", now: Self.now)
        #expect(keys(bounded) == ["t2", "l1", "at://\(Self.did)/\(Self.ns).project/shed-ms-m1", "s2", "r1"])
    }

    /// One public tracker with 8,000 entries (some years of a journal).
    /// Node: 8,000 items, newest first, each with its own entry. Each
    /// tracker's entries are indexed by rkey once: a scan for every item
    /// grows with the square of the entries (112 ms at 2,000 on a release
    /// build, 1.6 s at 3,000 in a debug test run), which the time bound
    /// catches; indexed, a debug run takes about half a second.
    @Test func aLongHistoryIsReadInOnePass() {
        let t = RepoRecord(uri: "at://\(Self.did)/\(Self.ns).number/long", rkey: "long", collection: "\(Self.ns).number",
                           value: ["name": "Long", "visibility": "public", "inputMethod": "toggle"])
        let entries = (0..<8000).map { i in
            RepoRecord(uri: "at://\(Self.did)/\(Self.ns).entry/e\(i)", rkey: "e\(i)", collection: TrackerCollection.entry.nsid,
                       value: ["date": .string(Self.cal.dayKey(Self.cal.addingDays(-i, to: Self.now))), "value": 1])
        }
        var items: [FeedItem] = []
        let took = CPUTime.measure {
            items = FeedItem.mine(trackers: [t], entriesByTracker: [t.uri: entries], now: Self.now)
        }
        #expect(items.count == 8000 && items.first?.id == "\(t.uri)-e0" && items.last?.id == "\(t.uri)-e7999")
        #expect(items.allSatisfy { $0.entry?.rkey == $0.rkey && $0.uri == $0.entry?.uri })
        #expect(took < .seconds(3), "\(took) of CPU time")
    }

    @Test func theRunningClockIsOneLiveItem() throws {
        let a = try Self.social()
        let read = try a.tracker("read")
        let live = try #require(FeedItem.running(RunningClock(trackerUri: read.uri, startedAt: Self.at(18, 19, 30), category: "Novel"),
                                                 trackers: a.trackers, now: Self.now, did: Self.did, cal: Self.cal))
        #expect(live.live && live.value == 2520 && live.total == "42m today" && live.date == "2026-10-18" && live.id == "\(read.uri):live")
        #expect(FeedItem.running(nil, trackers: a.trackers, now: Self.now, cal: Self.cal) == nil)
        #expect(FeedItem.running(RunningClock(trackerUri: "at://x/y/z", startedAt: Self.at(18, 19, 0)), trackers: a.trackers,
                                 now: Self.now, cal: Self.cal) == nil)
    }

    /// A clock another device started a moment ahead of this one's: the
    /// seconds are +0, as `Math.max(0, -0)` gives them (Node: `Object.is(value,
    /// 0)` for a start 0.3 s after now), never -0.
    @Test func aStartJustAheadOfNowIsPlusZeroSeconds() throws {
        let a = try Self.social()
        let read = try a.tracker("read")
        let ahead = ISOTime.string(Self.now.addingTimeInterval(0.3))
        let live = try #require(FeedItem.running(RunningClock(trackerUri: read.uri, startedAt: ahead), trackers: a.trackers, now: Self.now,
                                                 cal: Self.cal))
        let secs = try #require(live.value)
        #expect(secs == 0 && secs.sign == .plus)
        #expect(live.total == "0m today")
    }

    // MARK: - 06 §5.7: records into items, and back

    @Test func someonesRecordsBecomeAnItemAndBack() throws {
        let entryURI = "at://\(Self.mira)/\(Self.ns).entry/3kabc"
        let entry = EntryValue(raw: [
            "tracker": .string("at://\(Self.mira)/\(Self.ns).number/run"), "trackerKind": "number", "date": "2026-10-18", "value": 84,
            "note": "Canal loop", "createdAt": .string(Self.at(18, 20, 12)),
        ])
        let track = TrackerValue(raw: ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1, "color": "moss", "engagement": "followers"])
        let profile = ActorSummary(did: Self.mira, handle: "mira.test", displayName: "Mira Okafor", avatar: "https://x/a.jpg")
        let it = try #require(FeedItem.fromRecords(entryURI: entryURI, entry: entry, tracker: track, profile: profile))
        #expect(it.actorDid == Self.mira && it.rkey == "3kabc" && it.id == entryURI && it.uri == entryURI)
        #expect(it.actorName == "Mira Okafor" && it.actorHandle == "mira.test" && it.actorAvatar == "https://x/a.jpg")
        #expect(it.name == "Run" && it.unit == "km" && it.scale == 1 && it.color == "moss" && it.engagement == "followers" && it.inputMethod == "value")
        #expect(FeedWords.entryText(it, locale: Self.en) == "8.4 km" && it.type == .entry && it.substrate == "number")
        let bare = try #require(FeedItem.fromRecords(entryURI: entryURI, entry: entry, tracker: nil, profile: nil, did: "did:plc:other", rkey: "r"))
        #expect(bare.name == "a tracker" && bare.actorHandle == nil && bare.actorName == nil && bare.inputMethod == nil)
        #expect(bare.actorDid == "did:plc:other" && bare.rkey == "r")
        #expect(FeedItem.fromRecords(entryURI: entryURI, entry: nil, tracker: nil, profile: nil) == nil)

        var first = it
        first.fields = nil
        var second = FeedItem(id: "at://\(Self.mira)/\(Self.ns).entry/3kdef")
        second.uri = second.id
        second.date = "2026-10-17"
        second.value = 50
        second.createdAt = Self.at(17, 8, 0)
        var third = FeedItem(id: "x")
        third.uri = "at://x/y/z"
        let back = FeedItem.entries(from: [first, second, third])
        let runUri = "at://\(Self.mira)/\(Self.ns).number/run"
        #expect(back.count == 1 && back[runUri]?.count == 1)
        let e = try #require(back[runUri]?.first)
        #expect(e.rkey == "3kabc")
        #expect(e.value == ["date": "2026-10-18", "value": 84, "createdAt": .string(Self.at(18, 20, 12)), "note": "Canal loop", "title": "", "choice": ""])

        let row = try #require(FeedItem.tracker(fromRow: DiscoveryRow(uri: "at://a/b/c", kind: "time", record: ["name": "R"])))
        #expect(row.uri == "at://a/b/c" && row.substrate == .time && row.value == ["name": "R"])
        #expect(FeedItem.tracker(fromRow: DiscoveryRow()) == nil && FeedItem.tracker(fromRow: nil) == nil)
    }

    /// An AppView row of an entry indexed with no value holds `value: null`,
    /// and entriesFromItems copies the `null`, which reads as 0 where a
    /// missing value reads as none. Node: `{ value: null, createdAt: null,
    /// … }` and `keptOnDate` true on a range of 0 to 5 for the row with
    /// `null`, `{ … }` with neither key and false for the row without. The
    /// JS's `createdAt: null` is left out here (06 §6).
    @Test func aNullValueIsCopiedBackAsNull() throws {
        let run = "at://\(Self.mira)/\(Self.ns).number/run"
        let n1 = try #require(FeedItem(row: ["id": .string("at://\(Self.mira)/\(Self.ns).entry/n1"), "uri": .string("at://\(Self.mira)/\(Self.ns).entry/n1"),
                                             "trackerUri": .string(run), "date": "2026-10-18", "value": .null, "createdAt": .null]))
        let n2 = try #require(FeedItem(row: ["id": .string("at://\(Self.mira)/\(Self.ns).entry/n2"), "trackerUri": .string(run), "date": "2026-10-17"]))
        let back = try #require(FeedItem.entries(from: [n1, n2])[run])
        #expect(back.map(\.rkey) == ["n1", "n2"])
        #expect(back[0].value == ["date": "2026-10-18", "value": .null, "note": "", "title": "", "choice": ""])
        #expect(back[1].value == ["date": "2026-10-17", "note": "", "title": "", "choice": ""])
        let t = RepoRecord(uri: run, rkey: "run", collection: "\(Self.ns).number",
                           value: ["name": "Run", "inputMethod": "value", "goal": ["type": "range", "min": 0, "max": 5]])
        let kept = Kept(cal: Self.cal, locale: Self.en)
        #expect(kept.keptOnDate(t, entries: back, date: "2026-10-18", now: Self.now) == true)
        #expect(kept.keptOnDate(t, entries: back, date: "2026-10-17", now: Self.now) == false)

        // A record's `null` value comes through buildFeed, mine and fromRecords the same way.
        let tracker = RepoRecord(uri: "at://\(Self.did)/\(Self.ns).number/run", rkey: "run", collection: "\(Self.ns).number",
                                 value: ["name": "Run", "visibility": "public"])
        let entry = RepoRecord(uri: "at://\(Self.did)/\(Self.ns).entry/e1", rkey: "e1", collection: TrackerCollection.entry.nsid,
                               value: ["date": "2026-10-18", "value": .null, "createdAt": .string(Self.at(18, 8, 0))])
        let fed = try #require(FeedItem.forEntry(tracker, entry))
        #expect(fed.value == nil && fed.valueIsNull)
        let own = FeedItem.mine(trackers: [tracker], entriesByTracker: [tracker.uri: [entry]], now: Self.now)
        #expect(own.count == 1 && own.first?.valueIsNull == true && own.first?.row["value"] == .null)
        let cold = try #require(FeedItem.fromRecords(entryURI: entry.uri, entry: EntryValue(raw: entry.value), tracker: nil, profile: nil))
        #expect(cold.value == nil && cold.valueIsNull && cold.row["value"] == .null)
        let bare = try #require(FeedItem.fromRecords(entryURI: entry.uri, entry: EntryValue(raw: ["date": "2026-10-18"]), tracker: nil, profile: nil))
        #expect(!bare.valueIsNull && bare.row["value"] == nil)
    }

    /// A URI is cut at its `/` bytes, as `split('/')` cuts it: a mark typed
    /// after a slash does not join it (Node: the rkey of
    /// `at://did:plc:m/c/\u0301r` is `\u0301r`, its DID that of
    /// `at://\u0301d/c/r` is `\u0301d`).
    @Test func aURIIsCutAtItsSlashBytes() throws {
        let entry = EntryValue(raw: ["date": "2026-10-18"])
        let cut = try #require(FeedItem.fromRecords(entryURI: "at://did:plc:m/c/\u{301}r", entry: entry, tracker: nil, profile: nil))
        #expect(cut.rkey.map(Array.init) == Array("\u{301}r") && cut.actorDid == "did:plc:m")
        let mark = try #require(FeedItem.fromRecords(entryURI: "at://\u{301}d/c/r", entry: entry, tracker: nil, profile: nil))
        #expect(mark.actorDid.map { Array($0.unicodeScalars) } == Array("\u{301}d".unicodeScalars) && mark.rkey == "r")
        var it = FeedItem(id: "x")
        it.uri = "at://did:plc:m/c/\u{301}q"
        it.trackerUri = "at://did:plc:m/t/r"
        #expect(FeedItem.entries(from: [it])["at://did:plc:m/t/r"]?.first.map { Array($0.rkey.unicodeScalars) } == Array("\u{301}q".unicodeScalars))
    }

    @Test func buildFeedSortsAFallbackStampAsTextAndDaysNewestFirst() {
        let t = RepoRecord(uri: "at://\(Self.did)/\(Self.ns).number/run", rkey: "run", collection: "\(Self.ns).number",
                           value: ["name": "Run", "inputMethod": "value", "scale": 0])
        func e(_ rkey: String, _ date: String, _ createdAt: String?) -> EntryRef {
            var value: JSONObject = ["date": .string(date), "value": 1]
            if let createdAt { value["createdAt"] = .string(createdAt) }
            return RepoRecord(uri: "at://\(Self.did)/\(Self.ns).entry/\(rkey)", rkey: rkey, collection: TrackerCollection.entry.nsid, value: value)
        }
        let days = FeedItem.buildFeed(trackers: [t], entriesByTracker: [t.uri: [
            e("a", "2026-10-17", "2026-10-17T07:40:00.000Z"), e("b", "2026-10-18", nil), e("c", "2026-10-18", "2026-10-18T07:40:00.000Z"),
            e("d", "2026-10-18", "2026-10-18T13:00:00.000Z"),
        ]])
        #expect(days.map(\.date) == ["2026-10-18", "2026-10-17"])
        // "2026-10-18T12:00:00" against the real stamps, as text.
        #expect(days[0].items.map(\.rkey) == ["d", "b", "c"])
        #expect(days[0].items[1].createdAt == "2026-10-18T12:00:00")
    }

    /// `localeCompare` puts `:` before a digit, where code units put it after.
    @Test func buildFeedOrdersStampsAsLocaleCompareDoes() {
        let t = RepoRecord(uri: "at://\(Self.did)/\(Self.ns).number/run", rkey: "run", collection: "\(Self.ns).number", value: [:])
        func e(_ rkey: String, _ createdAt: String) -> EntryRef {
            RepoRecord(uri: "at://\(Self.did)/\(Self.ns).entry/\(rkey)", rkey: rkey, collection: TrackerCollection.entry.nsid,
                       value: ["date": "2026-10-18", "createdAt": .string(createdAt)])
        }
        // Node: '2026-10-18T1:00'.localeCompare('2026-10-18T10:00') is -1.
        let days = FeedItem.buildFeed(trackers: [t], entriesByTracker: [t.uri: [e("a", "2026-10-18T1:00"), e("b", "2026-10-18T10:00")]])
        #expect(days.first?.items.map(\.rkey) == ["b", "a"])
    }

    // MARK: - The row as JSON (06 §3.3)

    /// A row that leaves out every defaulted key reads each as its default,
    /// and `null` reads the same, except that a `null` value is remembered
    /// (`valueIsNull`); numbers come through `JSONValue`.
    @Test func aRowDecodesLeniently() throws {
        let item = try TrackerJSON.decoder.decode(FeedItem.self, from: Data(#"{"id":"a"}"#.utf8))
        #expect(item == FeedItem(id: "a"))
        #expect(item.type == .entry && item.name == "" && item.title == "" && item.images == [] && !item.mine && !item.live && item.scale == 0)
        let nulls = try TrackerJSON.decoder.decode(FeedItem.self, from: Data(#"""
            {"id":"b","type":null,"title":null,"note":null,"choice":null,"images":null,"mine":null,"live":null,"actorAvatar":null,
             "name":null,"icon":null,"unit":null,"scale":null,"value":null,"result":null,"likeCount":null}
            """#.utf8))
        var nullValue = FeedItem(id: "b")
        nullValue.valueIsNull = true
        #expect(nulls == nullValue && nulls.value == nil && nulls.valueIsNull && nulls != FeedItem(id: "b"))
        #expect(nulls.row["value"] == .null && FeedItem(id: "b").row["value"] == nil)
        let numbers = try TrackerJSON.decoder.decode(FeedItem.self, from: Data(#"{"id":"c","scale":1.0,"value":2.5,"likeCount":3.0,"actorXp":12}"#.utf8))
        #expect(numbers.scale == 1 && numbers.value == 2.5 && numbers.likeCount == 3 && numbers.actorXp == 12)
        let text = try TrackerJSON.decoder.decode(FeedItem.self, from: Data(#"{"id":"d","scale":"2","value":"5","type":"milestone"}"#.utf8))
        #expect(text.scale == 0 && text.value == 5 && text.type == .milestone)
        #expect(throws: DecodingError.self) { try TrackerJSON.decoder.decode(FeedItem.self, from: Data(#"{"title":"x"}"#.utf8)) }
        #expect(FeedItem.scaleOf(9) == 9 && FeedItem.scaleOf(-1) == -1 && FeedItem.scaleOf(2.5) == 2 && FeedItem.scaleOf(.string("2")) == 0)
    }

    @Test func aRowRoundTripsAndANaNValueEqualsItself() throws {
        let b = Self.byId(try Self.social())
        for it in b.values {
            let data = try TrackerJSON.encoder.encode(it)
            #expect(try TrackerJSON.decoder.decode(FeedItem.self, from: data) == it)
            #expect(FeedItem(row: it.row) == it)
        }
        var odd = FeedItem(id: "n")
        odd.value = .nan
        #expect(odd == odd)
        var other = odd
        other.value = 1
        #expect(odd != other)
        #expect(Set([odd, odd]).count == 1)
    }

    // MARK: - The web's answers

    /// A row's keys as the exporter spells them: numbers, and the records by
    /// their URIs.
    private static func view(_ it: FeedItem) -> JSONObject {
        var row = it.row
        if let t = it.tracker { row["tracker"] = .string(t.uri) }
        if let e = it.entry { row["entry"] = .string(e.uri) }
        return row.mapValues(spelled)
    }

    private static func spelled(_ v: JSONValue) -> JSONValue {
        switch v {
        case .double(let d): return d == d.rounded() && abs(d) <= 9_007_199_254_740_992 && !(d == 0 && d.sign == .minus) ? .int(Int(d)) : .string(F.spelled(d))
        case .array(let a): return .array(a.map(spelled))
        case .object(let o): return .object(o.mapValues(spelled))
        default: return v
        }
    }

    /// What a key the JS row lacks, or holds `null` in, reads as here.
    private static let defaults: JSONObject = [
        "type": "entry", "actorAvatar": "", "name": "", "icon": "", "unit": "", "scale": 0, "title": "", "note": "", "choice": "",
        "result": "", "images": [], "mine": false, "live": false,
    ]

    private static func text(_ v: JSONValue) -> String {
        (try? TrackerJSON.encode(v)).map { String(decoding: $0, as: UTF8.self) } ?? "?"
    }

    /// entriesFromItems' entries with a `createdAt: null` left out, as the
    /// port leaves it out (06 §6 item 12). A `null` value stays.
    private static func withoutNullStamps(_ list: JSONValue) -> JSONValue {
        guard let entries = list.arrayValue else { return list }
        return .array(entries.map { e in
            guard var entry = e.objectValue, var value = entry["value"]?.objectValue, value["createdAt"] == .null else { return e }
            value["createdAt"] = nil
            entry["value"] = .object(value)
            return .object(entry)
        })
    }

    /// Compares an item with the JS's spelled one, key by key.
    private static func compare(_ it: FeedItem?, _ want: JSONValue?, _ what: String, _ rows: inout Mismatches) throws {
        guard let want, !want.isNull else {
            rows.check(it == nil ? "null" : "an item", "null", what)
            return
        }
        guard let it else {
            rows.check("null", "an item", what)
            return
        }
        let got = view(it)
        let w = try F.object(want)
        for key in Set(got.keys).union(w.keys).sorted() {
            let g = got[key] ?? defaults[key] ?? .null
            let x = w[key].flatMap { $0.isNull ? nil : $0 } ?? defaults[key] ?? .null
            rows.checkText(text(g), text(x), "\(what): \(key)")
        }
    }

    @Test func buildFeedMineAndForEntryAsTheWebMakesThem() throws {
        let fixture = try Fixture.load("js-feed-item-accounts")
        let now = try #require(F.instant(fixture["now"]))
        let options = try F.rows(fixture["options"])
        var rows = Mismatches()
        let total: (TrackerRef, [EntryRef], String, Date) -> String? = { t, e, d, now in
            switch t.value["name"]?.stringValue {
            case "Water": return ""
            case "Reading": return nil
            default: return "\(e.count) for \(jsString(t.value["name"])) on \(d) at \(JSCoreFixture.ms(now))"
            }
        }
        var items = 0
        for c in try F.rows(fixture["cases"]) {
            let name = try F.string(c["name"])
            let a = try Self.account(c)
            let days = FeedItem.buildFeed(trackers: a.trackers, entriesByTracker: a.entries)
            let wantDays = try F.lists(c["days"])
            rows.check(days.map(\.date), try wantDays.map { try F.string($0[0]) }, "\(name): days")
            for (day, want) in zip(days, wantDays) {
                let list = try F.list(want[1])
                rows.check(day.items.count, list.count, "\(name) \(day.date): items")
                for (k, (it, w)) in zip(day.items, list).enumerated() { try Self.compare(it, w, "\(name) \(day.date) #\(k)", &rows) }
                items += list.count
            }
            for (k, (o, want)) in zip(options, try F.list(c["mine"])).enumerated() {
                let got = FeedItem.mine(trackers: a.trackers, entriesByTracker: a.entries, did: o["did"]?.stringValue,
                                        handle: o["handle"]?.stringValue, from: o["from"]?.stringValue, to: o["to"]?.stringValue,
                                        now: now, includeUnlisted: o["includeUnlisted"]?.boolValue ?? false,
                                        totalOf: o["totalOf"]?.boolValue == true ? total : nil)
                let list = try F.list(want)
                if k == 0 {
                    rows.check(got.count, list.count, "\(name) mine \(k): count")
                    for (n, (it, w)) in zip(got, list).enumerated() { try Self.compare(it, w, "\(name) mine \(k) #\(n)", &rows) }
                } else {
                    let lines = got.map { "\($0.id)|\($0.uri ?? "null")|\($0.total ?? "null")" }
                    let wantLines = try list.map { try F.list($0) }.map { "\(try F.string($0[0]))|\($0[1].stringValue ?? "null")|\($0[2].stringValue ?? "null")" }
                    rows.checkLines(lines, wantLines, "\(name) mine \(k)")
                }
            }
            for pair in try F.lists(c["forEntry"]) {
                let t = a.trackers[try F.int(pair[0])]
                let e = try #require(a.entries[t.uri]?.first { $0.rkey == pair[1].stringValue })
                try Self.compare(FeedItem.forEntry(t, e), pair[2], "\(name) forEntry \(e.rkey)", &rows)
            }
        }
        Fixture.note("accounts", rows)
        if Fixture.committed { #expect(items == 129) }
        rows.report("js-feed-item-accounts")
    }

    @Test func theWordsOfARowAsTheWebWritesThem() throws {
        for (name, locale) in [("js-feed-item-texts", Self.en), ("js-feed-item-texts-de", Self.de)] {
            let fixture = try Fixture.load(name)
            var rows = Mismatches()
            for (n, r) in try F.rows(fixture["rows"]).enumerated() {
                let row = try F.object(r["item"])
                let it = Self.item(row)
                let out = try F.list(r["out"])
                let what = "\(name) row \(n) \(Self.text(.object(row)))"
                let got: [JSONValue]
                if out.count == 1 {
                    got = [.string(FeedWords.entryText(it, locale: locale))]
                } else {
                    got = [
                        .string(FeedWords.entryText(it, locale: locale)), .string(FeedWords.detailText(it)),
                        .string(FeedWords.who(it, myDid: Self.did)), .string(FeedWords.who(it, myDid: nil)), .string(FeedWords.who(it, myDid: "")),
                        .string(FeedWords.track(it)), .string(FeedWords.clock(it, cal: Self.cal)),
                        .string(FeedWords.stamp(row["createdAt"]?.stringValue, cal: Self.cal)),
                        .string(FeedWords.stamp(row["startedAt"]?.stringValue, cal: Self.cal)),
                        .string(FeedWords.engagementWord(it)), .bool(FeedWords.isTextPayload(it)), .bool(FeedWords.isNotes(it)),
                    ]
                }
                rows.check(got.count, out.count, "\(what): outputs")
                for (k, (g, w)) in zip(got, out).enumerated() { rows.checkText(Self.text(g), Self.text(w), "\(what) #\(k)") }
            }
            Fixture.note(name, rows)
            if Fixture.committed { #expect(rows.checked > 0) }
            rows.report(name)
        }
    }

    @Test func recordsIntoItemsAndBackAsTheWebReadsThem() throws {
        let fixture = try Fixture.load("js-feed-item-records")
        var rows = Mismatches()
        for (n, c) in try F.rows(fixture["fromRecords"]).enumerated() {
            let entry = c["entry"]?.objectValue
            let tracker = c["tracker"]?.objectValue
            let profile = c["profile"]?.objectValue.map {
                ActorSummary(did: "did:x", handle: $0["handle"]?.stringValue ?? "", displayName: $0["displayName"]?.stringValue ?? "",
                             avatar: $0["avatar"]?.stringValue ?? "")
            }
            let got = FeedItem.fromRecords(entryURI: entry?["uri"]?.stringValue ?? "", entry: entry.map { EntryValue(raw: $0["value"]?.objectValue ?? [:]) },
                                           tracker: tracker.map { TrackerValue(raw: $0["value"]?.objectValue ?? [:]) }, profile: profile,
                                           did: c["did"]?.stringValue, rkey: c["rkey"]?.stringValue)
            try Self.compare(got, c["out"], "fromRecords \(n)", &rows)
        }
        for (n, c) in try F.rows(fixture["entriesFromItems"]).enumerated() {
            let items = try F.rows(c["items"]).map { Self.item($0) }
            let got = FeedItem.entries(from: items)
            let want = try F.object(c["out"])
            rows.check(got.keys.sorted(), want.keys.sorted(), "entriesFromItems \(n): keys")
            for (uri, list) in want {
                let mine = (got[uri] ?? []).map { JSONValue.object(["rkey": .string($0.rkey), "value": .object($0.value.mapValues(Self.spelled))]) }
                rows.checkText(Self.text(.array(mine)), Self.text(Self.withoutNullStamps(list)), "entriesFromItems \(n): \(uri)")
            }
        }
        for (n, c) in try F.rows(fixture["trackerFromRow"]).enumerated() {
            let row = c["row"]?.objectValue.map { DiscoveryRow(row: $0) }
            let got = FeedItem.tracker(fromRow: row)
            let what = "trackerFromRow \(n) \(Self.text(c["row"] ?? .null))"
            guard let out = c["out"]?.objectValue else {
                rows.check(got == nil, true, what)
                continue
            }
            let substrate = c["deviates"]?.boolValue == true ? c["port"]?.stringValue : out["substrate"]?.stringValue
            if let substrate {
                rows.check(got?.uri, out["uri"]?.stringValue, "\(what): uri")
                rows.check(got?.substrate?.rawValue, substrate, "\(what): substrate")
                rows.checkText(got.map { Self.text(.object($0.value)) }, Self.text(out["value"] ?? .null), "\(what): value")
            } else {
                rows.check(got == nil, true, "\(what): no substrate, so no tracker")
            }
        }
        let trackers = try F.rows(fixture["runningTrackers"]).map { try RepoRecord(persisted: $0, defaultCollection: "the.default", did: Self.did) }
        for (n, c) in try F.rows(fixture["running"]).enumerated() {
            let clock = c["clock"]?.objectValue.map {
                RunningClock(trackerUri: $0["trackerUri"]?.stringValue ?? "", startedAt: $0["startedAt"]?.stringValue ?? "",
                             category: $0["category"]?.stringValue)
            }
            let now = try #require(F.instant(c["now"]))
            let got = FeedItem.running(clock, trackers: trackers, now: now, did: c["did"]?.stringValue, cal: Self.cal)
            try Self.compare(got, c["out"], "running \(n)", &rows)
        }
        Fixture.note("records", rows)
        rows.report("js-feed-item-records")
    }

    /// Reads the `js-feed-item-*.json` fixtures, written by
    /// `ios/Tools/trackerkit-data/feed-item.mjs` (Fixtures/README.md). A
    /// folder named in `TRACKERKIT_FEED_ITEM_FIXTURES` that holds the file
    /// is read instead: a larger run of the same exporter.
    private enum Fixture {
        static func load(_ name: String) throws -> JSONObject {
            var url = try #require(
                Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
                "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
            if let folder = larger {
                let other = URL(fileURLWithPath: folder).appendingPathComponent("\(name).json")
                if FileManager.default.fileExists(atPath: other.path) { url = other }
            }
            return try F.object(try TrackerJSON.decode(Data(contentsOf: url)))
        }

        static var larger: String? {
            guard let folder = ProcessInfo.processInfo.environment["TRACKERKIT_FEED_ITEM_FIXTURES"], !folder.isEmpty else { return nil }
            return folder
        }

        static var committed: Bool { larger == nil }

        static func note(_ what: String, _ rows: Mismatches) {
            guard larger != nil else { return }
            print("larger run: feed items \(what): \(rows.checked) comparisons")
        }
    }
}
