// Journals (`src/utils/journal.js`; docs/ios/port/04-utils-core.md §1.18,
// §2.20, §3.10, vectors §5.19): the models behind a list tracker's journal on
// its page and the composer in the log sheet.
//
// A list entry is a `…entry` record with a TID rkey (many a day), `value: 1`,
// its words in `note`, an optional `title`, an optional `choice` (a "pick a
// word" list) and up to four `images`. Values are read from the raw record as
// the JS reads them (`String(x || '')`), so a record another app wrote with a
// number for a title still prints.
//
// Text is told apart by code units, as JS strings are, and ordered through
// `jsLocaleCompare`, as `localeCompare` orders it.

import Foundation

/// One entry as the journal shows it. `name` says which entry a control is
/// about (`Journal.entryName`).
public struct JournalItem: Sendable, Hashable {
    public var id: String
    public var rkey: String?
    public var date: String
    /// The local wall clock it was written at, `"20:47"`; `""` for none.
    public var time: String
    public var title: String
    public var text: String
    public var choice: String
    public var photos: [EntryImage]
    public var entry: EntryRef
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

/// A day of the journal: its key, its heading and its entries, newest first.
public struct JournalDay: Sendable, Hashable {
    public var date: String
    public var heading: String
    public var items: [JournalItem]

    public init(date: String, heading: String, items: [JournalItem]) {
        self.date = date
        self.heading = heading
        self.items = items
    }
}

/// `journalDays`' page: the days, how many entries they hold, how many there
/// are, and whether older ones wait.
public struct JournalPage: Sendable, Hashable {
    public var days: [JournalDay]
    public var shown: Int
    public var total: Int
    public var more: Bool

    public init(days: [JournalDay], shown: Int, total: Int, more: Bool) {
        self.days = days
        self.shown = shown
        self.total = total
        self.more = more
    }
}

/// `journal.js` in one zone and one locale (`words`, for the day headings).
public struct Journal: Sendable {
    public let cal: JSCalendar
    public let words: DateWords
    public let dates: Dates

    /// `words` gives the headings their locale; every day is read and printed
    /// in `cal`'s zone.
    public init(cal: JSCalendar, words: DateWords) {
        self.cal = cal
        self.words = DateWords(locale: words.locale, cal: cal)
        self.dates = Dates(cal: cal, words: words)
    }

    /// `JOURNAL_LIMITS`: what a journal entry holds, by the entry lexicon
    /// (graphemes for the words, a count for the photos).
    public static let limits = (title: 200, text: 3000, alt: 1000, choice: 100, photos: 4)
    /// `JOURNAL_PAGE`: how many entries show before "Show older entries".
    public static let page = 25
    /// `SPACE_PHOTOS`: photos go up to the public repo's blob store and are
    /// shown through a public URL, so a tracker in a private space takes none
    /// yet; the composer says so in place of Add photos.
    public static let spacePhotos = "Photos can\u{2019}t go in a private space yet."

    // MARK: The journal

    /// `newestEntries(entries)`: the dated entries, newest first: by day,
    /// then by when they were written, then by rkey (TIDs sort by time).
    public static func newestEntries(_ e: [EntryRef]) -> [EntryRef] {
        // The keys once, as a comparison of strings costs more than reading them.
        let keyed = e.compactMap { entry -> (entry: EntryRef, date: String, at: String)? in
            guard let date = Analytics.truthyString(entry.value["date"]) else { return nil }
            return (entry, date, Analytics.truthyString(entry.value["createdAt"]) ?? "")
        }
        return keyed.stableSorted { a, b in
            var c = Analytics.keyOrder(b.date, a.date)
            if c == 0 { c = jsLocaleCompare(b.at, a.at) }
            if c == 0 { c = jsLocaleCompare(b.entry.rkey, a.entry.rkey) }
            return c < 0
        }.map(\.entry)
    }

