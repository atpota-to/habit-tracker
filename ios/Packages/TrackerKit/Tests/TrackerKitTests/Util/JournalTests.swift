import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture
private typealias X = JSLevelingDatasetFixture

/// utils/journal.js (04 §2.20): the rows of 04 §5.19 (from
/// check-journalboard), then every row of `js-journal-composer.json` and of
/// the `js-journal-days-*.json` files, which hold what the web's own
/// journal.js answered.
@Suite struct JournalTests {
    private static let cal = JSCoreFixture.london
    private static let journal = Journal(cal: cal, locale: Locale(identifier: "en_GB"))
    /// `NOW`: Sunday 18 October 2026, 20:20 in London. (The bench reads the
    /// real clock and dates its notes back from it; here the moment is
    /// pinned.)
    private static let now = cal.make(2026, 9, 18, 20, 20)

    private static func ago(_ days: Int, _ hour: Int = 20, _ minute: Int = 0) -> Date {
        let p = cal.parts(of: now)
        return cal.make(p.year, p.month0, p.day - days, hour, minute)
    }

    /// The bench's `note`: a list entry written `days` ago at `hour`.
    private static func note(_ rkey: String, _ days: Int, _ hour: Int, _ text: String, _ extra: JSONObject = [:]) -> EntryRef {
        var value: JSONObject = ["date": .string(cal.dayKey(ago(days))), "createdAt": .string(ISOTime.string(ago(days, hour))), "value": 1,
                                 "note": .string(text)]
        value.merge(extra) { _, new in new }
        return JSSmallFixture.record(.entry, rkey: rkey, value: value)
    }

    private static func img(_ cid: String, _ alt: String? = nil) -> JSONValue {
        var image: JSONObject = ["image": ["$type": "blob", "ref": ["$link": .string(cid)], "mimeType": "image/jpeg", "size": 10]]
        if let alt { image["alt"] = .string(alt) }
        return .object(image)
    }

    private static func image(_ cid: String, _ alt: String? = nil) -> EntryImage {
        EntryImage(raw: img(cid, alt).objectValue ?? [:])
    }

    // MARK: - 04 §5.19: the journal

    @Test func newestFirstByDayThenTimeThenKey() {
        let list = [Self.note("a", 3, 9, "old"), Self.note("b", 0, 8, "morning"), Self.note("c", 0, 21, "evening"),
                    Self.note("d", 0, 21, "same minute later rkey")]
        #expect(Journal.newestEntries(list).map(\.rkey) == ["d", "c", "b", "a"])
        // An entry without a day is left out.
        #expect(Journal.newestEntries([JSSmallFixture.record(.entry, rkey: "x", value: [:])]).isEmpty)
    }

    @Test func dayHeadings() {
        #expect(Self.journal.dayHeading("2026-10-18", now: Self.now) == "Today")
        #expect(Self.journal.dayHeading("2026-10-17", now: Self.now) == "Yesterday")
        #expect(Self.journal.dayHeading("2026-10-15", now: Self.now) == "Thursday 15 October")
        let otherYear = Self.journal.dayHeading("2025-12-31", now: Self.now)
        #expect(otherYear.wholeMatch(of: /Wednesday,? 31 December 2025/) != nil, "another year: \(otherYear)")
        #expect(Self.journal.dayHeading("", now: Self.now) == "")
        #expect(Self.journal.dayHeading(nil, now: Self.now) == "")
        // Across a month's end, yesterday is still yesterday.
        #expect(Self.journal.dayHeading("2026-10-31", now: Self.cal.make(2026, 10, 1, 9)) == "Yesterday")
        // Text that is no day reads as the JS's Invalid Date does.
        #expect(Self.journal.dayHeading("junk", now: Self.now) == "Invalid Date")
    }

