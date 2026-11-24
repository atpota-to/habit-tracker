// A journal entry's photos up close (12 §8.2, §13): the state behind
// `PhotoViewerSheet`. It is `journal/Journal.jsx`'s `viewer` (which entry,
// which photo) and `journal/PhotoViewer.jsx`'s `said` (the polite line a
// step announces), with every word the sheet shows, so the view composes
// none.
//
// The app's `JournalViewModel` holds one: `open` from a photo's button,
// `close` when the sheet goes, `item(in:)` for the entry it shows (the sheet
// is up while there is one), and `sync(open:)` whenever that changes. The
// buttons call `previous`/`next`, the arrow keys and the photo's adjustable
// action call `step`, and paging by swipe calls `show`. Each is handed the
// shown entry's photos, `[]` while none is shown.
//
// The photo shown is the one at `index`, or the last one when `index` is
// past the end (an edit elsewhere took photos away); the title and the ends
// read `index` as it is, as the JS does.

public struct PhotoViewerState: Sendable, Hashable {
    /// Which entry's photos are up, and which photo (Journal.jsx's `viewer`).
    public struct Viewer: Sendable, Hashable {
        /// The entry's record key (a journal item's, nil for one with none).
        public var rkey: String?
        /// Which of its photos, counting from 0.
        public var index: Int

        public init(rkey: String?, index: Int) {
            self.rkey = rkey
            self.index = index
        }
    }

    /// `Loading the photo…`: what stands in for a photo until it loads.
    public static let loadingWords = "Loading the photo\u{2026}"
    /// `This photo can’t be shown right now.`: a photo that did not load.
    public static let failedWords = "This photo can\u{2019}t be shown right now."

    /// nil while the viewer is closed.
    public private(set) var viewer: Viewer?
    /// The polite line (`said`): set by a step, and gone once the sheet is.
    public private(set) var said = ""

    public init() {}

    /// The photo the viewer is on: `viewer?.index || 0`.
    public var index: Int {
        viewer?.index ?? 0
    }

    // MARK: - Opening and closing (Journal.jsx)

    /// A photo's button: the viewer on photo `index` of the entry.
    public mutating func open(rkey: String?, index: Int) {
        viewer = Viewer(rkey: rkey, index: index)
    }

    /// The sheet closed: the viewer goes, and its line with it.
    public mutating func close() {
        viewer = nil
        said = ""
    }

    /// The entry the viewer shows: the first of `items` with its record key,
    /// or nil when there is none (the viewer is closed, or the entry has
    /// gone). The sheet is up while this is an entry.
    public func item(in items: [JournalItem]) -> JournalItem? {
        guard let viewer else { return nil }
        return items.first { item in
            switch (item.rkey, viewer.rkey) {
            case (nil, nil): true
            case let (a?, b?): JSText.utf8Equal(a, b)
            default: false
            }
        }
    }

    /// The entry the viewer shows, on a page of the journal.
    public func item(in page: JournalPage) -> JournalItem? {
        item(in: page.days.flatMap(\.items))
    }

    /// The sheet's description, which entry: `{day heading}, {20:43}`, the
    /// heading of the entry's day on the page, then its time (either alone
    /// when the other is `""`); `""` when no entry is shown.
    public func description(in page: JournalPage) -> String {
        guard let item = item(in: page) else { return "" }
        let day = page.days.first { JSText.utf8Equal($0.date, item.date) }?.heading ?? ""
        return [day, item.time].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The effect on `open`: once the sheet is down (closed, or its entry
    /// gone), the line is too.
    public mutating func sync(open: Bool) {
        if !open { said = "" }
    }

    // MARK: - The sheet (PhotoViewer.jsx)

    /// The title: `Photo 2 of 3`, or `Photo` for an entry's only photo.
    public func title(count: Int) -> String {
        Journal.photoLabel(index, count)
    }

    /// The photo shown: the one at `index`, the last when `index` is past
    /// the end, nil when there are none.
    public func shown(_ photos: [EntryImage]) -> EntryImage? {
        guard !photos.isEmpty else { return nil }
        return photos[max(0, min(index, photos.count - 1))]
    }

    /// The first photo is shown (`Previous` is inert).
    public var atFirst: Bool {
        index <= 0
    }

    /// The last photo is shown (`Next` is inert).
    public func atLast(count: Int) -> Bool {
        index >= count - 1
    }

    /// The foot holds `Previous` and `Next`; with one photo (or none),
    /// `Close`.
    public static func showsSteps(count: Int) -> Bool {
        count > 1
    }

    /// `Previous`: one photo back, unless the first is shown.
    public mutating func previous(_ photos: [EntryImage]) {
        guard Self.showsSteps(count: photos.count), !atFirst else { return }
        move(-1, photos)
    }

    /// `Next`: one photo on, unless the last is shown.
    public mutating func next(_ photos: [EntryImage]) {
        guard Self.showsSteps(count: photos.count), !atLast(count: photos.count) else { return }
        move(1, photos)
    }

    /// ← (`dir` below 0) and →, and the photo's adjustable action: while the
    /// viewer is open on two photos or more, `stepPhoto` from `index`, which
    /// stops at either end. Unlike the buttons, from an `index` past the end
    /// either way lands on the last photo.
    public mutating func step(_ dir: Int, _ photos: [EntryImage]) {
        guard viewer != nil, photos.count >= 2 else { return }
        move(dir, photos)
    }

    /// Paging by swipe: the photo at `index`, with nothing announced (the
    /// page itself is what changed under the finger).
    public mutating func show(_ index: Int) {
        viewer?.index = index
    }

    /// The photo's accessibility label once it has loaded: its alt text, or
    /// `A photo with no description`.
    public static func pictureLabel(_ img: EntryImage?) -> String {
        alt(img) ?? "A photo with no description"
    }

    /// The stand-in's label while the photo loads or after it failed: its
    /// alt text, or `A photo`.
    public static func waitingLabel(_ img: EntryImage?) -> String {
        alt(img) ?? "A photo"
    }

    /// The caption under the photo (hidden from VoiceOver, which heard the
    /// alt text from the photo): the alt text, or `No description`.
    public static func caption(_ img: EntryImage?) -> String {
        alt(img) ?? "No description"
    }

    // MARK: - Inside

    /// The JS's `step(dir)`: to `stepPhoto(index, count, dir)`, and the line
    /// says which photo is now shown, `Photo 2 of 3: {alt}` (`no
    /// description`). Nothing when the photo is the same, or while the
    /// viewer is closed (the sheet's controls are gone with it).
    private mutating func move(_ dir: Int, _ photos: [EntryImage]) {
        guard viewer != nil else { return }
        let count = photos.count
        let to = Journal.stepPhoto(index, count, dir)
        if to == index { return }
        viewer?.index = to
        let words = photos.indices.contains(to) ? Self.alt(photos[to]) : nil
        said = "\(Journal.photoLabel(to, count)): \(words ?? "no description")"
    }

    /// `String(img?.alt || '').trim()`, nil when that is `""`.
    private static func alt(_ img: EntryImage?) -> String? {
        let alt = JSText.trim(jsTruthyText(img?.raw["alt"]) ?? "")
        return alt.isEmpty ? nil : alt
    }
}
