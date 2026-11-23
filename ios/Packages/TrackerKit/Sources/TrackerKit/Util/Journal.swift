import Foundation

// utils/journal.js (04 §1.18, §2.20): the models behind a list tracker's
// journal on its page and the composer in the log sheet.
//
// A list entry is an entry record with a TID record key (many a day),
// `value: 1`, its words in `note`, an optional `title`, an optional
// `choice` (a "pick a word" list) and up to four `images`.
//
// How a record is read. What is printed (`title`, `note`, `choice`, a
// photo's `alt`) is the text JS would print for a truthy value. Narrower
// than the JS, on purpose, and met in no record this app writes:
// - an entry's `date` is a string: an entry whose `date` is anything else
//   has no day and is left out of the journal (the JS keeps a truthy one
//   as a day of its own, headed `Invalid Date` unless its text is a day);
// - a day key is exactly `YYYY-MM-DD` (`JSCalendar.parseLocal(day:)`, 01
//   §3.6);
// - `createdAt` is a string where the time of day is read from it (the JS
//   hands any other value to `new Date`, so a number is a moment there).

/// One entry as the journal shows it.
public struct JournalItem: Sendable, Hashable, Identifiable {
    /// The record key, or the date and the time written for an entry
    /// without one.
    public var id: String
    /// nil for an entry with an empty record key.
    public var rkey: String?
    /// The entry's day, `""` for none.
    public var date: String
    /// The local time it was written, `HH:MM`, or `""`.
    public var time: String
    /// Trimmed.
    public var title: String
    /// The entry's `note`, as written.
    public var text: String
    public var choice: String
    /// The images that have a blob.
    public var photos: [EntryImage]
    public var entry: EntryRef
    /// Which entry a control is about, for menu and button names
    /// (`entryName`).
    public var name: String

    public init(id: String, rkey: String?, date: String, time: String, title: String, text: String, choice: String,
                photos: [EntryImage], entry: EntryRef, name: String) {
        self.id = id
        self.rkey = rkey
        self.date = date
        self.time = time
        self.title = title
        self.text = text
        self.choice = choice
        self.photos = photos
        self.entry = entry
        self.name = name
    }
}

/// One day of the journal.
public struct JournalDay: Sendable, Hashable {
    public var date: String
    /// `Today`, `Yesterday`, or the weekday and the date.
    public var heading: String
    /// Newest first.
    public var items: [JournalItem]

    public init(date: String, heading: String, items: [JournalItem]) {
        self.date = date
        self.heading = heading
        self.items = items
    }
}

/// The journal: its days, newest first, and how much of it they show.
public struct JournalPage: Sendable, Hashable {
    public var days: [JournalDay]
    /// The entries in `days`.
    public var shown: Int
    /// The entries there are.
    public var total: Int
    /// Whether there are older entries to show.
    public var more: Bool

    public init(days: [JournalDay], shown: Int, total: Int, more: Bool) {
        self.days = days
        self.shown = shown
        self.total = total
        self.more = more
    }
}

/// utils/journal.js in one time zone and locale.
public struct Journal: Sendable {
    public let cal: JSCalendar
    /// The words of a day's heading, in the same zone as `cal`.
    public let words: DateWords
    public let dates: Dates

    public init(cal: JSCalendar, locale: Locale) {
        self.cal = cal
        let dates = Dates(cal: cal, locale: locale)
        self.dates = dates
        self.words = dates.words
    }

    /// `JOURNAL_LIMITS`: what the entry lexicon lets an entry hold. `title`,
    /// `text` and `alt` are graphemes; `photos` is how many images.
    public static let limits = (title: 200, text: 3000, alt: 1000, choice: 100, photos: 4)
    /// `JOURNAL_PAGE`: how many entries the journal shows before "Show
    /// older entries".
    public static let page = 25
    /// `SPACE_PHOTOS`: said in place of Add photos for a tracker in a
    /// space. Photos go to the public repo's blob store and are shown
    /// through a public URL (the leak rule).
    public static let spacePhotos = "Photos can\u{2019}t go in a private space yet."

    // MARK: - The journal

    /// `newestEntries`: the entries that have a day, newest first: by day,
    /// then by when they were written, then by record key (TIDs sort by
    /// time).
    public static func newestEntries(_ e: [EntryRef]) -> [EntryRef] {
        e.filter { !($0.entry.date ?? "").isEmpty }.stableSorted { a, b in
            let byDay = jsLocaleCompare(b.entry.date ?? "", a.entry.date ?? "")
            if byDay != 0 { return byDay < 0 }
            let byTime = jsLocaleCompare(written(b), written(a))
            if byTime != 0 { return byTime < 0 }
            return jsLocaleCompare(b.rkey, a.rkey) < 0
        }
    }

