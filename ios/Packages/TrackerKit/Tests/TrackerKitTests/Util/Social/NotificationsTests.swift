import Foundation
import Testing
import TrackerKit

/// 06 §5.6 (check-social-models "notifications · pinned"), then every row
/// of `js-social-basics-notifications.json` and of the `-gb` file.
@Suite struct NotificationsTests {
    private static let cal = JSCoreFixture.london
    private static let enUS = DateWords(locale: Locale(identifier: "en_US"), cal: cal)
    private static let enGB = DateWords(locale: Locale(identifier: "en_GB"), cal: cal)
    /// NOW_SOCIAL: Sunday 18 October 2026, 20:12 in London.
    private static let now = cal.make(2026, 9, 18, 20, 12)

    private static let mira = "did:plc:mira"
    private static let challengeUri = "at://did:plc:mira/to.atpota.tracker.challenge/c1"
    private static let entryUri = "at://did:plc:alex/to.atpota.tracker.entry/r2"
    private static let runUri = "at://did:plc:alex/to.atpota.tracker.number/run"
    private static let challenge = TrackerCollection.challenge.nsid
    private static let entry = TrackerCollection.entry.nsid

    /// check-social-models' `at(day, hh, mm)`: a local time in October 2026, as an ISO instant.
    private static func at(_ day: Int, _ hour: Int, _ minute: Int) -> String {
        ISOTime.string(cal.make(2026, 9, day, hour, minute))
    }

    /// check-social-models' ten rows; `rows[0]` is row 1.
    private static let rows: [NotificationRow] = [
        NotificationRow(id: 1, type: "challenge_invite", actorDid: mira, actorHandle: "mira.test", subjectUri: challengeUri,
                        record: ["name": "Autumn kilometres"], indexedAt: at(18, 9, 0)),
        NotificationRow(id: 2, type: "challenge_join", actorDid: mira, subjectUri: challengeUri, subjectCollection: challenge, indexedAt: at(18, 8, 30)),
        NotificationRow(id: 3, type: "follow", actorDid: mira, actorHandle: "mira.test", indexedAt: at(17, 22, 0)),
        NotificationRow(id: 4, type: "like", actorDid: mira, actorHandle: "mira.test", subjectUri: entryUri, indexedAt: at(17, 21, 0)),
        NotificationRow(id: 5, type: "comment", actorDid: mira, actorHandle: "mira.test", subjectUri: entryUri, subjectCollection: entry,
                        record: ["text": "Dry at last"], createdAt: at(15, 10, 0)),
        NotificationRow(id: 6, type: "referral", actorDid: "did:plc:sam", indexedAt: at(15, 9, 0)),
        NotificationRow(id: 7, type: "mystery", actorHandle: "sam.test", subjectUri: runUri, subjectCollection: TrackerCollection.number.nsid,
                        indexedAt: at(12, 9, 0)),
        NotificationRow(id: 8, type: "like", actorHandle: "sam.test", indexedAt: at(12, 8, 0)),
        NotificationRow(id: 9, type: "challenge_invite", record: [:]),
        NotificationRow(id: 10, type: "follow", indexedAt: at(18, 7, 0)),
    ]

    // MARK: 06 §5.6

    @Test func theRowsSentence() {
        #expect(Notifications.text(Self.rows[0]) == "@mira.test invited you to “Autumn kilometres”")
        #expect(Notifications.text(Self.rows[8]) == "Someone invited you to “a challenge”")
        #expect(Notifications.text(Self.rows[1]) == "Someone joined your challenge")
        #expect(Notifications.text(Self.rows[2]) == "@mira.test followed you")
        #expect(Notifications.text(Self.rows[3]) == "@mira.test liked your entry")
        #expect(Notifications.text(Self.rows[4]) == "@mira.test replied: Dry at last")
        #expect(Notifications.text(Self.rows[5]) == "Someone joined through your invite")
        #expect(Notifications.text(Self.rows[6]) == "@sam.test sent you a notification")
        #expect(Notifications.text(nil) == "Someone sent you a notification")
        #expect(Notifications.text(NotificationRow(type: "comment")) == "Someone replied: ")
        #expect(Notifications.text(NotificationRow(type: "referral", actorHandle: "a")) == "@a joined through your invite")
        #expect(Notifications.text(NotificationRow()) == "Someone sent you a notification")
        // An empty handle is no handle.
        #expect(Notifications.text(NotificationRow(type: "follow", actorHandle: "")) == "Someone followed you")
    }

