// Journals: `src/utils/journal.js` (docs/ios/port/04-utils-core.md §2.20,
// §3.10, vectors §5.19; check-journalboard's journal groups). Europe/London
// and en-GB unless a test names another locale. Date words are matched
// loosely where ICU versions punctuate them apart (00 §6.4 pitfall 12). The
// rows marked Node were computed by Node 22 with TZ=Europe/London and the web
// module imported as it is (K2.4's differential run).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct JournalTests {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static func journal(_ locale: String) -> Journal {
        Journal(cal: cal, words: DateWords(locale: Locale(identifier: locale), cal: cal))
    }
    static let j = journal("en-GB")
    /// Sunday 18 October 2026, 20:20 BST.
    static let now = cal.make(2026, 9, 18, 20, 20)

    static func rec(_ rkey: String, _ value: JSONObject) -> EntryRef {
        EntryRef(uri: "at://did:plc:checkjournal/to.atpota.tracker.entry/\(rkey)", rkey: rkey,
                 collection: "to.atpota.tracker.entry", value: value)
    }
    /// The bench's `note(rkey, daysAgo, hour, text, extra)`.
    static func note(_ rkey: String, _ n: Int, _ h: Int, _ text: String, _ extra: JSONObject = [:]) -> EntryRef {
        let d = cal.make(2026, 9, 18 - n, h)
        var v: JSONObject = ["date": .string(cal.dayKey(d)), "createdAt": .string(ISOTime.string(d)), "value": 1,
                             "note": .string(text)]
        v.merge(extra) { $1 }
        return rec(rkey, v)
    }
    /// The bench's `img(cid, alt)`.
    static func img(_ cid: String, _ alt: String? = nil) -> JSONValue {
        var o: JSONObject = ["image": ["$type": "blob", "ref": ["$link": .string(cid)], "mimeType": "image/jpeg",
                                       "size": 10]]
        o["alt"] = alt.map(JSONValue.string)
        return .object(o)
    }
    static func photo(_ cid: String, _ alt: String? = nil) -> EntryImage { EntryImage(raw: img(cid, alt).objectValue!) }

    // MARK: Order and days

    @Test func newestFirst() {
        let list = [Self.note("a", 3, 9, "old"), Self.note("b", 0, 8, "morning"), Self.note("c", 0, 21, "evening"),
                    Self.note("d", 0, 21, "same minute later rkey")]
        #expect(Journal.newestEntries(list).map(\.rkey) == ["d", "c", "b", "a"])
        #expect(Journal.newestEntries([Self.rec("x", [:]), Self.rec("y", ["date": ""]), Self.rec("z", ["date": .null])])
            .isEmpty)
        // Entries equal in all three keep their order; one never written has the lowest time.
        let same = [Self.rec("k", ["date": "2026-10-18", "note": "1"]), Self.rec("k", ["date": "2026-10-18", "note": "2"]),
                    Self.note("a", 0, 1, "written")]
        #expect(Journal.newestEntries(same).map { $0.entry.note } == ["written", "1", "2"])
    }

    @Test func dayHeadings() {
        #expect(Self.j.dayHeading("2026-10-18", now: Self.now) == "Today")
        #expect(Self.j.dayHeading("2026-10-17", now: Self.now) == "Yesterday")
        #expect(Self.j.dayHeading("2026-10-15", now: Self.now).wholeMatch(of: /Thursday,? 15 October/) != nil)
        #expect(Self.j.dayHeading("2025-12-31", now: Self.now).wholeMatch(of: /Wednesday,? 31 December 2025/) != nil)
        #expect(Self.j.dayHeading("", now: Self.now) == "")
        #expect(Self.j.dayHeading(nil, now: Self.now) == "")
        #expect(Self.j.dayHeading("2026-10-31", now: Self.cal.make(2026, 10, 1, 9)) == "Yesterday") // across months
        #expect(Self.j.dayHeading("2025-12-31", now: Self.cal.make(2026, 0, 1, 9)) == "Yesterday") // across years
        // Node: the locale's own order, and a key that isn't a day.
        #expect(Self.journal("en_US").dayHeading("2026-10-15", now: Self.now) == "Thursday, October 15")
        #expect(Self.journal("en_US").dayHeading("2025-10-18", now: Self.now) == "Saturday, October 18, 2025")
        #expect(Self.j.dayHeading("junk", now: Self.now) == "Invalid Date")
    }

    @Test func daysAndPages() {
        let list = (0 ..< 30).map { Self.note(($0 < 10 ? "r0" : "r") + "\($0)", $0 / 2, 10 + $0 % 2, "n\($0)") }
        let page = Self.j.journalDays(list, now: Self.now, limit: Journal.page)
        #expect(Journal.page == 25)
        #expect(page.total == 30 && page.shown == 25 && page.more)
        #expect(page.days[0].heading == "Today")
        #expect(page.days.allSatisfy { $0.items.count <= 2 })
        let all = Self.j.journalDays(list, now: Self.now)
        #expect(all.shown == 30 && !all.more)
        #expect(all.days.map(\.items.count).reduce(0, +) == 30)
        #expect(all.days.map(\.date) == (0 ..< 15).map { Self.cal.dayKey(Self.cal.make(2026, 9, 18 - $0)) })
        // Node: a limit under 1 shows none and says there are more.
        for limit in [0, -3] {
            #expect(Self.j.journalDays(list, now: Self.now, limit: limit)
                == JournalPage(days: [], shown: 0, total: 30, more: true))
        }
        #expect(Self.j.journalDays([], now: Self.now) == JournalPage(days: [], shown: 0, total: 0, more: false))
    }

    // MARK: One entry

    @Test func anItem() {
        let it = Self.j.journalItem(Self.note("k", 0, 20, "words", ["title": "  Bean rows ", "choice": "Rain",
                                                                    "images": [Self.img("c1", "A"), ["alt": "no blob"]]]),
                                    day: "")
        #expect(it.title == "Bean rows" && it.text == "words" && it.choice == "Rain")
        #expect(it.photos == [Self.photo("c1", "A")]) // a photo without a blob is not a photo
        #expect(it.name == "“Bean rows”")
        #expect(it.id == "k" && it.rkey == "k" && it.date == "2026-10-18" && it.time == "20:00")
        #expect(Self.j.journalItem(Self.note("k", 0, 20, "words"), day: "").name == "the entry at 20:00")
        // Node: no rkey, a title that is a number, a note that is 0, a choice kept as it is.
        let odd = Self.j.journalItem(Self.rec("", ["date": "2026-10-18", "createdAt": "2026-10-18T07:00:00.000Z",
                                                   "title": 5, "note": 0, "choice": "  Rain "]), day: "")
        #expect(odd.id == "2026-10-18-2026-10-18T07:00:00.000Z" && odd.rkey == nil && odd.time == "08:00")
        #expect(odd.title == "5" && odd.text == "" && odd.choice == "  Rain " && odd.name == "“5”")
    }

    @Test func names() throws {
        let sameTime = [Self.note("a", 0, 7, "", ["choice": "Cloudy"]), Self.note("b", 1, 7, "", ["choice": "Cloudy"]),
                        Self.note("c", 3, 7, "x"), Self.note("d", 4, 7, "y")]
        let names = Self.j.journalDays(sameTime, now: Self.now).days.flatMap { $0.items.map(\.name) }
        #expect(Set(names).count == 4)
        #expect(names[0] == "“Cloudy” from today, 07:00")
        #expect(names[1] == "“Cloudy” from yesterday, 07:00")
        #expect(names[2].wholeMatch(of: /the entry from \w+,? \d+ \w+(?: \d{4})?, 07:00/) != nil, "\(names[2])")
        #expect(names.allSatisfy { !$0.contains("—") })
        #expect(Journal.entryName(title: "Bean rows", choice: "Rain", time: "20:47", day: "Tuesday 13 October")
            == "“Bean rows” from Tuesday 13 October, 20:47")
        // Node
        #expect(Journal.entryName(title: "", choice: "", time: "", day: "") == "the entry")
        #expect(Journal.entryName(title: "", choice: " Rain ", time: "", day: "Today") == "“Rain” from today")
        #expect(Journal.entryName(title: "", choice: "", time: "", day: "Yesterday") == "the entry from yesterday")
    }

    // MARK: Photos

    @Test func photosKeptAndAdded() {
        let entry = Self.rec("e", ["images": [Self.img("a", "one"), Self.img("b", "two"), Self.img("c")]])
        #expect(Journal.photosOf(entry).count == 3)
        #expect(Journal.keptPhotos(entry, removed: [1]).map(\.image?.cid) == ["a", "c"])
        #expect(Journal.photoRoom(Journal.keptPhotos(entry, removed: [])) == 1)
        #expect(Journal.photoRoom([]) == 4)
        #expect(Journal.photoRoom(Array(repeating: Self.photo("x"), count: 6)) == 0)
        #expect(Journal.imagesForEdit(entry, removed: [], uploaded: []) == nil) // the store leaves them
        #expect(Journal.imagesForEdit(entry, removed: [0], uploaded: [])?.count == 2)
        let added = Journal.imagesForEdit(entry, removed: [], uploaded: [Self.photo("d"), Self.photo("e")])
        #expect(added?.map(\.image?.cid) == ["a", "b", "c", "d"]) // after the kept ones, four at most
        #expect(Journal.imagesForEdit(entry, removed: [0, 1, 2], uploaded: []) == [])
        #expect(Journal.imagesForEdit(Self.rec("n", [:]), removed: [], uploaded: [Self.photo("z")])
            == [Self.photo("z")])
        #expect(Journal.imagesForEdit(Self.rec("n", [:]), removed: [3], uploaded: []) == nil) // nothing to remove
        // Images that aren't a list, and items that aren't photos.
        #expect(Journal.photosOf(Self.rec("n", ["images": "x"])).isEmpty)
        #expect(Journal.photosOf(Self.rec("n", ["images": [.null, "x", ["image": ""], ["image": .null]]])).isEmpty)
    }

    @Test func theConfirm() {
        let one = Journal.deleteEntryWords(title: "Bean rows", photoCount: 1)
        #expect(one.title == "Delete “Bean rows”?" && one.text == "Its photo goes with it. This can’t be undone.")
        let two = Journal.deleteEntryWords(title: "", photoCount: 2)
        #expect(two.title == "Delete this entry?" && two.text == "Its 2 photos go with it. This can’t be undone.")
        #expect(Journal.spacePhotos == "Photos can’t go in a private space yet.")
    }

    @Test func theViewer() {
        #expect(Journal.photoLabel(0, 3) == "Photo 1 of 3")
        #expect(Journal.photoLabel(0, 1) == "Photo")
        #expect(Journal.photoName(Self.photo("a", " Beans "), 0, 2) == "Beans")
        #expect(Journal.photoName(Self.photo("a"), 1, 2) == "Photo 2 of 2, no description")
        #expect(Journal.photoName(Self.photo("a", "  "), 0, 1) == "Photo, no description")
        #expect(Journal.stepPhoto(0, 3, -1) == 0)
        #expect(Journal.stepPhoto(2, 3, 1) == 2)
        #expect(Journal.stepPhoto(1, 3, 1) == 2)
        // Node: no photos, no direction (on), past the end.
        #expect(Journal.stepPhoto(0, 0, 1) == 0 && Journal.stepPhoto(1, 3, 0) == 2 && Journal.stepPhoto(9, 3, -1) == 2)
    }

    // MARK: The composer

    @Test func whatTheComposerNeeds() {
        #expect(Journal.composerBlocker(kind: "note", text: "  ", choice: "") == "Write something to save.")
        #expect(Journal.composerBlocker(kind: "note", text: "", choice: "Rain") == "Write something to save.")
        #expect(Journal.composerBlocker(kind: "composer", text: "x", choice: "") == "")
        #expect(Journal.composerBlocker(kind: "choice", text: "", choice: "Rain") == "")
        #expect(Journal.composerBlocker(kind: "choice", text: "x", choice: "") == "")
        #expect(Journal.composerBlocker(kind: "choice", text: " ", choice: " ") == "Pick one, or write a note.")
    }

    @Test func wordsToPick() {
        #expect(Journal.choiceOptions([" Clear", "Rain", "Rain", "", "Fog"], current: "") == ["Clear", "Rain", "Fog"])
        #expect(Journal.choiceOptions(["Clear"], current: "Sleet") == ["Sleet", "Clear"])
        #expect(Journal.choiceOptions(["Clear"], current: "Clear") == ["Clear"])
        // Words that only look alike are two words, as JS strings are.
        #expect(Journal.choiceOptions(["\u{E9}", "e\u{301}"], current: "").count == 2)
    }

    @Test func afterASave() {
        #expect(Journal.savedWords("Garden log") == "Added to Garden log")
        #expect(Journal.savedWords("") == "Added to the journal")
        #expect(Journal.savedWords(nil) == "Added to the journal")
        #expect(Journal.savedWords("x", edit: true) == "Saved the entry")
    }

    @Test func limits() {
        #expect(Journal.limits == (title: 200, text: 3000, alt: 1000, choice: 100, photos: 4))
    }
}