    /// `dayHeading(date, now, locale)`: "Today", "Yesterday", else the
    /// weekday and date in the locale ("Thursday 15 October"), with the year
    /// when it isn't `now`'s. `""` for no day; "Invalid Date" for a key that
    /// isn't one, as the JS prints.
    public func dayHeading(_ date: String?, now: Date) -> String {
        guard let date, !date.isEmpty else { return "" }
        if JSText.utf8Equal(date, cal.dayKey(now)) { return "Today" }
        let today = cal.parts(of: now)
        if JSText.utf8Equal(date, cal.dayKey(cal.make(today.year, today.month0, today.day - 1))) { return "Yesterday" }
        guard let d = dates.parseDayKey(date) else { return "Invalid Date" }
        return words.string(d, cal.parts(of: d).year == today.year ? .weekdayDayMonth : .weekdayDayMonthYear)
    }

    /// `photosOf(entry)`: the photos an entry carries, as stored (only ones
    /// with a blob).
    public static func photosOf(_ e: EntryRef) -> [EntryImage] {
        (e.value["images"]?.arrayValue ?? []).compactMap { item in
            guard let raw = item.objectValue, jsTruthy(raw["image"]) else { return nil }
            return EntryImage(raw: raw)
        }
    }

    /// `entryName({ title, choice, time }, day)`: which entry a control is
    /// about: its title, else its word, else "the entry", then the day (a
    /// `dayHeading`) and the time: "“Bean rows” from Tuesday 13 October,
    /// 20:47", "the entry from today, 07:50". With no day it is the title,
    /// else "the entry at 20:43".
    public static func entryName(title: String, choice: String, time: String, day: String) -> String {
        let t = JSText.trim(title)
        let c = JSText.trim(choice)
        if day.isEmpty {
            if !t.isEmpty { return "\u{201C}\(t)\u{201D}" }
            return time.isEmpty ? "the entry" : "the entry at \(time)"
        }
        let d = day == "Today" ? "today" : day == "Yesterday" ? "yesterday" : day
        let what = !t.isEmpty ? "\u{201C}\(t)\u{201D}" : !c.isEmpty ? "\u{201C}\(c)\u{201D}" : "the entry"
        return "\(what) from \(time.isEmpty ? d : "\(d), \(time)")"
    }

    /// `journalItem(entry, { day })`: one entry as the journal shows it. Pass
    /// the day's heading as `day`, so two entries at one time on different
    /// days are named apart; `""` names it by its title or its time.
    public func journalItem(_ e: EntryRef, day: String) -> JournalItem {
        let v = e.value
        let createdAt = Analytics.truthyString(v["createdAt"])
        let time = dates.hhmm(createdAt)
        let title = JSText.trim(Analytics.truthyString(v["title"]) ?? "")
        let choice = Analytics.truthyString(v["choice"]) ?? ""
        let date = jsString(v["date"])
        return JournalItem(id: e.rkey.isEmpty ? "\(date)-\(createdAt ?? "")" : e.rkey,
                           rkey: e.rkey.isEmpty ? nil : e.rkey, date: date, time: time, title: title,
                           text: Analytics.truthyString(v["note"]) ?? "", choice: choice,
                           photos: Self.photosOf(e), entry: e,
                           name: Self.entryName(title: title, choice: choice, time: time, day: day))
    }

    /// `journalDays(entries, { now, limit })`: the first `limit` entries (nil:
    /// all of them), newest first, grouped by day.
    public func journalDays(_ e: [EntryRef], now: Date, limit: Int? = nil) -> JournalPage {
        let all = Self.newestEntries(e)
        let take = limit.map { all.prefix(max(0, $0)) } ?? all[...]
        var days: [JournalDay] = []
        var index: [CodeUnits: Int] = [:]
        for entry in take {
            let date = jsString(entry.value["date"])
            let key = CodeUnits(date)
            let i: Int
            if let found = index[key] {
                i = found
            } else {
                i = days.count
                index[key] = i
                days.append(JournalDay(date: date, heading: dayHeading(date, now: now), items: []))
            }
            days[i].items.append(journalItem(entry, day: days[i].heading))
        }
        return JournalPage(days: days, shown: take.count, total: all.count, more: all.count > take.count)
    }

    // MARK: The photo viewer