    @Test func aRecordsNameAndTextAreReadAsJSReadsThem() {
        func invite(_ name: JSONValue) -> String {
            Notifications.text(NotificationRow(type: "challenge_invite", record: ["name": name]))
        }
        func reply(_ text: JSONValue) -> String {
            Notifications.text(NotificationRow(type: "comment", record: ["text": text]))
        }
        // `name || 'a challenge'`: what is falsy falls back, what is not is written as a string.
        #expect(invite("") == "Someone invited you to “a challenge”")
        #expect(invite(0) == "Someone invited you to “a challenge”")
        #expect(invite(.null) == "Someone invited you to “a challenge”")
        #expect(invite(false) == "Someone invited you to “a challenge”")
        #expect(invite(" ") == "Someone invited you to “ ”")
        #expect(invite(5) == "Someone invited you to “5”")
        #expect(invite(12.5) == "Someone invited you to “12.5”")
        #expect(invite(true) == "Someone invited you to “true”")
        #expect(invite(["a", ["b", .null], "c"]) == "Someone invited you to “a,b,,c”")
        #expect(invite([]) == "Someone invited you to “”")
        #expect(invite(["a": 1]) == "Someone invited you to “[object Object]”")
        #expect(reply("  spaced  ") == "Someone replied:   spaced  ")
        #expect(reply(0) == "Someone replied: ")
        #expect(reply(7) == "Someone replied: 7")
    }