    @Test func daysItemsAndPaging() {
        let list = (0..<30).map { Self.note("r" + ($0 < 10 ? "0" : "") + String($0), $0 / 2, 10 + $0 % 2, "n\($0)") }
        let paged = Self.journal.journalDays(list, now: Self.now, limit: Journal.page)
        #expect(paged.total == 30)
        #expect(paged.shown == 25)
        #expect(paged.more)
        #expect(paged.days.first?.heading == "Today")
        #expect(paged.days.allSatisfy { $0.items.count <= 2 })
        let all = Self.journal.journalDays(list, now: Self.now)
        #expect(all.shown == 30)
        #expect(!all.more)
        #expect(all.days.reduce(0) { $0 + $1.items.count } == 30)
        #expect(Self.journal.journalDays(list, now: Self.now, limit: 0).days.isEmpty)
        #expect(Self.journal.journalDays(list, now: Self.now, limit: -2).shown == 0)
    }

    @Test func anItem() {
        let entry = Self.note("k", 0, 20, "words", ["title": "  Bean rows ", "choice": "Rain", "images": [Self.img("c1", "A"), ["alt": "no blob"]]])
        let item = Self.journal.journalItem(entry)
        #expect(item.title == "Bean rows")
        #expect(item.text == "words")
        #expect(item.choice == "Rain")
        // A photo without a blob is not a photo.
        #expect(item.photos.count == 1)
        #expect(item.name == "\u{201C}Bean rows\u{201D}")
        #expect(item.id == "k")
        #expect(item.rkey == "k")
        #expect(item.date == "2026-10-18")
        #expect(item.entry == entry)

        let untitled = Self.journal.journalItem(Self.note("k", 0, 20, "words"))
        #expect(untitled.time == "20:00")
        #expect(untitled.name == "the entry at 20:00")
    }

    @Test func aNameCarriesItsDay() {
        // The same time on two days, or a pick-a-word list's same word,
        // never names two menus alike.
        let sameTime = [Self.note("a", 0, 7, "", ["choice": "Cloudy"]), Self.note("b", 1, 7, "", ["choice": "Cloudy"]), Self.note("c", 3, 7, "x"),
                        Self.note("d", 4, 7, "y")]
        let names = Self.journal.journalDays(sameTime, now: Self.now).days.flatMap { $0.items.map(\.name) }
        #expect(Set(names).count == names.count, "distinct names: \(names)")
        #expect(names[0] == "\u{201C}Cloudy\u{201D} from today, 07:00")
        #expect(names[1] == "\u{201C}Cloudy\u{201D} from yesterday, 07:00")
        #expect(names[2].wholeMatch(of: /the entry from \w+,? \d+ \w+, 07:00/) != nil, "an untitled entry: \(names[2])")
        // A title wins over a word.
        #expect(Journal.entryName(title: "Bean rows", choice: "Rain", time: "20:47", day: "Tuesday 13 October")
            == "\u{201C}Bean rows\u{201D} from Tuesday 13 October, 20:47")
        for name in names { #expect(!name.contains("\u{2014}")) }
    }

    // MARK: - 04 §5.19: photos

    @Test func photosKeptRemovedAddedNeverMoreThanFour() {
        let entry = JSSmallFixture.record(.entry, rkey: "e", value: ["images": [Self.img("a", "one"), Self.img("b", "two"), Self.img("c")]])
        #expect(Journal.photosOf(entry).count == 3)
        #expect(Journal.keptPhotos(entry, removed: [1]).map(\.image?.cid) == ["a", "c"])
        #expect(Journal.photoRoom(Journal.keptPhotos(entry, removed: [])) == 1)
        #expect(Journal.photoRoom([]) == 4)
        // Nothing changed: nil, and the store leaves the photos alone.
        #expect(Journal.imagesForEdit(entry, removed: [], uploaded: []) == nil)
        #expect(Journal.imagesForEdit(entry, removed: [0], uploaded: [])?.count == 2)
        let added = Journal.imagesForEdit(entry, removed: [], uploaded: [Self.image("d"), Self.image("e")])
        #expect(added?.count == 4)
        #expect(added?[3].image?.cid == "d")
        // Removing all writes an empty list.
        #expect(Journal.imagesForEdit(entry, removed: [0, 1, 2], uploaded: []) == [])
        #expect(Journal.imagesForEdit(JSSmallFixture.record(.entry, rkey: "e", value: [:]), removed: [], uploaded: [Self.image("z")])?.count == 1)
    }