    /// `photoLabel(index, count)`: "Photo 2 of 3", a photo's place in its
    /// entry; "Photo" when it is the only one.
    public static func photoLabel(_ i: Int, _ n: Int) -> String {
        n > 1 ? "Photo \(i + 1) of \(n)" : "Photo"
    }

    /// `photoName(img, index, count)`: its alt text, else where it sits.
    public static func photoName(_ img: EntryImage, _ i: Int, _ n: Int) -> String {
        let alt = JSText.trim(Analytics.truthyString(img.raw["alt"]) ?? "")
        return alt.isEmpty ? "\(photoLabel(i, n)), no description" : alt
    }

    /// `stepPhoto(index, count, dir)`: the photo the viewer moves to, one back
    /// for a negative `dir` and one on for any other, held at the ends.
    public static func stepPhoto(_ i: Int, _ n: Int, _ dir: Int) -> Int {
        guard n > 0 else { return 0 }
        return max(0, min(n - 1, i + (dir < 0 ? -1 : 1)))
    }

    // MARK: The composer

    /// `keptPhotos(entry, removed)`: the entry's own photos less the ones
    /// removed (indices into `photosOf`), in their order.
    public static func keptPhotos(_ e: EntryRef, removed: Set<Int>) -> [EntryImage] {
        photosOf(e).enumerated().filter { !removed.contains($0.offset) }.map(\.element)
    }

    /// `photoRoom(kept)`: how many new photos still fit beside `kept`, 0 to 4.
    public static func photoRoom(_ kept: [EntryImage]) -> Int {
        max(0, limits.photos - kept.count)
    }

    /// `imagesForEdit(entry, removed, uploaded)`: the `images` an edit writes:
    /// the kept ones, then the new uploads, at most four. nil when they are
    /// unchanged, so the store leaves the record's photos alone; `[]` removes
    /// them all.
    public static func imagesForEdit(_ e: EntryRef, removed: Set<Int>, uploaded: [EntryImage]) -> [EntryImage]? {
        let kept = keptPhotos(e, removed: removed)
        if uploaded.isEmpty, kept.count == photosOf(e).count { return nil }
        return Array((kept + uploaded).prefix(limits.photos))
    }

    /// `composerBlocker(kind, { text, choice })`: why the composer can't save
    /// yet, or `""`: a pick-a-word list (`"choice"`) takes a pick or words,
    /// every other list takes words.
    public static func composerBlocker(kind: String, text: String, choice: String) -> String {
        let hasWords = !JSText.trim(text).isEmpty
        if kind == "choice" {
            return hasWords || !JSText.trim(choice).isEmpty ? "" : "Pick one, or write a note."
        }
        return hasWords ? "" : "Write something to save."
    }

    /// `choiceOptions(vocabulary, current)`: a pick-a-word list's words,
    /// trimmed, blanks and repeats dropped, with an entry's own pick first
    /// when the list no longer has it.
    public static func choiceOptions(_ vocabulary: [String], current: String) -> [String] {
        let words = vocabulary.map(JSText.trim).filter { !$0.isEmpty }
        var seen: Set<[UInt8]> = []
        var out: [String] = []
        if !current.isEmpty, !words.contains(where: { JSText.utf8Equal($0, current) }) { out.append(current) }
        for word in words where seen.insert(Array(word.utf8)).inserted { out.append(word) }
        return out
    }

    // MARK: Words

    /// `deleteEntryWords(item)`: the confirm before deleting an entry with
    /// photos. Such a delete has no Undo: the PDS lets go of the photos with
    /// the record, and a re-put of the old one would be refused.
    public static func deleteEntryWords(title: String, photoCount: Int) -> (title: String, text: String) {
        let what = title.isEmpty ? "this entry" : "\u{201C}\(title)\u{201D}"
        let photos = photoCount == 1 ? "Its photo goes" : "Its \(photoCount) photos go"
        return ("Delete \(what)?", "\(photos) with it. This can\u{2019}t be undone.")
    }

    /// `savedWords(name, { edit })`: the toast after a save.
    public static func savedWords(_ name: String?, edit: Bool = false) -> String {
        if edit { return "Saved the entry" }
        return "Added to \((name ?? "").isEmpty ? "the journal" : name!)"
    }
}