    @Test func theTypeWords() {
        #expect(Notifications.typeWord["like"] == "Like")
        #expect(Notifications.typeWord["comment"] == "Reply")
        #expect(Notifications.typeWord == [
            "challenge_invite": "Invite", "challenge_join": "Join", "follow": "Follow", "like": "Like", "comment": "Reply", "referral": "Referral",
        ])
        #expect(NotificationType.allCases.map(\.rawValue) == ["challenge_invite", "challenge_join", "follow", "like", "comment", "referral"])
        #expect(NotificationType.allCases.map(\.word) == ["Invite", "Join", "Follow", "Like", "Reply", "Referral"])
        #expect(Notifications.typeWord["mystery"] == nil)
    }

    @Test func whereARowLeads() {
        #expect(Notifications.target(Self.rows[2]) == .profile(did: Self.mira, handle: "mira.test"))
        #expect(Notifications.target(Self.rows[9]) == nil)
        #expect(Notifications.target(Self.rows[0]) == .challenge(Self.challengeUri))
        #expect(Notifications.target(Self.rows[1]) == .challenge(Self.challengeUri))
        #expect(Notifications.target(Self.rows[3]) == .activity(Self.entryUri))
        #expect(Notifications.target(Self.rows[4]) == .activity(Self.entryUri))
        #expect(Notifications.target(Self.rows[5]) == .profile(did: "did:plc:sam", handle: nil))
        #expect(Notifications.target(Self.rows[6]) == .record(Self.runUri))
        #expect(Notifications.target(Self.rows[7]) == nil)
        #expect(Notifications.target(Self.rows[8]) == nil)
        #expect(Notifications.target(nil) == nil)
        // The collection is the row's, never read out of the URI.
        #expect(Notifications.target(NotificationRow(type: "comment", subjectUri: "at://x/to.atpota.tracker.entry/1"))
            == .record("at://x/to.atpota.tracker.entry/1"))
        #expect(Notifications.target(NotificationRow(type: "comment", subjectUri: "at://x/y/1", subjectCollection: Self.entry)) == .activity("at://x/y/1"))
        #expect(Notifications.target(NotificationRow(type: "challenge_join", subjectUri: "u")) == .challenge("u"))
        #expect(Notifications.target(NotificationRow(type: "referral", actorDid: "did:s")) == .profile(did: "did:s", handle: nil))
    }

    @Test func theTypeDecidesBeforeTheSubject() {
        // A follow leads to the person whatever else the row holds, and nowhere with no one to lead to.
        #expect(Notifications.target(NotificationRow(type: "follow", actorDid: Self.mira, actorHandle: "", subjectUri: Self.challengeUri))
            == .profile(did: Self.mira, handle: nil))
        #expect(Notifications.target(NotificationRow(type: "follow", actorDid: "", actorHandle: "mira.test", subjectUri: Self.challengeUri)) == nil)
        // A like of a challenge is still a challenge; an invite about an entry still opens the challenge page.
        #expect(Notifications.target(NotificationRow(type: "like", subjectUri: Self.challengeUri, subjectCollection: Self.challenge)) == .challenge(Self.challengeUri))
        #expect(Notifications.target(NotificationRow(type: "challenge_invite", subjectUri: Self.entryUri, subjectCollection: Self.entry)) == .challenge(Self.entryUri))
        #expect(Notifications.target(NotificationRow(type: "mystery", subjectUri: "", subjectCollection: Self.entry)) == nil)
        // A collection and a type are matched exactly: a look-alike is another string.
        #expect(Notifications.target(NotificationRow(type: "comment", subjectUri: Self.entryUri, subjectCollection: "to.atpota.trac\u{212A}er.entry"))
            == .record(Self.entryUri))
        #expect(Notifications.target(NotificationRow(type: "li\u{212A}e", subjectUri: Self.entryUri)) == .record(Self.entryUri))
        #expect(Notifications.text(NotificationRow(type: "li\u{212A}e")) == "Someone sent you a notification")
    }

    @Test func aRowsTimeAndClock() {
        #expect(Notifications.clock(Self.rows[0], cal: Self.cal) == "09:00")
        #expect(Notifications.clock(Self.rows[8], cal: Self.cal) == "")
        #expect(Notifications.time(NotificationRow(), cal: Self.cal) == 0)
        #expect(Notifications.time(nil, cal: Self.cal) == 0)
        let garbage = NotificationRow(indexedAt: "garbage")
        #expect(Notifications.time(garbage, cal: Self.cal).isNaN)
        #expect(Notifications.clock(garbage, cal: Self.cal) == "")
        // created_at when the row was never indexed.
        #expect(Notifications.time(Self.rows[4], cal: Self.cal) == Double(JSCoreFixture.ms(Self.cal.make(2026, 9, 15, 10, 0))))
        #expect(Notifications.clock(Self.rows[4], cal: Self.cal) == "10:00")
        #expect(Notifications.clock(nil, cal: Self.cal) == "")
    }

    @Test func whichOfTheTwoTimesIsRead() {
        let indexed = Self.at(18, 9, 0)
        let created = Self.at(15, 10, 0)
        let indexedMs = Double(JSCoreFixture.ms(Self.cal.make(2026, 9, 18, 9, 0)))
        let createdMs = Double(JSCoreFixture.ms(Self.cal.make(2026, 9, 15, 10, 0)))
        #expect(Notifications.time(NotificationRow(indexedAt: indexed, createdAt: created), cal: Self.cal) == indexedMs)
        #expect(Notifications.time(NotificationRow(indexedAt: "", createdAt: created), cal: Self.cal) == createdMs)
        // An indexed_at that does not parse is not passed over for the other.
        #expect(Notifications.time(NotificationRow(indexedAt: "garbage", createdAt: created), cal: Self.cal).isNaN)
        #expect(Notifications.time(NotificationRow(indexedAt: "", createdAt: ""), cal: Self.cal) == 0)
        // What the AppView sends: microseconds and "+00:00", cut to the millisecond.
        #expect(Notifications.time(NotificationRow(indexedAt: "2026-10-18T08:00:00.123456+00:00"), cal: Self.cal) == 1_792_310_400_123)
        #expect(Notifications.clock(NotificationRow(indexedAt: "2026-10-18T08:00:00.123456+00:00"), cal: Self.cal) == "09:00")
        // A timestamp with no offset is local time, so the zone decides the instant and not the clock.
        let losAngeles = JSCalendar(timeZone: TimeZone(identifier: "America/Los_Angeles")!)
        let local = NotificationRow(indexedAt: "2026-10-18T08:05:00")
        #expect(Notifications.time(local, cal: Self.cal) == 1_792_307_100_000)
        #expect(Notifications.time(local, cal: losAngeles) == 1_792_335_900_000)
        #expect(Notifications.clock(local, cal: losAngeles) == "08:05")
        #expect(Notifications.clock(NotificationRow(indexedAt: indexed), cal: losAngeles) == "01:00")
    }

    @Test func theEpochIsNoTime() {
        // `if (!ts)`: 0 is falsy, so the first millisecond of 1970 has no clock and no day.
        let epoch = NotificationRow(indexedAt: "1970-01-01T00:00:00.000Z")
        #expect(Notifications.time(epoch, cal: Self.cal) == 0)
        #expect(Notifications.clock(epoch, cal: Self.cal) == "")
        #expect(Notifications.groupByDay([epoch], now: Self.now, cal: Self.cal, words: Self.enUS).map(\.key) == ["unknown"])
        // The millisecond after it does (London was an hour ahead all of 1970).
        let after = NotificationRow(indexedAt: "1970-01-01T00:00:00.001Z")
        #expect(Notifications.time(after, cal: Self.cal) == 1)
        #expect(Notifications.clock(after, cal: Self.cal) == "01:00")
    }

    @Test func theDaysOfTheList() {
        let days = Notifications.groupByDay(Self.rows, now: Self.now, cal: Self.cal, words: Self.enUS)
        #expect(days.map(\.key) == ["2026-10-18", "2026-10-17", "2026-10-15", "2026-10-12", "unknown"])
        #expect(days.map(\.today) == [true, false, false, false, false])
        #expect(days[0].label == "Today")
        #expect(days[1].label == "Yesterday")
        #expect(JSCoreFixture.loose(days[2].label) == "Thursday October 15")
        #expect(JSCoreFixture.loose(days[3].label) == "Monday October 12")
        #expect(days[4].label == "Earlier")
        #expect(days[0].count == 3)
        #expect(days[0].countText == "3 notifications")
        #expect(days[4].count == 1)
        #expect(days[4].countText == "1 notification")
        // Rows keep their order inside a day.
        #expect(days[0].rows.map(\.n.id) == [1, 2, 10])
        #expect(days[0].rows.map(\.at) == [Self.cal.make(2026, 9, 18, 9, 0), Self.cal.make(2026, 9, 18, 8, 30), Self.cal.make(2026, 9, 18, 7, 0)])
        #expect(days[4].rows == [NotificationLine(n: Self.rows[8], at: nil)])

        let british = Notifications.groupByDay(Self.rows, now: Self.now, cal: Self.cal, words: Self.enGB)
        #expect(british.map(\.key) == days.map(\.key))
        #expect(british[0].label == "Today")
        #expect(british[1].label == "Yesterday")
        #expect(JSCoreFixture.loose(british[2].label) == "Thursday 15 October")
        #expect(british[4].label == "Earlier")
    }

    @Test func theUnreadableGoLast() {
        let items = [
            NotificationRow(indexedAt: Self.at(18, 9, 0)), NotificationRow(indexedAt: Self.at(16, 9, 0)), NotificationRow(),
            NotificationRow(createdAt: "nope"), NotificationRow(indexedAt: Self.at(17, 23, 30)),
        ]
        let days = Notifications.groupByDay(items, now: Self.now, cal: Self.cal, words: Self.enUS)
        #expect(days.map(\.key) == ["2026-10-18", "2026-10-17", "2026-10-16", "unknown"])
        #expect(days.map(\.count) == [1, 1, 1, 2])
        #expect(days[0].label == "Today")
        #expect(days[1].label == "Yesterday")
        #expect(JSCoreFixture.loose(days[2].label) == "Friday October 16")
        #expect(days[3].label == "Earlier")
        #expect(Notifications.groupByDay([], now: Self.now, cal: Self.cal, words: Self.enUS).isEmpty)
    }

    @Test func yesterdayIsTheDayBeforeNotADayAgo() {
        // 23:30 on the day the clocks went back, which had 25 hours: 24 hours ago is still today (00:30).
        let now = Self.cal.make(2026, 9, 25, 23, 30)
        let items = [
            NotificationRow(indexedAt: "2026-10-24T12:00:00.000Z"), NotificationRow(indexedAt: "2026-10-24T23:30:00.000Z"),
            NotificationRow(indexedAt: "2026-10-23T23:00:00.000Z"), NotificationRow(indexedAt: "2026-10-23T22:59:59.000Z"),
        ]
        let days = Notifications.groupByDay(items, now: now, cal: Self.cal, words: Self.enUS)
        #expect(days.map(\.key) == ["2026-10-25", "2026-10-24", "2026-10-23"])
        #expect(days.map(\.count) == [1, 2, 1])
        #expect(days[0].label == "Today")
        #expect(days[1].label == "Yesterday")
        #expect(JSCoreFixture.loose(days[2].label) == "Friday October 23")
        // The same rows read in Los Angeles fall on other days.
        let losAngeles = JSCalendar(timeZone: TimeZone(identifier: "America/Los_Angeles")!)
        let words = DateWords(locale: Locale(identifier: "en_US"), cal: losAngeles)
        let west = Notifications.groupByDay(items, now: now, cal: losAngeles, words: words)
        #expect(west.map(\.key) == ["2026-10-24", "2026-10-23"])
        #expect(west.map(\.count) == [2, 2])
        #expect(west[0].label == "Yesterday")
        #expect(JSCoreFixture.loose(west[1].label) == "Friday October 23")
    }

    @Test func aYearJSCannotReadBackSaysSo() {
        // The key of a day before the year 1000 has three digits, which `new Date(key + "T00:00:00")` calls invalid.
        let days = Notifications.groupByDay([NotificationRow(indexedAt: "0999-06-01T12:00:00Z")], now: Self.now, cal: Self.cal, words: Self.enUS)
        #expect(days.map(\.key) == ["999-06-01"])
        #expect(days[0].label == "Invalid Date")
    }

    @Test func aDayIsWordedInTheZoneItsKeyWasMadeIn() {
        // The key is `cal`'s day, so its words are too. A `words` made for another zone (one kept from before
        // the device moved) lends its locale and nothing else: midnight on the 15th in London is still the
        // 14th in Los Angeles, and the heading must not say so.
        let losAngeles = JSCalendar(timeZone: TimeZone(identifier: "America/Los_Angeles")!)
        let here = Notifications.groupByDay(Self.rows, now: Self.now, cal: Self.cal, words: Self.enUS)
        let mixed = Notifications.groupByDay(Self.rows, now: Self.now, cal: Self.cal, words: DateWords(locale: Self.enUS.locale, cal: losAngeles))
        #expect(mixed.map(\.key) == ["2026-10-18", "2026-10-17", "2026-10-15", "2026-10-12", "unknown"])
        #expect(mixed.map(\.label) == here.map(\.label))
        #expect(JSCoreFixture.loose(mixed[2].label) == "Thursday October 15")
        #expect(JSCoreFixture.loose(mixed[3].label) == "Monday October 12")
        // The locale is still the one handed over.
        let british = Notifications.groupByDay(Self.rows, now: Self.now, cal: Self.cal, words: DateWords(locale: Self.enGB.locale, cal: losAngeles))
        #expect(JSCoreFixture.loose(british[2].label) == "Thursday 15 October")
        // The other way round: days in Los Angeles, worded by a `words` made for London.
        let west = Notifications.groupByDay(Self.rows, now: Self.now, cal: losAngeles, words: Self.enUS)
        #expect(west.map(\.label) == Notifications.groupByDay(Self.rows, now: Self.now, cal: losAngeles,
                                                               words: DateWords(locale: Self.enUS.locale, cal: losAngeles)).map(\.label))
    }

    @Test func aDayBeforeOctober1582IsWordedInTheGregorianCalendar() {
        // A JS date counts every day in the Gregorian calendar, back past the day it was adopted
        // (15 October 1582), and so do the words of one. Each row is Node's answer.
        let rows = [
            ("1000-01-01T12:00:00Z", "1000-01-01", "Wednesday January 1"),
            ("1100-03-01T12:00:00Z", "1100-03-01", "Thursday March 1"),
            ("1200-02-29T12:00:00Z", "1200-02-29", "Tuesday February 29"),
            ("1500-03-01T12:00:00Z", "1500-03-01", "Thursday March 1"),
            // The ten days the change of calendar skipped are days like any other.
            ("1582-10-04T12:00:00Z", "1582-10-04", "Monday October 4"),
            ("1582-10-05T12:00:00Z", "1582-10-05", "Tuesday October 5"),
            ("1582-10-14T12:00:00Z", "1582-10-14", "Thursday October 14"),
            ("1582-10-15T12:00:00Z", "1582-10-15", "Friday October 15"),
            ("1700-03-01T12:00:00Z", "1700-03-01", "Monday March 1"),
        ]
        for (stamp, key, label) in rows {
            let days = Notifications.groupByDay([NotificationRow(indexedAt: stamp)], now: Self.now, cal: Self.cal, words: Self.enUS)
            #expect(days.map(\.key) == [key], "\(stamp)")
            #expect(days.first.map { JSCoreFixture.loose($0.label) } == label, "\(stamp)")
        }
        let british = Notifications.groupByDay([NotificationRow(indexedAt: "1000-01-01T12:00:00Z")], now: Self.now, cal: Self.cal, words: Self.enGB)
        #expect(british.first.map { JSCoreFixture.loose($0.label) } == "Wednesday 1 January")
    }

    @Test func keysOfUnequalLengthSortAsPlainText() {
        // A year before 1000 writes a shorter key. The web sorts keys with localeCompare, which in English
        // puts "-" before every digit, as plain text does; that order is the port's in every locale (06 §2.12).
        let stamps = ["0001-01-01T12:00:00Z", "1000-01-01T12:00:00Z", "0010-01-01T12:00:00Z", "0999-12-31T12:00:00Z", "0100-01-01T12:00:00Z",
                      "0000-06-01T12:00:00Z", "9999-12-31T12:00:00Z", "0099-12-31T12:00:00Z"]
        let days = Notifications.groupByDay(stamps.map { NotificationRow(indexedAt: $0) }, now: Self.now, cal: Self.cal, words: Self.enUS)
        #expect(days.map(\.key) == ["9999-12-31", "999-12-31", "99-12-31", "1000-01-01", "100-01-01", "10-01-01", "1-01-01", "0-06-01"])
        #expect(days.map { JSCoreFixture.loose($0.label) }
            == ["Friday December 31", "Invalid Date", "Invalid Date", "Wednesday January 1", "Invalid Date", "Invalid Date", "Invalid Date", "Invalid Date"])
    }

    @Test func aRowIsTheTablesRow() throws {
        let json = """
            {"id": 7, "recipient_did": "did:plc:alex", "type": "comment", "actor_did": "did:plc:mira", "actor_handle": "mira.test",
             "subject_uri": "at://did:plc:alex/to.atpota.tracker.entry/r2", "subject_collection": "to.atpota.tracker.entry",
             "record": {"text": "Dry at last", "createdAt": "2026-10-15T09:00:00.000Z"}, "indexed_at": "2026-10-15T09:00:01.123456+00:00",
             "created_at": null, "key": "k"}
            """
        let row = try JSONDecoder().decode(NotificationRow.self, from: Data(json.utf8))
        #expect(row == NotificationRow(
            id: 7, key: "k", type: "comment", actorDid: "did:plc:mira", actorHandle: "mira.test", subjectUri: Self.entryUri,
            subjectCollection: Self.entry, record: ["text": "Dry at last", "createdAt": "2026-10-15T09:00:00.000Z"],
            indexedAt: "2026-10-15T09:00:01.123456+00:00"))
        #expect(Notifications.text(row) == "@mira.test replied: Dry at last")
        // The same through the object the service hands over, and back to the table's column names.
        let object = try JSONDecoder().decode(JSONObject.self, from: Data(json.utf8))
        #expect(NotificationRow(row: object) == row)
        #expect(row.row == object.filter { $0.key != "recipient_did" && $0.key != "created_at" })
        #expect(try JSONDecoder().decode(NotificationRow.self, from: JSONEncoder().encode(row)) == row)
        // A decoder that rewrites keys leaves a row's alone.
        let snake = JSONDecoder()
        snake.keyDecodingStrategy = .convertFromSnakeCase
        #expect(try snake.decode(NotificationRow.self, from: Data(json.utf8)) == row)
    }

    @Test func aColumnOfTheWrongKindIsMissing() {
        let row = NotificationRow(row: [
            "id": .null, "type": 5, "actor_did": true, "actor_handle": ["a"], "subject_uri": ["x": 1], "subject_collection": 0,
            "record": "not an object", "indexed_at": 1_792_310_400_000, "created_at": false,
        ])
        #expect(row == NotificationRow())
        #expect(NotificationRow(row: ["record": ["a", "b"]]).record == nil)
        #expect(NotificationRow(row: ["id": "row-7"]).id == "row-7")
    }

    // MARK: js-social-basics-notifications.json

    @Test func theTypeWordsAreTheWebs() throws {
        let fixture: JSNotificationsFixture = try JSSocialBasicsFixture.load("js-social-basics-notifications")
        #expect(fixture.typeWord == Notifications.typeWord)
        #expect(fixture.locale == "en_US")
    }

    @Test func everyRowMatchesJS() throws {
        let fixture: JSNotificationsFixture = try JSSocialBasicsFixture.load("js-social-basics-notifications")
        var mismatches = Mismatches()
        var kinds: Set<String> = []
        for (index, row) in (fixture.rows ?? []).enumerated() {
            let what = "row \(index) (\(row.n?.type ?? "no type"), \(row.n?.indexedAt ?? row.n?.createdAt ?? "no time"))"
            let time = Notifications.time(row.n, cal: Self.cal)
            // A double as its bits would tell 0 from -0; the JS answers 0, NaN or whole milliseconds.
            mismatches.check(time.isNaN ? nil : time, row.t, "notificationTime \(what)")
            mismatches.checkText(Notifications.text(row.n), row.text, "textFor \(what)")
            mismatches.checkText(Self.spelled(Notifications.target(row.n)), Self.spelled(row.target), "targetFor \(what)")
            mismatches.checkText(Notifications.clock(row.n, cal: Self.cal), row.clock, "clockFor \(what)")
            kinds.insert(row.target?.kind ?? "none")
        }
        mismatches.report("notificationTime, textFor, targetFor and clockFor")
        #expect(kinds == ["profile", "challenge", "activity", "record", "none"], "the rows lead everywhere a row can")
    }

    @Test(arguments: ["js-social-basics-notifications", "js-social-basics-notifications-gb"])
    func everyGroupMatchesJS(name: String) throws {
        let fixture: JSNotificationsFixture = try JSSocialBasicsFixture.load(name)
        let words = DateWords(locale: Locale(identifier: fixture.locale), cal: Self.cal)
        let fixed: Set<String> = ["Today", "Yesterday", "Earlier", "Invalid Date"]
        var mismatches = Mismatches()
        var worded = 0
        for (index, group) in fixture.groups.enumerated() {
            let what = "group \(index) (\(group.items.count) rows)"
            let days = Notifications.groupByDay(group.items, now: JSCoreFixture.date(ms: group.now), cal: Self.cal, words: words)
            mismatches.check(days.map(\.key), group.days.map(\.key), "keys of \(what)")
            guard days.count == group.days.count else { continue }
            for (got, want) in zip(days, group.days) {
                let day = "\(want.key) of \(what)"
                mismatches.check(got.today, want.today, "today, \(day)")
                mismatches.check(got.count, want.count, "count, \(day)")
                mismatches.checkText(got.countText, want.countText, "countText, \(day)")
                mismatches.check(got.rows, want.rows.map { NotificationLine(n: group.items[$0.i], at: $0.at.map(JSCoreFixture.date(ms:))) }, "rows, \(day)")
                // The three English words are exact; a date in the locale's words is compared loosely (04 §2.0.3).
                if fixed.contains(want.label) {
                    mismatches.checkText(got.label, want.label, "label, \(day)")
                } else {
                    worded += 1
                    mismatches.checkText(JSCoreFixture.loose(got.label), JSCoreFixture.loose(want.label), "label, \(day)")
                }
            }
        }
        mismatches.report("groupByDay in \(fixture.locale)")
        #expect(worded > 0, "no day older than yesterday")
    }

    // MARK: Helpers

    /// A target as one line, so two can be compared by code unit.
    private static func spelled(_ target: NotificationTarget?) -> String? {
        switch target {
        case nil: nil
        case .profile(let did, let handle)?: "profile | \(did) | \(handle.map { "\"\($0)\"" } ?? "nil")"
        case .challenge(let uri)?: "challenge | \(uri)"
        case .activity(let uri)?: "activity | \(uri)"
        case .record(let uri)?: "record | \(uri)"
        }
    }

    private static func spelled(_ target: JSNotificationsFixture.Row.Target?) -> String? {
        guard let target else { return nil }
        if target.kind == "profile" {
            return "profile | \(target.did ?? "?") | \(target.handle.map { "\"\($0)\"" } ?? "nil")"
        }
        return "\(target.kind) | \(target.uri ?? "?")"
    }
}