    /// JS `String(e.value.createdAt || '')`.
    private static func written(_ entry: EntryRef) -> String {
        jsTruthyText(entry.value["createdAt"]) ?? ""
    }

    /// `dayHeading`: `Today`, `Yesterday`, else the weekday and the date in
    /// the locale's words (`Thursday 15 October`), with the year when it is
    /// not `now`'s. `""` for no day, and `Invalid Date` for text that is no
    /// day, as in the JS.
    public func dayHeading(_ date: String?, now: Date) -> String {
        guard let date, !date.isEmpty else { return "" }
        if JSText.utf8Equal(date, cal.dayKey(now)) { return "Today" }
        let today = cal.parts(of: now)
        // new Date(y, m, d - 1): yesterday, across a month's or a year's end too.
        if JSText.utf8Equal(date, cal.dayKey(cal.make(today.year, today.month0, today.day - 1))) { return "Yesterday" }
        guard let day = cal.parseLocal(day: date) else { return JSFormat.invalidDate }
        return words.string(day, cal.parts(of: day).year == today.year ? .weekdayDayMonth : .weekdayDayMonthYear)
    }

    /// `photosOf`: the photos an entry carries, as stored: the items of
    /// `images` that have a blob.
    public static func photosOf(_ e: EntryRef) -> [EntryImage] {
        (e.value["images"]?.arrayValue ?? []).compactMap { item in
            guard let image = item.objectValue, jsTruthy(image["image"]) else { return nil }
            return EntryImage(raw: image)
        }
    }

    /// `entryName`: which entry a control is about. With a day (a
    /// `dayHeading`): its title, else its word, else "the entry", then the
    /// day and the time: `“Bean rows” from Tuesday 13 October, 20:47`, `the
    /// entry from today, 07:50`. Without a day: the title, else `the entry
    /// at 20:43`, else `the entry`.
    public static func entryName(title: String = "", choice: String = "", time: String = "", day: String = "") -> String {
        let title = JSText.trim(title)
        let choice = JSText.trim(choice)
        if day.isEmpty {
            if !title.isEmpty { return "\u{201C}\(title)\u{201D}" }
            return time.isEmpty ? "the entry" : "the entry at \(time)"
        }
        let when = day == "Today" || day == "Yesterday" ? JSText.lowercased(day) : day
        let what = !title.isEmpty ? "\u{201C}\(title)\u{201D}" : !choice.isEmpty ? "\u{201C}\(choice)\u{201D}" : "the entry"
        return "\(what) from \([when, time].filter { !$0.isEmpty }.joined(separator: ", "))"
    }

    /// `journalItem`: one entry as the journal shows it. Pass the day's
    /// heading as `day`, so that two entries written at one time on two
    /// days have two names.
    public func journalItem(_ e: EntryRef, day: String = "") -> JournalItem {
        let v = e.value
        let time = dates.hhmm(v["createdAt"]?.stringValue)
        let title = JSText.trim(jsTruthyText(v["title"]) ?? "")
        let choice = jsTruthyText(v["choice"]) ?? ""
        return JournalItem(
            // entry.rkey || `${v.date}-${v.createdAt || ''}`
            id: e.rkey.isEmpty ? "\(jsString(v["date"]))-\(jsTruthyText(v["createdAt"]) ?? "")" : e.rkey,
            rkey: e.rkey.isEmpty ? nil : e.rkey,
            date: v["date"]?.stringValue ?? "",
            time: time, title: title, text: jsTruthyText(v["note"]) ?? "", choice: choice,
            photos: Self.photosOf(e), entry: e,
            name: Self.entryName(title: title, choice: choice, time: time, day: day))
    }

    /// `journalDays`: the journal, newest first and grouped by day: the
    /// first `limit` entries, or all of them for nil. A limit below 0
    /// shows none.
    public func journalDays(_ e: [EntryRef], now: Date, limit: Int? = nil) -> JournalPage {
        let all = Self.newestEntries(e)
        let take = limit.map { Array(all.prefix(max(0, $0))) } ?? all
        var days: [JournalDay] = []
        // By code unit, as a JS Map's keys are.
        var places = JSStringMap<Int>()
        for entry in take {
            let date = entry.entry.date ?? ""
            let place: Int
            if let known = places[date] {
                place = known
            } else {
                place = days.count
                places.set(date, place)
                days.append(JournalDay(date: date, heading: dayHeading(date, now: now), items: []))
            }
            days[place].items.append(journalItem(entry, day: days[place].heading))
        }
        return JournalPage(days: days, shown: take.count, total: all.count, more: all.count > take.count)
    }

    // MARK: - Photos