    @Test func theConfirmBeforeDeletingAnEntryWithPhotos() {
        let one = Journal.deleteEntryWords(title: "Bean rows", photoCount: 1)
        #expect(one.title == "Delete \u{201C}Bean rows\u{201D}?")
        #expect(one.text.hasPrefix("Its photo goes"))
        #expect(one.text == "Its photo goes with it. This can\u{2019}t be undone.")
        let two = Journal.deleteEntryWords(title: "", photoCount: 2)
        #expect(two.title == "Delete this entry?")
        #expect(two.text.hasPrefix("Its 2 photos go"))
        for text in [one.title, one.text, two.text, Journal.spacePhotos] { #expect(!text.contains("\u{2014}")) }
        #expect(Journal.spacePhotos.contains("private space"))
        // Of an item, as the journal's menu hands one over.
        let entry = Self.note("k", 0, 20, "words", ["title": " Bean rows ", "images": [Self.img("a")]])
        #expect(Journal.deleteEntryWords(Self.journal.journalItem(entry)) == one)
    }

    // MARK: - 04 §5.19: the composer

    @Test func whatTheComposerNeeds() {
        #expect(Journal.composerBlocker(kind: "note", text: "  ") != "")
        #expect(Journal.composerBlocker(kind: "composer", text: "x") == "")
        #expect(Journal.composerBlocker(kind: "choice", choice: "Rain") == "")
        #expect(Journal.composerBlocker(kind: "choice", text: "x") == "")
        #expect(Journal.composerBlocker(kind: "choice") != "")
        #expect(Journal.composerBlocker(kind: "choice") == "Pick one, or write a note.")
        #expect(Journal.composerBlocker(kind: "note") == "Write something to save.")
    }

    @Test func theWordsToPick() {
        #expect(Journal.choiceOptions([" Clear", "Rain", "Rain", "", "Fog"], current: "") == ["Clear", "Rain", "Fog"])
        // An old pick the list lost comes first.
        #expect(Journal.choiceOptions(["Clear"], current: "Sleet") == ["Sleet", "Clear"])
        #expect(Journal.choiceOptions(["Clear"], current: "Clear") == ["Clear"])
        // Two spellings of one word are two words, as in the JS.
        #expect(Journal.choiceOptions(["\u{E9}", "e\u{301}"]).count == 2)
    }

    @Test func savedWords() {
        #expect(Journal.savedWords("Garden log") == "Added to Garden log")
        #expect(Journal.savedWords("x", edit: true) == "Saved the entry")
        #expect(Journal.savedWords(nil) == "Added to the journal")
        #expect(Journal.savedWords("") == "Added to the journal")
    }

    // MARK: - 04 §5.19: the viewer

    @Test func theViewer() {
        #expect(Journal.photoLabel(0, 3) == "Photo 1 of 3")
        #expect(Journal.photoLabel(0, 1) == "Photo")
        #expect(Journal.photoName(Self.image("a", " Beans "), 0, 2) == "Beans")
        #expect(Journal.photoName(Self.image("a"), 1, 2) == "Photo 2 of 2, no description")
        #expect(Journal.stepPhoto(0, 3, -1) == 0)
        #expect(Journal.stepPhoto(2, 3, 1) == 2)
        #expect(Journal.stepPhoto(1, 3, 1) == 2)
    }

    @Test func theLimitsAreTheEntryLexicons() {
        #expect(Journal.limits.title == 200)
        #expect(Journal.limits.text == 3000)
        #expect(Journal.limits.alt == 1000)
        #expect(Journal.limits.photos == 4)
        #expect(Journal.limits.choice == 100)
        #expect(Journal.page == 25)
    }

    @Test func nothingTrapsAtTheEdgesOfAnInt() {
        #expect(Journal.stepPhoto(.max, 3, 1) == 2)
        #expect(Journal.stepPhoto(.min, 3, -1) == 0)
        #expect(Journal.stepPhoto(0, .max, .min) == 0)
        #expect(Journal.photoLabel(.max, 2) == "Photo \(Int.max) of 2")
        #expect(Self.journal.journalDays([Self.note("a", 0, 9, "x")], now: Self.now, limit: .min).days.isEmpty)
        #expect(Self.journal.journalDays([Self.note("a", 0, 9, "x")], now: Self.now, limit: .max).shown == 1)
    }

    // MARK: - The web's own answers: the composer

    private static func strings(_ value: JSONValue?) throws -> [String] {
        try F.list(value).map { try F.string($0) }
    }

    private static func images(_ list: [EntryImage]) -> JSONValue {
        .array(list.map { .object($0.raw) })
    }

    @Test func everyRowOfTheComposerFixture() throws {
        let fixture = try X.load("js-journal-composer")
        var m = Mismatches()

        let limits: JSONValue = ["title": .int(Journal.limits.title), "text": .int(Journal.limits.text), "alt": .int(Journal.limits.alt),
                                 "choice": .int(Journal.limits.choice), "photos": .int(Journal.limits.photos)]
        m.checkJSON(limits, fixture["limits"], "JOURNAL_LIMITS")
        m.check(Journal.page, try F.int(fixture["page"]), "JOURNAL_PAGE")
        m.checkText(Journal.spacePhotos, try F.string(fixture["spacePhotos"]), "SPACE_PHOTOS")

        for (index, row) in try F.rows(fixture["newest"]).enumerated() {
            let entries = try X.entries(row["e"])
            m.check(X.places(of: Journal.newestEntries(entries), in: entries), try F.list(row["order"]).map { try F.int($0) }, "newestEntries \(index)")
        }
        for (index, row) in try F.rows(fixture["photos"]).enumerated() {
            let entry = JSSmallFixture.record(.entry, rkey: "e", value: try F.object(row["value"]))
            m.checkJSON(Self.images(Journal.photosOf(entry)), row["own"], "photosOf \(index)")
            for edit in try F.rows(row["edits"]) {
                let removed = Set(try F.list(edit["removed"]).map { try F.int($0) })
                let uploaded = try F.rows(edit["uploaded"]).map(EntryImage.init(raw:))
                let kept = Journal.keptPhotos(entry, removed: removed)
                m.checkJSON(Self.images(kept), edit["kept"], "keptPhotos \(index) without \(removed.sorted())")
                m.check(Journal.photoRoom(kept), try F.int(edit["room"]), "photoRoom \(index)")
                m.checkJSON(Journal.imagesForEdit(entry, removed: removed, uploaded: uploaded).map(Self.images) ?? .null, edit["out"],
                            "imagesForEdit \(index) without \(removed.sorted()), with \(uploaded.count) new")
            }
        }
        for row in try F.lists(fixture["names"]) {
            let got = Journal.entryName(title: row[0].stringValue ?? "", choice: row[1].stringValue ?? "", time: row[2].stringValue ?? "",
                                        day: row[3].stringValue ?? "")
            m.checkText(got, try F.string(row[4]), "entryName(\(X.text(.array(Array(row[0...3])))))")
        }
        for row in try F.lists(fixture["labels"]) {
            m.checkText(Journal.photoLabel(try F.int(row[0]), try F.int(row[1])), try F.string(row[2]), "photoLabel(\(row[0]), \(row[1]))")
        }
        for row in try F.lists(fixture["photoNames"]) {
            let image = row[0].objectValue.map(EntryImage.init(raw:))
            m.checkText(Journal.photoName(image, try F.int(row[1]), try F.int(row[2])), try F.string(row[3]), "photoName(\(X.text(row[0])))")
        }
        for row in try F.lists(fixture["steps"]) {
            let (index, count, dir) = (try F.int(row[0]), try F.int(row[1]), try F.int(row[2]))
            m.check(Journal.stepPhoto(index, count, dir), try F.int(row[3]), "stepPhoto(\(index), \(count), \(dir))")
        }
        for row in try F.lists(fixture["blockers"]) {
            let got = Journal.composerBlocker(kind: try F.string(row[0]), text: row[1].stringValue ?? "", choice: row[2].stringValue ?? "")
            m.checkText(got, try F.string(row[3]), "composerBlocker(\(X.text(.array(Array(row[0...2])))))")
        }
        for row in try F.lists(fixture["options"]) {
            let got = Journal.choiceOptions(try Self.strings(row[0]), current: row[1].stringValue ?? "")
            m.checkLines(got, try Self.strings(row[2]), "choiceOptions(\(X.text(row[0])), \(X.text(row[1])))")
        }
        for row in try F.lists(fixture["deletes"]) {
            let got = Journal.deleteEntryWords(title: try F.string(row[0]), photoCount: try F.int(row[1]))
            m.checkLines([got.title, got.text], [try F.string(row[2]), try F.string(row[3])], "deleteEntryWords(\(row[0]), \(row[1]))")
        }
        for row in try F.lists(fixture["saved"]) {
            m.checkText(Journal.savedWords(row[0].stringValue, edit: row[1].boolValue ?? false), try F.string(row[2]), "savedWords(\(X.text(row[0])), \(X.text(row[1])))")
        }
        m.report("journal.js: the composer, photos and words")
        X.note("the composer fixture", m)
        #expect(m.checked > 900, "the composer fixture has lost rows (\(m.checked) checked)")
    }

    // MARK: - The web's own answers: days

    /// An item as the exporter's `itemRow` holds one.
    private static func json(_ item: JournalItem) -> JSONValue {
        [
            "id": .string(item.id), "rkey": item.rkey.map(JSONValue.string) ?? .null, "date": .string(item.date), "time": .string(item.time),
            "title": .string(item.title), "text": .string(item.text), "choice": .string(item.choice), "photos": .int(item.photos.count),
            "name": .string(item.name),
        ]
    }

    /// The fixture's item with a missing date as the Swift item holds it: `""`.
    private static func item(_ value: JSONValue?) throws -> JSONValue {
        var row = try F.object(value)
        if row["date"] == nil || row["date"] == .null { row["date"] = "" }
        return .object(row)
    }

    private static func check(_ m: inout Mismatches, _ what: String, _ page: JournalPage, _ entries: [EntryRef], _ want: JSONObject,
                              otherZoneData: Bool) throws {
        let days = try F.lists(want["days"])
        m.check([page.shown, page.total, page.days.count], [try F.int(want["shown"]), try F.int(want["total"]), days.count], "\(what): shown, total, days",
                zoneDataDiffers: otherZoneData)
        m.check(page.more, try F.bool(want["more"]), "\(what): more")
        for (day, row) in zip(page.days, days) {
            m.checkText(day.date, try F.string(row[0]), "\(what): a day's date")
            m.checkWords(day.heading, try F.string(row[1]), "\(what): the heading of \(day.date)", zoneDataDiffers: otherZoneData)
            m.check(X.places(of: day.items.map(\.entry), in: entries), try F.list(row[2]).map { try F.int($0) }, "\(what): the entries of \(day.date)",
                    zoneDataDiffers: otherZoneData)
            // A name holds its day's heading: compared as date words are.
            m.checkLines(day.items.map { JSCoreFixture.loose($0.name) }, try strings(row[3]).map(JSCoreFixture.loose), "\(what): the names of \(day.date)",
                         zoneDataDiffers: otherZoneData)
        }
    }

    @Test(arguments: ["london", "gb", "santiago", "utc"])
    func everyRowOfADaysFixture(name: String) throws {
        let fixture = try X.load("js-journal-days-\(name)")
        let (cal, locale, otherZoneData) = try X.setting(fixture)
        let journal = Journal(cal: cal, locale: locale)
        var m = Mismatches()

        for row in try F.lists(fixture["headings"]) {
            let now = JSCoreFixture.date(ms: try F.int(row[1]))
            m.checkWords(journal.dayHeading(row[0].stringValue, now: now), try F.string(row[2]), "\(name): dayHeading(\(X.text(row[0])), \(row[1]))",
                         zoneDataDiffers: otherZoneData)
        }
        for (index, row) in try F.rows(fixture["items"]).enumerated() {
            let entry = try X.entry(try #require(row["e"]))
            m.checkJSON(Self.json(journal.journalItem(entry, day: row["day"]?.stringValue ?? "")), try Self.item(row["r"]), "\(name): journalItem \(index)",
                        zoneDataDiffers: otherZoneData)
        }
        for (index, row) in try F.rows(fixture["pages"]).enumerated() {
            let entries = try X.entries(row["e"])
            let page = journal.journalDays(entries, now: JSCoreFixture.date(ms: try F.int(row["now"])), limit: row["limit"]?.intValue)
            try Self.check(&m, "\(name) page \(index)", page, entries, try F.object(row["r"]), otherZoneData: otherZoneData)
        }
        m.report("journal.js in \(name)")
        X.note("the days fixture \(name)", m)
        #expect(m.checked > 500, "the days fixture \(name) has lost rows (\(m.checked) checked)")
    }

    /// The bench's own lists in London, and the preview harness's journal
    /// variant in UTC, whole and five to a page.
    @Test(arguments: [("london", "models-fixture"), ("utc", "preview-utc-2026-10-18T2020")])
    func aWholeAccountsJournals(name: String, source: String) throws {
        let fixture = try X.load("js-journal-days-\(name)")
        let (cal, locale, otherZoneData) = try X.setting(fixture)
        let journal = Journal(cal: cal, locale: locale)
        let answers = try F.object(fixture["account"])
        let now = JSCoreFixture.date(ms: try F.int(answers["now"]))

        var file = try X.other(source)
        if name == "utc" { file = try F.object(try F.object(try F.object(file["variants"])["journal"])["snapshot"]) }
        let account = try X.account(file["trackers"], file["entriesByTracker"])
        let lists = account.trackers.filter { $0.substrate == .list }
        let byURI = try F.object(answers["trackers"])
        #expect(byURI.count == lists.count, "\(name): the fixture and the account hold different lists")
        #expect(lists.count == 2)

        var m = Mismatches()
        for tracker in lists {
            let want = try F.object(byURI[tracker.uri])
            let entries = account.entries[tracker.uri] ?? []
            let all = journal.journalDays(entries, now: now)
            try Self.check(&m, "\(tracker.tracker.name)", all, entries, try F.object(want["all"]), otherZoneData: otherZoneData)
            try Self.check(&m, "\(tracker.tracker.name), five to a page", journal.journalDays(entries, now: now, limit: 5), entries,
                           try F.object(want["paged"]), otherZoneData: otherZoneData)
            for (item, wanted) in zip(all.days.flatMap(\.items), try F.list(want["items"])) {
                var got = Self.json(item).objectValue ?? [:]
                var js = try Self.item(wanted).objectValue ?? [:]
                // The name holds the day's heading: compared as date words are.
                m.checkWords(item.name, try F.string(js["name"]), "\(tracker.tracker.name): the name of \(item.id)", zoneDataDiffers: otherZoneData)
                got["name"] = nil
                js["name"] = nil
                m.checkJSON(.object(got), .object(js), "\(tracker.tracker.name): the item \(item.id)", zoneDataDiffers: otherZoneData)
            }
        }
        m.report("journal.js over the \(name) account")
        #expect(m.checked > 50, "the \(name) account has lost rows (\(m.checked) checked)")
    }
}
