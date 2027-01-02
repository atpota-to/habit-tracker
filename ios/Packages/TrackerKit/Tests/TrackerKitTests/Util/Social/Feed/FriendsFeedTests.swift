// The Friends feed: its cards, their words, likes and gate (docs/ios/port/
// 06-utils-social.md §5.8; scripts/check-friends.mjs, and check-referrals.mjs
// for the supporter flag). 20:20 on Sunday 18 October 2026 in London. Rows
// marked Node were printed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FriendsFeedTests {
    typealias B = FriendsBench
    typealias F = FriendsFeed

    static let evening = B.miraEvening
    static let cards = cluster(B.miraEvening + B.jonasMorning + B.miraMorning)
    static let own = B.preview.own
    static let occurrence = F.occurrenceIndex(records: B.preview.records, config: B.preview.checkins, model: B.model)
    static let ownCards = cluster(own, occurrenceOf: { $0.actorDid == B.ME ? occurrence($0) : nil })

    static func cluster(_ items: [FeedItem], occurrenceOf: (FeedItem) -> FeedOccurrence? = { _ in nil },
                        leads: Set<String>? = nil) -> [FeedCardModel] {
        F.clusterItems(items, occurrenceOf: occurrenceOf, leads: leads, cal: B.cal)
    }

    static func words(_ card: FeedCardModel, _ viewer: UnitsViewer = B.metric) -> CardWords {
        F.cardWords(card, now: B.NOW, cal: B.cal, locale: B.us, viewer: viewer)
    }

    static func words(_ items: [FeedItem], _ viewer: UnitsViewer = B.metric) throws -> CardWords {
        words(try #require(cluster(items).first), viewer)
    }

    static func reading(_ item: FeedItem, _ viewer: UnitsViewer = B.metric) -> String? {
        F.itemReading(item, locale: B.us, viewer: viewer)
    }

    static func note(_ item: FeedItem, _ viewer: UnitsViewer = B.metric) -> String {
        F.itemNote(item, locale: B.us, viewer: viewer)
    }

    static func names(_ items: [FeedItem], _ viewer: UnitsViewer = B.metric) -> [EntryName] {
        F.entryNames(items, locale: B.us, viewer: viewer)
    }

    static func like(_ uri: String?) -> LikeRef {
        B.record("like", "l", ["subject": .string(uri ?? "")])
    }

    /// Mira's evening with counts, in the rows' order.
    static func counted(_ likes: [Int], mine: Int? = 0, comments: [Int] = [0, 0, 0, 0]) -> [FeedItem] {
        evening.indices.map { i in
            var item = evening[i]
            item.likeCount = likes[i]
            item.likedByMe = i == mine
            item.commentCount = comments[i]
            return item
        }
    }

    /// The same rows read cold, with no counts.
    static let coldItems = evening.map { item in
        var item = item
        item.likeCount = nil
        item.likedByMe = nil
        item.commentCount = nil
        return item
    }

    static func ownItem(_ name: String, _ date: String) throws -> FeedItem {
        try #require(own.first { $0.name == name && $0.date == date })
    }

    // MARK: Words

    @Test func whenWords() {
        let rows = [("2026-10-18T20:12:00", "20:12"), ("2026-10-17T21:02:00", "Yesterday 21:02"), ("2026-10-15T07:40:00", "Thu 07:40"),
                    ("2026-10-12T09:05:00", "Mon 09:05"), ("2026-10-11T09:05:00", "11 Oct 09:05"),
                    ("2026-10-02T09:05:00", "2 Oct 09:05"), ("2025-12-30T09:05:00", "30 Dec 2025 09:05"),
                    ("2026-10-19T09:05:00", "19 Oct 09:05")]
        for (at, words) in rows { #expect(F.whenWords(B.ms(at), now: B.NOW, cal: B.cal) == words, "\(at)") }
        #expect(F.whenWords(.nan, now: B.NOW, cal: B.cal) == "" && F.whenWords(nil, now: B.NOW, cal: B.cal) == "")
    }

    @Test func checkinWords() {
        #expect(F.checkinWords("Evening") == "Evening check-in" && F.checkinWords("Sunday check-in") == "Sunday check-in")
        #expect(F.checkinWords("") == "Check-in" && F.checkinWords(nil) == "Check-in")
    }

    /// Amounts keep the tracker's precision ("12.0 km").
    @Test func amountText() {
        let rows: [(Double?, Double, String, String)] = [
            (120, 1, "km", "12.0 km"), (84, 1, "km", "8.4 km"), (8, 0, "glasses", "8 glasses"), (715, 1, "", "71.5"),
            (1_234_567, 2, "km", "12,345.67 km"), (5, 3, "", "0.01"), (12345, 0, "", "12,345"), (nil, 1, "km", "0.0 km"),
            (15, 9, "", "0.00"),
        ]
        for (stored, scale, unit, words) in rows {
            #expect(F.amountText(stored, scale: scale, unit: unit, locale: B.us) == words)
        }
    }

    @Test func readings() {
        func number(_ method: String, _ value: Double?, scale: Int = 0, unit: String = "", target: Double? = nil,
                    labels: [String]? = nil, min: Int? = nil) -> FeedItem {
            FeedItem(id: "x", substrate: "number", inputMethod: method, unit: unit, scale: scale, value: value, target: target,
                     ratingLabels: labels, ratingMin: min)
        }
        let rows: [(FeedItem, String?)] = [
            (number("value", 84, scale: 1, unit: "km"), "8.4 km"), (number("value", 714, scale: 1, unit: "kg"), "71.4 kg"),
            (number("value", nil), ""), (number("counter", 8, target: 8), "8 of 8"),
            (number("counter", 6, unit: "glasses"), "6 glasses"), (number("counter", 1500, unit: "ml", target: 2000.5), "1,500 of 2,000.5"),
            (number("toggle", 1), ""), (number("toggle", 2), ""), (number("toggle", 0), nil),
            (number("rating", 4), "Good"), (number("rating", 2, labels: ["Bad", "Fine", "Grand"], min: 1), "Fine"),
            (number("rating", 0, labels: ["Zero", "One"], min: 0), "Zero"), (number("rating", 7), "7"),
            (number("rating", 3, scale: 1), "0.3"),
            (FeedItem(id: "x", substrate: "time", value: 2400), "40m"), (FeedItem(id: "x", substrate: "time", value: 4200), "1h 10m"),
            (FeedItem(id: "x", substrate: "list", value: 1, note: "Picked chard"), ""),
            (FeedItem(id: "x", substrate: "list", value: 1, choice: "Weeded"), "Weeded"),
            (FeedItem(id: "x", substrate: "dataset"), ""), (FeedItem(id: "x", substrate: "game", result: "win"), "Won"),
            (FeedItem(id: "x", substrate: "game", result: "x"), ""), (FeedItem(id: "x", type: .milestone), "A step"),
            (FeedItem(id: "x", substrate: "project", title: "Walls"), "Walls"),
        ]
        // The same words in either system: nothing here is measured.
        for viewer in [B.metric, B.imperial] {
            for (item, words) in rows { #expect(Self.reading(item, viewer) == words, "\(item)") }
        }
        #expect(F.itemReading(nil, locale: B.us, viewer: B.metric) == nil)
    }

    @Test func notes() {
        #expect(Self.note(FeedItem(id: "x", substrate: "number", note: "  Canal loop, finally dry. ")) == "Canal loop, finally dry.")
        #expect(Self.note(FeedItem(id: "x", substrate: "list", title: "Bed three", note: "Garlic in.")) == "Bed three · Garlic in.")
        func defs(_ keys: [String]) -> [FieldDef] {
            let all: [String: JSONObject] = [
                "exercise": ["key": "exercise", "label": "Exercise", "type": "text"],
                "sets": ["key": "sets", "label": "Sets", "type": "number"], "reps": ["key": "reps", "label": "Reps", "type": "number"],
                "weight": ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1],
            ]
            return keys.map { FieldDef(raw: all[$0]!) }
        }
        func values(_ rows: [JSONObject]) -> [FieldValue] { rows.map(FieldValue.init(raw:)) }
        let squat = values([["key": "exercise", "text": "Squat"], ["key": "sets", "value": 5], ["key": "weight", "value": 800]])
        #expect(Self.note(FeedItem(id: "x", substrate: "dataset", fieldSchema: defs(["exercise", "sets", "weight"]), fields: squat))
            == "Squat · 5 · 80 kg")
        #expect(Self.note(FeedItem(id: "x", substrate: "dataset", fields: values([["key": "exercise", "text": "Squat"]]))) == "")
        let bench = values([["key": "exercise", "text": "Bench"], ["key": "sets", "value": 5], ["key": "reps", "value": 5],
                            ["key": "weight", "value": 525]])
        let lift = defs(["exercise", "sets", "reps", "weight"])
        for viewer in [B.metric, B.imperial] {
            #expect(F.rowWords(lift, bench, locale: B.us, viewer: viewer) == "Bench · 5 × 5 · 52.5 kg")
            #expect(Self.note(FeedItem(id: "x", substrate: "dataset", fieldSchema: lift, fields: bench), viewer) == "Bench · 5 × 5 · 52.5 kg")
        }
    }

    /// Two columns whose keys only look alike ("é" composed and not) are two
    /// columns: a private one's value never prints as the public one's (Node).
    @Test func lookalikeColumns() {
        let composed = "\u{E9}", apart = "e\u{301}"
        func column(_ key: String, _ visibility: String = "public") -> FieldDef {
            FieldDef(raw: ["key": .string(key), "type": "number", "visibility": .string(visibility)])
        }
        func words(_ schema: [FieldDef], _ values: [(String, Int)]) -> String {
            F.rowWords(schema, values.map { FieldValue(raw: ["key": .string($0.0), "value": .int($0.1)]) },
                       locale: B.us, viewer: B.metric)
        }
        let half = [column(composed), column(apart, "private")]
        #expect(words(half, [(apart, 7)]) == "")
        #expect(words(half, [(composed, 5), (apart, 7)]) == "5")
        #expect(words([column(composed), column(apart)], [(composed, 5), (apart, 7)]) == "5 × 7")
    }

    /// A reach on the day, never a weekly sum.
    @Test func dailyTarget() throws {
        #expect(F.dailyTarget(try B.preview.tracker("Water").tracker) == 8)
        for name in ["Run", "Mood"] { #expect(F.dailyTarget(try B.preview.tracker(name).tracker) == nil) }
        func target(_ goal: JSONObject, scale: Int = 0) -> Double? {
            F.dailyTarget(TrackerValue(raw: ["scale": .int(scale), "goal": .object(goal)]))
        }
        #expect(target(["type": "reach", "targetValue": 80], scale: 1) == 8)
        #expect(target(["type": "reach", "targetValue": 8, "aggregation": "sum", "period": "day"]) == 8)
        let none: [JSONObject] = [
            ["type": "reach", "targetValue": 80, "period": "week"], ["type": "reach", "targetValue": 8, "aggregation": "sum"],
            ["type": "reach", "targetValue": 8, "direction": "decrease"], ["type": "reach", "targetValue": 0],
            ["type": "reach", "targetValue": 8, "aggregation": "mean"], ["type": "streak", "targetValue": 8],
        ]
        for goal in none { #expect(target(goal) == nil, "\(goal)") }
        #expect(F.dailyTarget(nil) == nil)
    }

    @Test func lists() {
        #expect(F.listWords(["Run", "Water", "Stretch"]) == "Run, Water and Stretch")
        #expect(F.listWords([]) == "" && F.listWords(["a", "", "b"]) == "a and b" && F.listWords(["a"]) == "a")
        #expect(F.offProfileWords([], total: 3) == nil)
        #expect(F.offProfileWords(["Mood"], total: 1) == "This check-in is off your profile. Replies are public.")
        #expect(F.offProfileWords(["Mood"], total: 3) == "Mood is off your profile. The rest, and replies, are public.")
        #expect(F.offProfileWords(["Mood", "Weight"], total: 3)
            == "Mood and Weight are off your profile. The rest, and replies, are public.")
    }

    // MARK: Other people's cards

    /// A person's sitting is one card, led by its earliest entry.
    @Test func session() throws {
        #expect(Self.cards.count == 3)
        let card = Self.cards[0], w = Self.words(card)
        #expect(card.actorDid == B.mira.did && w.meta == "20:12" && w.shown)
        #expect(w.chips.map(\.text) == ["Run 8.4 km", "Water 8 glasses", "Meditate", "Reading 40m"])
        #expect(w.chips.map(\.color) == ["brick", "slate", "moss", "plum"])
        #expect(w.notes == [CardNote(id: "\(Self.evening[0].id)-note", tracker: "Run", color: "brick",
                                     text: "Canal loop, finally dry.")])
        #expect(card.lead.uri == Self.evening[0].uri)

        // Hours apart is another card; one tracker names itself.
        let miras = Self.cards.filter { $0.actorDid == B.mira.did }
        #expect(miras.count == 2 && Self.words(miras[1]).meta == "Stretch · 07:40")
        // A recorded miss is left off, and no colour is grey.
        let jonas = Self.words(try #require(Self.cards.first { $0.actorDid == B.jonas.did }))
        #expect(jonas.chips.map(\.text) == ["Run 12.0 km", "Sleep 6h 50m", "Stretch"] && jonas.chips[1].color == "grey")
        let miss = B.row(30, B.jonas, "Pushups", "kraft", inputMethod: "toggle", value: 0, at: "2026-10-18T09:00:00")
        #expect(try !Self.words([miss]).shown)
        #expect(!F.cardWords(nil, now: B.NOW, cal: B.cal, locale: B.us, viewer: B.metric).shown)
    }

    /// Written at their day's noon in UTC, with no time of their own, and none
    /// from the index: a card of automatic figures says its day, never a clock.
    @Test func automaticFigures() throws {
        func songs(_ date: String, _ createdAt: String? = nil, startedAt: String? = nil) -> FeedItem {
            var item = B.row(40, B.mira, "Songs", "plum", inputMethod: "counter", value: 3, at: createdAt ?? "\(date)T12:00:00.000Z")
            item.date = date
            item.startedAt = startedAt
            item.indexedAt = nil
            return item
        }
        let rows = [("2026-10-18", "Today"), ("2026-10-17", "Yesterday"), ("2026-10-15", "Thu"), ("2026-10-02", "2 Oct"),
                    ("2025-12-30", "30 Dec 2025")]
        for (date, words) in rows { #expect(try Self.words([songs(date)]).meta == "Songs · \(words)") }
        #expect(try Self.words([songs("2026-10-18", "2026-10-18T12:00:00+00:00")]).meta == "Songs · Today", "as the AppView writes the stamp")
        #expect(try Self.words([songs("2026-10-18", startedAt: "2026-10-18T12:00:00.000Z")]).meta == "Songs · 13:00", "what started then did")
    }

    /// One written at its day's noon in UTC, and when the index last got it
    /// (local).
    static func counted(_ n: Int, _ person: FriendsBench.Person, _ name: String, _ date: String, heard: String) -> FeedItem {
        var item = B.row(n, person, name, "plum", inputMethod: "counter", value: 3, at: "\(date)T12:00:00.000Z")
        item.date = date
        item.indexedAt = ISOTime.string(JSEpoch.date(ms: Int(B.ms(heard))))
        return item
    }

    /// An automatic figure is when it was counted, in its words and its place.
    @Test func countedFigures() {
        func said(_ items: [FeedItem]) -> [String] {
            Self.cluster(items).map { "\($0.actorDid == B.mira.did ? "Mira" : "Jonas"): \(Self.words($0).meta)" }
        }
        let coffee = B.row(42, B.mira, "Coffee", "kraft", inputMethod: "counter", value: 1, at: "2026-10-18T16:39:00")
        let water = B.row(43, B.jonas, "Water", "slate", inputMethod: "counter", value: 3, at: "2026-10-18T07:23:00")
        #expect(said([Self.counted(44, B.mira, "Songs", "2026-10-18", heard: "2026-10-18T16:57:00"), coffee,
                      Self.counted(45, B.jonas, "Posts", "2026-10-18", heard: "2026-10-18T13:29:00"), water])
            == ["Mira: Songs · 16:57", "Mira: Coffee · 16:39", "Jonas: Posts · 13:29", "Jonas: Water · 07:23"])
        #expect(said([Self.counted(46, B.mira, "Songs", "2026-10-17", heard: "2026-10-17T21:10:00")]) == ["Mira: Songs · Yesterday 21:10"])
        // Yesterday counted to its end this morning: yesterday's, at the top of it, and no time.
        let late = B.row(47, B.jonas, "Water", "slate", inputMethod: "counter", value: 3, at: "2026-10-17T22:00:00")
        #expect(said([late, Self.counted(48, B.mira, "Songs", "2026-10-17", heard: "2026-10-18T08:02:00"), water])
            == ["Jonas: Water · 07:23", "Mira: Songs · Yesterday", "Jonas: Water · Yesterday 22:00"])
        let last = Self.counted(49, B.mira, "Songs", "2026-10-17", heard: "2026-10-17T23:59:59.999")
        #expect(F.itemTime(last, cal: B.cal) == B.ms("2026-10-18T00:00:00") - 1, "the day's last moment is still its own")
        #expect(said([last]) == ["Mira: Songs · Yesterday 23:59"])
    }

    /// What was counted in a day is one card, apart from what was logged by
    /// hand, and its likes and replies hang off the same entry whichever was
    /// counted last.
    @Test func aDaysCounts() throws {
        let journal = B.row(50, B.mira, "Journal", "kraft", substrate: "list", value: 1, note: "Rain.", at: "2026-10-18T15:48:00")
        let reading = B.row(51, B.mira, "Reading", "plum", substrate: "time", inputMethod: "clock", value: 600, at: "2026-10-18T15:36:00")
        let posts = Self.counted(53, B.mira, "Posts", "2026-10-18", heard: "2026-10-18T11:02:00")
        var threads: Set<String> = []
        for (heard, order) in [("15:47", ["Posts", "Songs"]), ("16:20", ["Posts", "Songs"]), ("09:00", ["Songs", "Posts"])] {
            let songs = Self.counted(52, B.mira, "Songs", "2026-10-18", heard: "2026-10-18T\(heard):00")
            let cards = Self.cluster([songs, journal, posts, reading])
            #expect(cards.count == 2)
            let hers = try #require(cards.first { $0.items.contains { $0.uri == journal.uri } })
            #expect(hers.items.map(\.name) == ["Reading", "Journal"] && hers.lead.uri == reading.uri && Self.words(hers).meta == "15:48")
            let counts = try #require(cards.first { $0.id != hers.id })
            #expect(counts.items.map(\.name) == order && Self.words(counts).meta == max(heard, "11:02"))
            threads.insert("\(counts.id) \(counts.lead.uri ?? "")")
        }
        #expect(threads.count == 1)
        #expect(Self.cluster([Self.counted(54, B.mira, "Songs", "2026-10-18", heard: "2026-10-18T00:10:00"),
                              Self.counted(55, B.mira, "Songs", "2026-10-17", heard: "2026-10-17T23:55:00")]).count == 2, "a day each")
    }

    /// One of what a source counts reads singular wherever someone else's is
    /// shown; a unit its owner typed is theirs.
    @Test func oneOfWhatASourceCounts() throws {
        let posts: JSONObject = ["name": "Bluesky posts", "inputMethod": "value", "unit": "posts",
                                 "connection": ["collection": "app.bsky.feed.post", "metric": "count"]]
        func item(_ value: Double, _ record: JSONObject) -> FeedItem {
            var item = Self.counted(56, B.mira, "Bluesky posts", "2026-10-18", heard: "2026-10-18T16:57:00")
            (item.inputMethod, item.unit, item.value) = ("value", record["unit"]?.stringValue ?? "", value)
            item.connection = record["connection"]?.objectValue
            return item
        }
        func chip(_ value: Double, _ record: JSONObject) throws -> String? { try Self.words([item(value, record)]).chips.first?.text }
        #expect(try [1, 2, 0].map { try chip($0, posts) } == ["Bluesky posts 1 post", "Bluesky posts 2 posts", "Bluesky posts 0 posts"])
        #expect(FeedWords.entryText(item(1, posts), locale: B.us, viewer: B.metric) == "1 post")
        var typed = posts, far = posts
        typed["connection"] = nil
        far["unit"] = "km"
        #expect(try chip(1, typed) == "Bluesky posts 1 posts" && chip(1, far) == "Bluesky posts 1 km")
        // Read cold off their host, kept as JSON and read back.
        let uri = "at://\(B.mira.did)/\(B.NS).number/posts"
        let entry = EntryValue(raw: ["tracker": .string(uri), "trackerKind": "number", "date": "2026-10-18", "value": 1,
                                     "createdAt": "2026-10-18T12:00:00.000Z"])
        let cold = try #require(FeedItem.fromRecords(entryURI: "at://\(B.mira.did)/\(B.NS).entry/p1", entry: entry,
                                                     tracker: TrackerValue(raw: posts), profile: nil))
        let kept = try JSONDecoder().decode(FeedItem.self, from: JSONEncoder().encode(cold))
        #expect(kept == cold && Self.reading(cold) == "1 post" && Self.reading(kept) == "1 post")
    }

    @Test func splits() throws {
        let late = [B.row(31, B.jonas, "Reading", substrate: "time", inputMethod: "clock", value: 600, at: "2026-10-17T23:50:00"),
                    B.row(32, B.jonas, "Water", inputMethod: "counter", value: 2, at: "2026-10-18T00:10:00")]
        #expect(Self.cluster(late).count == 2)
        #expect(Self.cluster([]).isEmpty)
    }

    // MARK: A sitting, and what is on it (D-59; check-friends.mjs)

    static func guitar(_ n: Int, _ time: String, _ minutes: Double, note: String = "") -> FeedItem {
        B.row(n, B.jonas, "Guitar", "plum", substrate: "time", inputMethod: "clock", value: minutes * 60, note: note,
              at: "2026-10-18T\(time):00", trackerUri: "at://j/time/g")
    }

    static func reads(_ n: Int, _ time: String, value: Double = 1, note: String = "Light Bringer", who: FriendsBench.Person = B.jonas,
                      tracker: String = "at://j/number/r") -> FeedItem {
        B.row(n, who, "Reading", "mustard", inputMethod: "toggle", value: value, note: note, at: "2026-10-18T\(time):00", trackerUri: tracker)
    }

    static func lines(_ items: [FeedItem]) throws -> [String] {
        try words(items).notes.map { "On \($0.tracker) \($0.text)" }
    }

    @Test func aSittingEndsAfterAQuietQuarterHour() {
        func water(_ n: Int, _ time: String) -> FeedItem {
            B.row(n, B.jonas, "Water", "slate", inputMethod: "counter", value: 2, at: "2026-10-18T\(time):00", trackerUri: "at://j/number/w\(n)")
        }
        func times(_ items: [FeedItem]) -> [[String]] { Self.cluster(items).map { $0.items.map { String($0.createdAt!.dropFirst(11).prefix(5)) } } }
        #expect(times([water(50, "10:00"), water(51, "10:15")]) == [["10:00", "10:15"]])
        #expect(times([water(50, "10:00"), water(51, "10:16")]) == [["10:16"], ["10:00"]])
        #expect(times([water(50, "10:00"), water(51, "10:12"), water(52, "10:24"), water(53, "10:36")]) == [["10:00", "10:12", "10:24", "10:36"]])
        // Something newer never takes an older card apart.
        let two = [water(50, "10:00"), water(51, "10:14")], before = Self.cluster(two), after = Self.cluster(two + [water(52, "10:40")])
        #expect(after.count == 2 && after[1].id == before[0].id && after[1].items.count == 2)
        // A card's own entries, handed to its page, whenever they were logged.
        #expect(F.clusterItems([water(50, "10:00"), water(51, "23:00"), B.miraEvening[0]], gapMin: .infinity, cal: B.cal).count == 2)
    }

    @Test func aLineForEachLog() throws {
        let two = [Self.guitar(33, "18:00", 20, note: "Scales"), Self.guitar(34, "18:12", 25)]
        #expect(try Self.words(two).chips.map(\.text) == ["Guitar 45m"])
        #expect(try Self.lines(two) == ["On Guitar 18:00 · 20m · Scales", "On Guitar 18:12 · 25m"])
        // Beside something logged once, which keeps the line it had.
        let walk = B.row(35, B.jonas, "Walk", "moss", inputMethod: "toggle", value: 1, note: "Round the park", at: "2026-10-18T18:05:00")
        let both = [Self.guitar(33, "18:00", 20), Self.guitar(34, "18:12", 25), walk]
        #expect(try Self.words(both).chips.map(\.text) == ["Guitar 45m", "Walk"])
        #expect(try Self.lines(both) == ["On Guitar 18:00 · 20m", "On Walk Round the park", "On Guitar 18:12 · 25m"])
        #expect(try Self.lines([Self.guitar(33, "18:00", 20)]).isEmpty)
        // Nothing to add up: the chip is the name, and each line its own reading.
        func bed(_ n: Int, _ time: String, _ choice: String, _ note: String = "") -> FeedItem {
            B.row(n, B.jonas, "Garden", "moss", substrate: "list", value: 1, note: note, at: "2026-10-18T\(time):00", choice: choice,
                  trackerUri: "at://j/list/b")
        }
        let garden = [bed(36, "09:00", "Weeded"), bed(37, "09:10", "Watered", "Beans")]
        #expect(try Self.words(garden).chips.map(\.text) == ["Garden"])
        #expect(try Self.lines(garden) == ["On Garden 09:00 · Weeded", "On Garden 09:10 · Watered · Beans"])
        #expect(try Self.words([garden[0]]).chips.map(\.text) == ["Garden Weeded"])
        // Rows answered together: the same minute on every line would say nothing.
        func lift(_ n: Int, _ time: String, _ exercise: String) -> FeedItem {
            B.row(n, B.jonas, "Strength", "plum", substrate: "dataset", at: "2026-10-18T\(time)",
                  fields: [["key": "exercise", "text": .string(exercise)], ["key": "sets", "value": 5]],
                  schema: [["key": "exercise", "label": "Exercise", "type": "text"], ["key": "sets", "label": "Sets", "type": "number"]])
        }
        #expect(try Self.lines([lift(38, "19:00:01", "Squat"), lift(39, "19:00:02", "Bench")]) == ["On Strength Squat · 5", "On Strength Bench · 5"])
        #expect(try Self.lines([lift(38, "19:00:01", "Squat"), lift(39, "19:08:00", "Bench")])
            == ["On Strength 19:00 · Squat · 5", "On Strength 19:08 · Bench · 5"])
    }

    /// The case it came from: ticked in the app, then again by another one 18
    /// minutes later.
    @Test func aYesSaidTwiceShowsOnce() throws {
        let first = Self.reads(60, "13:43")
        let cards = Self.cluster([Self.reads(61, "14:01"), first])
        #expect(cards.count == 1 && cards[0].items.map(\.uri) == [first.uri])
        let words = Self.words(cards[0])
        #expect(words.meta == "Reading · 13:43" && words.chips.map(\.text) == ["Reading"] && words.notes.map(\.text) == ["Light Bringer"])
        // Anything that says more stands: other words, another day, another tracker, another person.
        #expect(try Self.lines([first, Self.reads(61, "13:50", note: "Dark Age")])
            == ["On Reading 13:43 · Light Bringer", "On Reading 13:50 · Dark Age"])
        var yesterday = Self.reads(61, "00:10")
        yesterday.date = "2026-10-17"
        #expect(Self.cluster([first, yesterday]).count == 2)
        #expect(Self.cluster([first, Self.reads(61, "13:44", tracker: "at://j/number/other")])[0].items.count == 2)
        #expect(Self.cluster([first, Self.reads(61, "13:44", who: B.mira)]).count == 2)
        // Only a yes: a count or a session may be two.
        #expect(try Self.words([Self.reads(61, "13:40", value: 0), first]).meta == "Reading · 13:43")
        #expect(Self.cluster([Self.guitar(33, "18:00", 20), Self.guitar(34, "18:10", 20)])[0].items.count == 2)
    }

    /// Of a yes said twice, the one a check-in asked for stands, then the one
    /// already shown.
    @Test func whichYesStands() throws {
        let script = Self.reads(60, "07:00"), answer = Self.reads(61, "07:40")
        let morning = FeedOccurrence(key: "morning-2026-10-18-1", name: "Morning check-in", at: "2026-10-18T07:42:00", date: "2026-10-18", checkin: "morning")
        let cards = Self.cluster([script, answer], occurrenceOf: { $0.uri == answer.uri ? morning : nil })
        #expect(cards.count == 1 && cards[0].lead.uri == answer.uri && Self.words(cards[0]).meta == "Morning check-in · 07:42")
        // Show older brings the first one under a card already up: it stays as it was.
        let up = Self.cluster([answer])[0], still = Self.cluster([answer, script], leads: [answer.uri!])
        #expect(still.count == 1 && still[0].id == up.id && still[0].at == up.at)
    }

    /// Show older pulling an earlier entry into a card keeps its id and lead.
    @Test func leads() {
        let page1 = Self.cluster(Array(Self.evening[2...]))
        let both = Self.cluster(Self.evening, leads: Set(page1.compactMap(\.lead.uri)))
        #expect(both[0].id == page1[0].id && both[0].lead.uri == page1[0].lead.uri && both[0].items.count == 4)
        #expect(Self.cluster(Self.evening)[0].lead.uri == Self.evening[0].uri)
    }

    // MARK: Likes and figures

    @Test func likes() throws {
        let card = try #require(Self.cluster(Self.counted([3, 0, 0, 1])).first)
        let first = Self.evening[0].uri!, last = Self.evening[3].uri!
        #expect(F.cardLikes(card, likes: [Self.like(first)]) == CardLikes(liked: true, count: 4, likedUris: [first]))
        #expect(F.cardLikes(card, likes: []) == CardLikes(liked: false, count: 3, likedUris: []))
        let both = F.cardLikes(card, likes: [Self.like(first), Self.like(last)])
        #expect(both.liked && both.count == 5 && Set(both.likedUris) == [first, last])
        #expect(F.cardLikes(nil, likes: [Self.like(first)]) == CardLikes(liked: false, count: 0, likedUris: []))

        // Until the store has read your likes, the AppView's word on yours stands.
        let early = try #require(Self.cluster(Self.counted([3, 0, 0, 0])).first)
        #expect(F.cardLikes(early, likes: [], known: false) == CardLikes(liked: true, count: 3, likedUris: [first]))
        #expect(F.cardLikes(early, likes: []) == CardLikes(liked: false, count: 2, likedUris: []))
        #expect(F.cardLikes(early, likes: [], known: false, unliked: [first]) == CardLikes(liked: false, count: 2, likedUris: []))
    }

    /// A card of thousands of entries, every one liked: each entry looks its
    /// like up, where walking them all for each took half a minute.
    @Test(.timeLimit(.minutes(1))) func manyLikes() throws {
        let items = (0 ..< 4000).map { i in
            var item = Self.evening[0]
            item.uri = "at://\(B.mira.did)/\(B.NS).entry/e\(i)"
            item.likeCount = 2
            item.likedByMe = false
            return item
        }
        let card = try #require(Self.cluster(items).first), likes = items.map { Self.like($0.uri) }
        let start = ContinuousClock.now
        let all = F.cardLikes(card, likes: likes)
        #expect(ContinuousClock.now - start < .seconds(8))
        #expect(card.items.count == 4000 && all.liked && all.count == 12000 && all.likedUris == card.items.compactMap(\.uri))
        #expect(F.cardFigures(card, likes: likes).likes == 12000)
    }

    /// A figure prints only where the app knows it.
    @Test func figures() throws {
        let card = try #require(Self.cluster(Self.counted([3, 0, 0, 1], comments: [2, 0, 0, 0])).first)
        let first = Self.evening[0].uri!, mine = [Self.like(first)]
        #expect(F.cardFigures(card, likes: mine, known: false) == CardFigures(liked: true, likedUris: [first], likes: nil, replies: nil))
        #expect(F.cardFigures(card, likes: mine) == CardFigures(liked: true, likedUris: [first], likes: 4, replies: 2))
        #expect(F.cardFigures(card, likes: mine, threadCount: 3).replies == 3)
        let open = F.cardFigures(card, likes: mine, thread: ThreadReading(loaded: true, likeCount: 5, replies: 4))
        #expect(open.likes == 6 && open.replies == 4)
        #expect(F.cardFigures(card, likes: mine, thread: ThreadReading(loaded: false, likeCount: 0, replies: 0)).likes == 4)
        #expect(F.cardFigures(card, likes: [], likesKnown: false) == CardFigures(liked: true, likedUris: [first], likes: 4, replies: 2))

        // Read cold: the open thread presses the like it read.
        let cold = try #require(Self.cluster(Self.coldItems).first), lead = try #require(cold.lead.uri)
        func figures(liked: Bool, likesKnown: Bool = false, known: Bool = true) -> CardFigures {
            F.cardFigures(cold, likes: [], known: known, likesKnown: likesKnown,
                          thread: ThreadReading(loaded: true, likeCount: 3, replies: 1, liked: liked))
        }
        #expect(figures(liked: true) == CardFigures(liked: true, likedUris: [lead], likes: 3, replies: 1))
        #expect(figures(liked: false) == CardFigures(liked: false, likedUris: [], likes: 3, replies: 1))
        #expect(figures(liked: true, likesKnown: true) == CardFigures(liked: true, likedUris: [lead], likes: 3, replies: 1))
        #expect(figures(liked: false, known: false) == CardFigures(liked: false, likedUris: [], likes: nil, replies: nil))
    }

    /// The activity page adds up the same likes as the feed's card.
    @Test func activityPage() throws {
        let rows = Self.counted([2, 1, 0, 3], mine: nil, comments: [1, 0, 0, 0])
        let feedCard = try #require(Self.cluster(rows).first), feed = F.cardFigures(feedCard, likes: [])
        var cold = try #require(Self.cluster(Self.coldItems).first)
        #expect(!F.hasCounts(cold.lead) && F.hasCounts(feedCard.lead))
        let thread = ThreadReading(loaded: true, likeCount: 2, replies: 1)
        #expect(F.cardFigures(cold, likes: [], needThread: true).likes == nil)
        #expect(F.cardFigures(cold, likes: [], thread: thread, needThread: true, countsReady: false)
            == CardFigures(liked: false, likedUris: [], likes: nil, replies: 1))
        let counts = Dictionary(uniqueKeysWithValues: rows.dropFirst().map { ($0.uri!, ItemCounts(likeCount: $0.likeCount!)) })
        cold.items = F.withCounts(cold.items, counts: counts)
        cold.lead = try #require(cold.items.first { $0.uri == cold.lead.uri })
        let page = F.cardFigures(cold, likes: [], thread: thread, needThread: true)
        #expect(page.likes == 6 && page.replies == 1 && page.likes == feed.likes && page.replies == feed.replies)
        // Your own tap on Water counts at once on both.
        let tap = [Self.like(Self.evening[1].uri)]
        #expect(F.cardFigures(cold, likes: tap, thread: thread).likes == 7 && F.cardFigures(feedCard, likes: tap).likes == 7)
    }

    @Test func fillsCounts() {
        let a = FeedItem(id: "1", uri: "at://x/e/1", likeCount: 4, likedByMe: true), b = FeedItem(id: "2", uri: "at://x/e/2")
        let counts = ["at://x/e/1": ItemCounts(likeCount: 9), "at://x/e/2": ItemCounts(likeCount: 2, likedByMe: true, commentCount: 1)]
        let filled = FeedItem(id: "2", uri: "at://x/e/2", likeCount: 2, likedByMe: true, commentCount: 1)
        #expect(F.withCounts([a, b], counts: counts) == [a, filled])
        #expect(F.withCounts([a], counts: counts) == [a] && F.withCounts([a, b], counts: [:]) == [a, b])
        #expect(F.withCounts([b], counts: nil) == [b])
    }

    @Test func supporter() throws {
        func item(_ id: String, _ who: String, _ minute: Int, _ supporter: Bool? = nil, name: String? = nil) -> FeedItem {
            FeedItem(id: id, uri: "at://\(who)/app.ethogram.entry/\(id)", actorDid: who, actorName: name, actorSupporter: supporter,
                     date: "2026-10-18", createdAt: "2026-10-18T19:\(minute):00.000Z")
        }
        func flag(_ items: [FeedItem]) -> Bool? { Self.cluster(items).first?.actorSupporter }
        #expect(flag([item("a1", "did:plc:a", 10, false), item("a2", "did:plc:a", 12, true)]) == true)
        #expect(flag([item("b1", "did:plc:b", 10, false), item("b2", "did:plc:b", 12)]) == false)
        #expect(flag([item("c1", "did:plc:c", 10)]) == nil)
        var app = item("m1", "did:plc:me", 10, true)
        app.likeCount = 2
        let merged = F.mergeOwnItems([app], [item("m1", "did:plc:me", 10, name: "Alex"), item("m2", "did:plc:me", 20)])
        #expect(merged.map(\.id) == ["m1", "m2"] && merged.map(\.actorSupporter) == [true, nil])
        #expect(merged.map(\.actorName) == ["Alex", nil])
    }

    /// Someone's counter against its daily target, and a rating in its own words.
    @Test func decorated() {
        var water = Self.evening[1]
        #expect(F.decorateAppItem(water) == water)
        water.goal = Goal(raw: ["type": "reach", "targetValue": 8, "aggregation": "latest"])
        #expect(Self.reading(F.decorateAppItem(water)) == "8 of 8")
        var mood = Self.evening[0]
        (mood.inputMethod, mood.value, mood.scale, mood.unit) = ("rating", 3, 0, "")
        mood.rating = RatingDef(raw: ["min": 1, "max": 5, "labels": ["Low", "Meh", "Fine", "Good", "Great"]])
        #expect(Self.reading(F.decorateAppItem(mood)) == "Fine")
    }

    // MARK: Your own check-ins

    @Test func ownItems() throws {
        #expect(!Self.own.isEmpty && Self.own.allSatisfy { $0.uri?.hasPrefix("at://\(B.ME)/") == true && $0.name != "Mood" })
        #expect(Self.own.allSatisfy { $0.dimension == nil && $0.unitOverride == nil })
        let water = try Self.ownItem("Water", "2026-10-18")
        #expect(water.target == 8 && water.color == "slate" && water.engagement == "everyone")
    }

    @Test func occurrences() throws {
        let occ = try #require(Self.occurrence(try Self.ownItem("Meditate", "2026-10-18")))
        #expect(occ.name == "Morning check-in")
        #expect(Self.occurrence(try Self.ownItem("Weight", "2026-10-18"))?.key == occ.key)
        // Logged outside the check-in today: none.
        #expect(Self.occurrence(try Self.ownItem("Water", "2026-10-18")) == nil)
        #expect(Self.occurrence(try Self.ownItem("Run", "2026-10-17"))?.name == "Evening check-in")
        // A list answer the occurrence lists by URI.
        let garden = Self.own.filter { $0.name == "Garden log" && $0.date == "2026-10-15" }
        #expect(garden.contains { Self.occurrence($0)?.name == "Evening check-in" })
        #expect(Self.occurrence(nil) == nil)

        // One entry a day, rewritten at 23:10 by a tap from Trackers, is no
        // longer the evening's answer; with no stamp it still files under it.
        var water = try Self.ownItem("Water", "2026-10-17")
        let evening = try #require(Self.occurrence(water))
        water.createdAt = "2026-10-17T23:10:00"
        #expect(Self.occurrence(water) == nil)
        let cards = Self.cluster([water], occurrenceOf: { Self.occurrence($0) })
        #expect(Self.words(try #require(cards.first)).meta == "Water · Yesterday 23:10")
        water.createdAt = nil
        #expect(Self.occurrence(water)?.key == evening.key)
    }

    /// Eleven years of a daily check-in: an entry looks at the occurrences
    /// around it, where walking every one for each entry took six seconds.
    @Test(.timeLimit(.minutes(1))) func manyOccurrences() {
        let clock = "at://\(B.ME)/\(B.NS).time/reading"
        let days = (0 ..< 4000).map { B.cal.dayKey(B.cal.addingDays(-$0, to: B.NOW)) }
        let records = days.map { day in
            OccurrenceRecord(uri: "at://\(B.ME)/\(B.NS).checkin/evening-\(day)-1", value: [
                "checkin": "evening", "date": .string(day), "n": 1, "answered": [.string(clock)],
                "startedAt": .string(B.iso("\(day)T20:00:00")), "finishedAt": .string(B.iso("\(day)T20:10:00")),
            ])
        }
        let sessions = days.map { day in
            FeedItem(id: day, trackerUri: clock, substrate: "time", createdAt: B.iso("\(day)T20:14:00"), value: 60)
        }
        let index = F.occurrenceIndex(records: records, config: nil, model: B.model)
        let start = ContinuousClock.now
        let keys = sessions.map { index($0)?.key }
        #expect(ContinuousClock.now - start < .seconds(3))
        #expect(keys == days.map { "evening-\($0)-1" })
    }

    /// Where two occurrences both cover an entry, the earlier one has it (Node).
    @Test func overlappingOccurrences() {
        let clock = "at://\(B.ME)/\(B.NS).time/reading"
        func record(_ id: String, _ day: String, _ from: String, _ to: String) -> OccurrenceRecord {
            OccurrenceRecord(uri: "at://\(B.ME)/\(B.NS).checkin/\(id)-\(day)-1", value: [
                "checkin": .string(id), "date": .string(day), "n": 1, "answered": [.string(clock)],
                "startedAt": .string(B.iso(from)), "finishedAt": .string(B.iso(to)),
            ])
        }
        let index = F.occurrenceIndex(records: [
            record("late", "2026-10-17", "2026-10-17T21:00:00", "2026-10-18T09:00:00"),
            record("early", "2026-10-16", "2026-10-17T22:00:00", "2026-10-17T22:10:00"),
            record("noon", "2026-10-18", "2026-10-18T08:00:00", "2026-10-18T08:05:00"),
        ], config: nil, model: B.model)
        func key(_ at: String, _ substrate: String = "time") -> String? {
            index(FeedItem(id: "x", trackerUri: clock, substrate: substrate, date: String(at.prefix(10)), createdAt: B.iso(at)))?.key
        }
        #expect(key("2026-10-17T22:05:00") == "early-2026-10-16-1" && key("2026-10-17T21:30:00") == "late-2026-10-17-1")
        #expect(key("2026-10-18T08:02:00") == "late-2026-10-17-1" && key("2026-10-18T08:02:00", "number") == "noon-2026-10-18-1")
        #expect(key("2026-10-18T09:06:00") == nil && key("2026-10-17T20:54:00") == nil)
    }

    @Test func ownCardsOrder() throws {
        let cards = Self.ownCards
        let morning = try #require(cards.first { $0.occ?.name == "Morning check-in" && $0.items.contains { $0.date == "2026-10-18" } })
        #expect(morning.items.map(\.name).sorted() == ["Meditate", "Weight"])
        let w = Self.words(morning)
        #expect(w.meta == "Morning check-in · 07:12")
        #expect(w.chips.map(\.text).sorted() == ["Meditate", "Weight 71.4 kg"])
        #expect(w.chips.first { $0.text == "Meditate" }?.color == "moss")
        #expect(morning.at == JSDate.parseMs(morning.occ?.at ?? "", cal: B.cal))
        // Newest first and in the order they print, one person a card, led by
        // the earliest entry.
        for (a, b) in zip(cards, cards.dropFirst()) { #expect(a.newest >= b.newest && a.at >= b.at) }
        for card in cards {
            #expect(card.items.allSatisfy { $0.actorDid == B.ME })
            #expect(F.itemTime(card.lead, cal: B.cal) == card.items.compactMap { F.itemTime($0, cal: B.cal) }.min())
        }
    }

    /// Someone else's card names their check-in.
    @Test func theirOccurrence() throws {
        let did = B.jonas.did, run = "at://\(did)/\(B.NS).number/run", stretch = "at://\(did)/\(B.NS).number/stretch"
        let config = CheckinsValue(raw: ["checkins": [["id": "morning", "name": "Morning", "trackers": []]]])
        let occ = OccurrenceRecord(uri: "at://\(did)/\(B.NS).checkin/morning-2026-10-18-1", value: [
            "checkin": "morning", "date": "2026-10-18", "n": 1, "answered": [.string(run), .string(stretch)],
            "startedAt": .string(B.iso("2026-10-18T07:29:00")), "finishedAt": .string(B.iso("2026-10-18T07:40:00")),
        ])
        let index = F.occurrenceIndex(records: [occ], config: config, model: B.model)
        let items = [B.row(40, B.jonas, "Run", "brick", value: 120, unit: "km", scale: 1, at: "2026-10-18T07:30:00", trackerUri: run),
                     B.row(41, B.jonas, "Stretch", "moss", inputMethod: "toggle", value: 1, at: "2026-10-18T07:40:00", trackerUri: stretch)]
        let cards = Self.cluster(items, occurrenceOf: { index($0) })
        #expect(cards.count == 1 && Self.words(cards[0]).meta == "Morning check-in · 07:40")
    }

    /// Your own entries are told apart in the menu.
    @Test func entryNames() throws {
        let lifts = Self.own.filter { $0.name == "Strength" && $0.date == "2026-10-15" }
        #expect(Self.names(lifts).map(\.short).sorted() == ["Strength: Bench", "Strength: Squat"])
        let run = try Self.ownItem("Run", "2026-10-15"), water = try Self.ownItem("Water", "2026-10-15")
        #expect(Self.names([run, water]) == [
            EntryName(short: "Run", long: "Run \(try #require(Self.reading(run)))"),
            EntryName(short: "Water", long: "Water \(try #require(Self.reading(water)))"),
        ])
        let stretch = FeedItem(id: "x", inputMethod: "toggle", name: "Stretch", value: 1)
        #expect(Self.names([stretch, stretch]).map(\.long) == ["Stretch (1)", "Stretch (2)"])
        func km(_ value: Double, _ note: String = "") -> FeedItem {
            FeedItem(id: "x", substrate: "number", inputMethod: "value", name: "Run", unit: "km", scale: 1, value: value, note: note)
        }
        let runs = Self.names([km(50), km(50, "Hill"), km(60)])
        #expect(runs.map(\.short) == ["Run 5.0 km", "Run 5.0 km: Hill", "Run 6.0 km"] && runs.map(\.long) == runs.map(\.short))
        #expect(Self.names([]).isEmpty)
    }

    /// Your store's words, the AppView's counts, no duplicates.
    @Test func merge() throws {
        let mine = Array(Self.own.prefix(3))
        var app = mine[0]
        (app.actorName, app.likeCount, app.commentCount, app.engagement) = ("Alex (AppView)", 3, 1, nil)
        let merged = F.mergeOwnItems([app, Self.evening[0]], mine)
        #expect(merged.count == 4 && merged.filter { $0.uri == mine[0].uri }.count == 1)
        let first = try #require(merged.first { $0.uri == mine[0].uri })
        #expect(first.likeCount == 3 && first.commentCount == 1 && first.actorName == "Alex Rivera")
    }

    // MARK: The gate

    static func card(_ engagement: String?, by who: B.Person = B.mira) -> FeedCardModel {
        cluster([B.row(50, who, "Run", value: 10, at: "2026-10-18T10:00:00", engagement: engagement)])[0]
    }

    static func gate(_ engagement: String?, follows: Bool = false, edge: Bool? = nil, own: OwnRecordsState = .known) -> CardGate {
        F.cardGate(card(engagement), viewerDid: B.ME, follows: { _ in follows }, edge: edge, own: own)
    }

    static let spaceCard: FeedCardModel = {
        var spaced = card(nil)
        spaced.lead.uri = "at:space/\(B.mira.did)/\(B.NS).group/3abc/\(B.mira.did)/\(B.NS).entry/3x"
        return spaced
    }()

    @Test func gates() {
        #expect(Self.gate(nil) == CardGate(allowed: true, reason: "", needsEdge: false))
        #expect(Self.gate("nobody") == CardGate(allowed: false, reason: "Responses are turned off here.", needsEdge: false))
        #expect(Self.gate("followers", follows: true).allowed)
        #expect(Self.gate("followers") == CardGate(allowed: false, reason: "Only followers can respond here.", needsEdge: false))
        // Whether they follow you is unknown: denied, and asked for.
        let following = Self.gate("following")
        #expect(!following.allowed && following.needsEdge)
        #expect(Self.gate("following", edge: true).allowed && Self.gate("mutuals", follows: true, edge: true).allowed)
        let me = B.Person(did: B.ME, handle: "a", name: "Alex")
        #expect(F.cardGate(Self.card("nobody", by: me), viewerDid: B.ME).allowed)
        #expect(F.cardGate(Self.spaceCard, viewerDid: B.ME)
            == CardGate(allowed: false, reason: "Likes and replies aren’t available in a private space yet.", needsEdge: false))
    }

    /// Before the store has read your follows it says why it waits, never that
    /// you don't follow them.
    @Test func gateBeforeFollows() {
        let failed = "Likes and replies wait for who you follow, which couldn’t be loaded."
        #expect(Self.gate("followers", own: .failed) == CardGate(allowed: false, reason: failed, needsEdge: false))
        #expect(Self.gate("followers", own: .offline)
            == CardGate(allowed: false, reason: "Likes and replies wait for who you follow, which loads when you’re back online.",
                        needsEdge: false))
        #expect(Self.gate("followers", own: .wait) == CardGate(allowed: false, reason: "", needsEdge: false))
        #expect(Self.gate("followers", follows: true, own: .failed).allowed)
        #expect(Self.gate("mutuals", edge: false, own: .failed)
            == CardGate(allowed: false, reason: "Only mutuals can respond here.", needsEdge: true))
        for edge in [nil, true] {
            #expect(Self.gate("mutuals", edge: edge, own: .failed) == CardGate(allowed: false, reason: failed, needsEdge: true))
        }
        #expect(Self.gate("following", edge: false, own: .failed)
            == CardGate(allowed: false, reason: "Only people the owner follows can respond here.", needsEdge: true))
        #expect(Self.gate("nobody", own: .failed).reason == "Responses are turned off here.")
    }

    /// Signed out: refused with no sentence, whatever the mode.
    @Test func gateSignedOut() {
        let closed = CardGate(allowed: false, reason: "", needsEdge: false)
        for mode in [nil, "everyone", "followers", "following", "mutuals", "nobody"] {
            #expect(F.cardGate(Self.card(mode), viewerDid: nil) == closed)
            #expect(F.cardGate(Self.card(mode), viewerDid: nil, follows: { _ in true }, edge: true) == closed)
        }
        #expect(F.cardGate(Self.spaceCard, viewerDid: nil) == closed && F.cardGate(nil, viewerDid: B.ME) == closed)
    }

    // MARK: Units

    /// Someone else's run reads in the viewer's system (D-25).
    @Test func measured() throws {
        #expect(Self.reading(B.miraRun, B.imperial) == "3.25 mi" && Self.reading(B.miraRun) == "5.23 km")
        #expect(try Self.words([B.miraRun], B.imperial).chips.map(\.text) == ["Run 3.25 mi"])
        #expect(Self.names([B.miraRun], B.imperial) == [EntryName(short: "Run", long: "Run 3.25 mi")])
        // A counter never measures, whatever it carries.
        var laps = B.miraRun
        (laps.inputMethod, laps.value, laps.scale, laps.unit) = ("counter", 6, 0, "laps")
        #expect(Self.reading(laps, B.imperial) == "6 laps")
    }

    /// A pin is its owner's; everyone else reads their own system.
    @Test func pins() {
        var run = B.miraRun
        run.unitOverride = "mi"
        #expect(Self.reading(run, B.asMira) == "3.25 mi" && Self.reading(run) == "5.23 km" && Self.reading(run, B.imperial) == "3.25 mi")
        // With no tracker URI the entry's own names the same owner.
        run.trackerUri = nil
        #expect(Self.reading(run, B.asMira) == "3.25 mi")
        var pool = B.miraRun
        (pool.unitOverride, pool.value) = ("yd", 1_500_000)
        #expect(Self.reading(pool, B.asMira) == "1,640 yd" && Self.reading(pool) == "1,500 m")
    }

    @Test func measuredColumn() {
        var lift = B.row(60, B.mira, "Strength", "slate", substrate: "dataset", inputMethod: "form", at: "2026-10-18T18:00:00",
                         fields: B.LIFT_ROW, schema: B.LIFT)
        #expect(Self.note(lift) == "Squat · 5 × 5 · 80.0 kg" && Self.note(lift, B.imperial) == "Squat · 5 × 5 · 176.4 lb")
        let holder = B.record("dataset", "strength", did: B.mira.did, ["fields": B.fields(B.LIFT)])
        #expect(F.rowWords(B.LIFT.map(FieldDef.init(raw:)), B.LIFT_ROW.map(FieldValue.init(raw:)), holder: holder, locale: B.us,
                           viewer: B.metric) == "Squat · 5 × 5 · 80.0 kg")
        lift.fieldSchema = B.LIFT.map { FieldDef(raw: $0["key"] == "weight" ? $0.merging(["unitOverride": "lb"]) { $1 } : $0) }
        #expect(Self.note(lift, B.asMira) == "Squat · 5 × 5 · 176.4 lb" && Self.note(lift) == "Squat · 5 × 5 · 80.0 kg")
    }

    // MARK: Private columns

    /// A card, its menu and its row words read public columns only.
    @Test func privateColumns() throws {
        let schema = B.RIDE_COLS.map(FieldDef.init(raw:))
        let all: [JSONObject] = [["key": "route", "text": "Canal loop"], ["key": "distance", "value": 184],
                                 ["key": "hr", "value": 152], ["key": "kcal", "value": 612]]
        let values = all.map(FieldValue.init(raw:))
        let space = B.record("dataset", "ride", space: B.PERSONAL, ["fields": B.fields(B.RIDE_COLS)])
        for (holder, words) in [(nil, "Canal loop · 18.4 km"), (B.ride(), "Canal loop · 18.4 km"), (space, "")] {
            #expect(F.rowWords(schema, values, holder: holder, locale: B.us, viewer: B.metric) == words)
        }
        let theirs = B.row(70, B.mira, "Ride", "slate", substrate: "dataset", inputMethod: "form", at: "2026-10-18T19:00:00",
                           fields: all, schema: B.RIDE_COLS)
        #expect(Self.note(theirs) == "Canal loop · 18.4 km")
        #expect(try Self.words([theirs]).notes.map(\.text) == ["Canal loop · 18.4 km"])
        var second = theirs
        (second.id, second.uri) = ("x", "at://x/e/2")
        second.fields = [FieldValue(raw: ["key": "route", "text": "Hill reps"]), FieldValue(raw: ["key": "hr", "value": 158])]
        #expect(Self.names([theirs, second]).map(\.short) == ["Ride: Canal loop", "Ride: Hill reps"])
        for item in Self.own where item.substrate == "dataset" { #expect(!Self.note(item).isEmpty) }
    }

    /// Your own joined row: the public columns' words, whatever the part holds.
    @Test func joinedRow() throws {
        func card(_ row: EntryRef, _ t: TrackerRef) throws -> (FeedItem, CardWords) {
            var item = try #require(FeedItem.mine(trackers: [t], entriesByTracker: [t.uri: [row]], did: B.ME, now: B.NOW).first)
            item.id = row.uri
            item = F.decorateOwnItem(item, tracker: t.tracker, defaultEngagement: "everyone")
            return (item, try Self.words([item]))
        }
        let ride = B.ride()
        let (item, w) = try card(try B.rideRow("3kride00000a1", route: "Canal loop", distance: 184, hr: 152, kcal: 612), ride)
        #expect(w.notes.map(\.text) == ["Canal loop · 18.4 km"] && w.chips.map(\.text) == ["Ride"])
        #expect(Self.names([item]) == [EntryName(short: "Ride", long: "Ride")])
        // Heart rate is public now; the part's value still isn't printed.
        let flipped = B.ride(B.RIDE_COLS.map { $0["key"] == "hr" ? $0.filter { $0.key != "visibility" } : $0 })
        let moved = try card(try B.rideRow("3kride00000b1", route: "Canal loop", distance: 184, hr: 149, tracker: flipped), flipped)
        #expect(moved.1.notes.map(\.text) == ["Canal loop · 18.4 km"])
        // An old public heart rate, read cold off the PDS, drops too.
        let old = try B.rideRow("3kride00000b2", route: "Old loop", distance: 120, hr: 151, kcal: 640, inPart: false)
        #expect(try Self.words([F.decorateAppItem(try B.cold(old, ride))]).notes.map(\.text) == ["Old loop · 12 km"])
    }

    // MARK: Workouts

    /// A workout's row in its sport's words, from public columns only.
    @Test func workoutRows() throws {
        func item(_ visible: [String: String] = [:]) throws -> FeedItem {
            let t = try B.workout(B.mira.did, "run", "Running", visible)
            return try B.cold(B.workoutRow(t, "3kwrun0000010"), t)
        }
        let rows: [([String: String], String)] = [
            ([:], "10.2 km · 52:10 · 5:07 /km"), (["moving": "unlisted"], "10.2 km"), (["distance": "private"], "52:10"),
            (["distance": "private", "moving": "unlisted"], "Average heart rate 148 bpm"),
            (["distance": "private", "moving": "unlisted", "hr": "private"], ""),
        ]
        for (visible, words) in rows { #expect(Self.note(try item(visible)) == words, "\(visible)") }
        var run = try item()
        run.note = "Canal loop"
        #expect(Self.note(run) == "10.2 km · 52:10 · 5:07 /km · Canal loop")
        // Whatever the item itself holds.
        var raw = try item(["moving": "private"])
        raw.fields = B.RUN_FIELDS.map(FieldValue.init(raw:))
        #expect(Self.note(raw) == "10.2 km")
        let w = try Self.words([try item()])
        #expect(w.chips.map(\.text) == ["Running"] && w.notes.map(\.text) == ["10.2 km · 52:10 · 5:07 /km"])

        // Your own, its distance in the private part: no distance, no pace.
        let mine = try B.workout(B.ME, "run", "Running", ["distance": "private"])
        let joined = try B.joined(B.workoutRow(mine, "3kwrun0000020", Array(B.RUN_FIELDS.dropFirst())), mine,
                                  fields: [B.RUN_FIELDS[0]])
        let own = try #require(FeedItem.mine(trackers: [mine], entriesByTracker: [mine.uri: [joined]], did: B.ME, now: B.NOW).first)
        #expect(Self.note(F.decorateOwnItem(own, tracker: mine.tracker, defaultEngagement: "everyone")) == "52:10")
    }

    @Test func workoutUnits() throws {
        let fields: [JSONObject] = [["key": "distance", "value": 1_500_000], ["key": "moving", "value": 1680]]
        let swim = try B.workout(B.ME, "swim", "Pool swims")
        let bare = FeedItem(id: "x", uri: "at://x/e/1", trackerUri: swim.uri, substrate: "dataset",
                            fields: fields.map(FieldValue.init(raw:)))
        let own = F.decorateOwnItem(bare, tracker: swim.tracker)
        #expect(own.entryMode == "workout" && own.sport == "swim")
        var carried = bare
        (carried.entryMode, carried.sport) = ("workout", "swim")
        #expect(F.decorateOwnItem(carried, tracker: swim.tracker).sport == "swim")
        let plain = F.decorateOwnItem(FeedItem(id: "y"), tracker: B.ride().tracker)
        #expect(plain.entryMode == nil && plain.sport == nil)

        // A friend's swim reads in your metres or yards, off their PDS or the AppView.
        let theirs = try B.workout(B.mira.did, "swim", "Pool swims")
        let cold = try B.cold(B.workoutRow(theirs, "3kwswim000001", fields), theirs)
        var app = B.row(80, B.mira, "Pool swims", substrate: "dataset", inputMethod: "form", at: "2026-10-18T08:00:00", fields: fields)
        app.fieldSchema = cold.fieldSchema
        (app.entryMode, app.sport) = ("workout", "swim")
        for item in [cold, app] {
            #expect(Self.note(item) == "1,500 m · 28:00 · 1:52 /100 m" && Self.note(item, B.imperial) == "1,640 yd · 28:00 · 1:42 /100 yd")
        }
        let ride = try B.workout(B.mira.did, "ride", "Cycling")
        let row = B.workoutRow(ride, "3kwride000001", [["key": "distance", "value": 24_300_000], ["key": "moving", "value": 3600]])
        #expect(Self.note(try B.cold(row, ride)) == "24.3 km · 1:00:00 · 24.3 km/h")
    }

    // MARK: Routes

    static func routed(_ rkey: String, _ at: String, route: RouteValue? = B.PUBLIC_ROUTE, tracker rk: String = "run",
                       color: String = "brick") throws -> FeedItem {
        let t = try B.workout(B.ME, "run", "Running", routes: "public", rkey: rk, color: color)
        let row = B.workoutRow(t, rkey, at: at, route: route)
        let item = try #require(FeedItem.mine(trackers: [t], entriesByTracker: [t.uri: [row]], did: B.ME, now: B.NOW).first)
        return F.decorateOwnItem(item, tracker: t.tracker, defaultEngagement: "everyone")
    }

    @Test func routes() throws {
        let days = [("18", "today"), ("17", "yesterday"), ("15", "on Thursday"), ("02", "on 2 Oct")]
        for (day, when) in days {
            let route = try Self.words([try Self.routed("3kwrr000000\(day)", "2026-10-\(day)T07:40:00")]).route
            #expect(route == CardRoute(polyline: B.PUBLIC_LINE, color: "brick", label: "Route of the run \(when), 10.2 km"))
        }
        // The lead's route first; with none there, the newest that has one.
        let lead = try Self.routed("3kwrr00000030", "2026-10-18T07:00:00")
        let later = try Self.routed("3kwrr00000031", "2026-10-18T07:12:00", tracker: "run2", color: "moss")
        #expect(try Self.words([lead, later]).route?.color == "brick")
        let plain = try Self.routed("3kwrr00000032", "2026-10-18T07:00:00", route: nil)
        let mid = try Self.routed("3kwrr00000033", "2026-10-18T07:10:00", tracker: "run2", color: "moss")
        var newest = try Self.routed("3kwrr00000034", "2026-10-18T07:20:00")
        newest.color = "plum"
        #expect(try Self.words([plain, mid, newest]).route?.color == "plum")
        #expect(try Self.words([plain]).route == nil)

        for card in Self.ownCards { #expect(Self.words(card).route == nil) }
        #expect(F.cardRoute(nil, now: B.NOW, dates: B.dates, viewer: B.metric) == nil)
    }

    /// Someone's distance is in the route's name only when its column is public.
    @Test func theirRoute() throws {
        func theirs(_ visible: [String: String]) throws -> FeedItem {
            let t = try B.workout(B.mira.did, "run", "Running", visible, routes: "public")
            var item = B.row(90, B.mira, "Running", "slate", substrate: "dataset", inputMethod: "form", at: "2026-10-18T19:00:00",
                             fields: B.RUN_FIELDS)
            item.fieldSchema = t.tracker.fields
            (item.entryMode, item.sport, item.route) = ("workout", "run", B.PUBLIC_LINE)
            return item
        }
        #expect(try Self.words([theirs([:])]).route
            == CardRoute(polyline: B.PUBLIC_LINE, color: "slate", label: "Route of the run today, 10.2 km"))
        for word in ["unlisted", "private"] {
            #expect(try Self.words([theirs(["distance": word])]).route?.label == "Route of the run today")
        }
        var spaced = try theirs([:])
        spaced.uri = "\(B.PERSONAL)/\(B.mira.did)/\(B.NS).entry/3kx"
        spaced.trackerUri = "\(B.PERSONAL)/\(B.ME)/\(B.NS).dataset/run"
        #expect(try Self.words([spaced]).route == nil)
    }

    @Test func routeDays() {
        let rows = [("2026-10-18", "today"), ("2026-10-17", "yesterday"), ("2026-10-15", "Thursday"), ("2026-10-12", "Monday"),
                    ("2026-10-11", "11 Oct"), ("2026-10-02", "2 Oct"), ("2025-12-30", "30 Dec 2025"), ("2026-10-19", "19 Oct"),
                    ("x", ""), ("", "")]
        for (day, words) in rows { #expect(F.routeDayWords(day, now: B.NOW, dates: B.dates) == words, "\(day)") }
    }
}