    /// `photoLabel`: a photo's place in its entry, `Photo 2 of 3`, or
    /// `Photo` when it is the only one. `index` counts from 0.
    public static func photoLabel(_ index: Int, _ count: Int) -> String {
        count > 1 ? "Photo \(index == .max ? index : index + 1) of \(count)" : "Photo"
    }

    /// `photoName`: a photo's accessible name: its alt text, else where it
    /// sits.
    public static func photoName(_ img: EntryImage?, _ index: Int, _ count: Int) -> String {
        let alt = JSText.trim(jsTruthyText(img?.raw["alt"]) ?? "")
        return alt.isEmpty ? "\(photoLabel(index, count)), no description" : alt
    }

    /// `stepPhoto`: the photo the viewer moves to. `dir` below 0 goes back,
    /// anything else forward. It stops at either end and does not wrap.
    public static func stepPhoto(_ index: Int, _ count: Int, _ dir: Int) -> Int {
        guard count > 0 else { return 0 }
        let (next, overflow) = index.addingReportingOverflow(dir < 0 ? -1 : 1)
        return max(0, min(count - 1, overflow ? index : next))
    }

    /// `keptPhotos`: the photos an edit keeps: the entry's own without the
    /// ones removed (by their place in `photosOf`), in their order.
    public static func keptPhotos(_ e: EntryRef, removed: Set<Int> = []) -> [EntryImage] {
        photosOf(e).enumerated().filter { !removed.contains($0.offset) }.map(\.element)
    }

    /// `photoRoom`: how many new photos still fit beside `kept`, 0 to 4.
    public static func photoRoom(_ kept: [EntryImage]) -> Int {
        max(0, limits.photos - kept.count)
    }

    /// `imagesForEdit`: the `images` an edit writes: the kept ones, then
    /// the new uploads, four at most. nil when nothing was removed and
    /// nothing added: the store then leaves the record's photos alone. An
    /// empty list removes them all.
    public static func imagesForEdit(_ e: EntryRef, removed: Set<Int> = [], uploaded: [EntryImage] = []) -> [EntryImage]? {
        let kept = keptPhotos(e, removed: removed)
        if uploaded.isEmpty, kept.count == photosOf(e).count { return nil }
        return Array((kept + uploaded).prefix(limits.photos))
    }

    /// `deleteEntryWords`: the confirm before an entry with photos is
    /// deleted. Such a delete has no Undo: the PDS lets go of the photos
    /// with the record.
    public static func deleteEntryWords(title: String, photoCount: Int) -> (title: String, text: String) {
        let what = title.isEmpty ? "this entry" : "\u{201C}\(title)\u{201D}"
        let photos = photoCount == 1 ? "Its photo goes" : "Its \(photoCount) photos go"
        return ("Delete \(what)?", "\(photos) with it. This can\u{2019}t be undone.")
    }

    /// `deleteEntryWords` of a journal item.
    public static func deleteEntryWords(_ item: JournalItem) -> (title: String, text: String) {
        deleteEntryWords(title: item.title, photoCount: item.photos.count)
    }

    // MARK: - The composer

    /// `composerBlocker`: why the composer cannot save yet, or `""` when it
    /// can. A choice list (`kind` is `choice`) takes a pick or words; every
    /// other list takes words.
    public static func composerBlocker(kind: String, text: String = "", choice: String = "") -> String {
        let hasWords = !JSText.trim(text).isEmpty
        if kind == "choice" { return hasWords || !JSText.trim(choice).isEmpty ? "" : "Pick one, or write a note." }
        return hasWords ? "" : "Write something to save."
    }

    /// `choiceOptions`: the words of a "pick a word" list, trimmed, without
    /// blanks and repeats. An entry's own pick comes first when the list no
    /// longer has it.
    public static func choiceOptions(_ vocabulary: [String], current: String = "") -> [String] {
        let words = vocabulary.map(JSText.trim).filter { !$0.isEmpty }
        var out: [String] = []
        // `current` is compared as it is, untrimmed, and is not added to
        // the words seen, as in the JS.
        if !current.isEmpty, !words.contains(where: { JSText.utf8Equal($0, current) }) { out.append(current) }
        var seen = JSStringMap<Bool>()
        for word in words where seen[word] == nil {
            seen.set(word, true)
            out.append(word)
        }
        return out
    }

    /// `savedWords`: the toast after a save: `Added to Garden log`, or
    /// `Saved the entry` after an edit.
    public static func savedWords(_ name: String?, edit: Bool = false) -> String {
        if edit { return "Saved the entry" }
        return "Added to \(name.flatMap { $0.isEmpty ? nil : $0 } ?? "the journal")"
    }
}
