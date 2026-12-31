// The photos going on an entry (docs/ios/port/11-screens-home-checkin.md §8.3;
// `src/hooks/useJournalPhotos.js`, `useImageDrafts.js`,
// `src/screens/log/JournalBody.jsx#JournalPhotos`): what is kept, what is new
// and the line that says how many still fit.

import Foundation

/// A log's photos (11 §8.3; `src/hooks/useJournalPhotos.js`,
/// `useImageDrafts.js`): the ones the entry has, kept or not, and the new ones
/// with their words, never more than four in all. The app holds the pictures
/// by `Draft.id` and uploads them; keeping or removing an old one needs no
/// connection.
public struct EntryPhotos: Sendable, Hashable {
    public struct Draft: Sendable, Hashable, Identifiable {
        public let id: String
        /// For anyone who can't see it.
        public var alt = ""
    }

    public struct Kept: Sendable, Hashable, Identifiable {
        public let index: Int
        public let image: EntryImage
        public let removed: Bool
        /// "Photo 2 of 3", " · removed" once it is.
        public let name: String
        public let alt: String
        /// Its button: "Remove photo 2 of 3", or "Keep …" once it is removed.
        public let action: String
        public var id: Int { index }
    }

    /// Why an upload tried offline fails, for `LogSheetState.failed(_:)`.
    public static let offlineWords = "Images need a connection. Remove them or reconnect."

    public private(set) var drafts: [Draft] = []
    private var entry: EntryRef?
    private var removed: Set<Int> = []

    public init() {}

    /// The entry being edited; another one starts with its photos all kept.
    mutating func show(_ entry: EntryRef?) {
        if entry?.rkey != self.entry?.rkey { removed = [] }
        self.entry = entry
    }

    public var kept: [Kept] {
        let all = entry.map(Journal.photosOf) ?? []
        return all.enumerated().map { i, image in
            let gone = removed.contains(i), which = Journal.photoLabel(i, all.count)
            let alt = JSText.trim(Connections.text(image.raw["alt"]))
            return Kept(index: i, image: image, removed: gone, name: gone ? "\(which) · removed" : which,
                        alt: alt.isEmpty ? "No description" : alt,
                        action: "\(gone ? "Keep" : "Remove") \(which.prefix(1).lowercased())\(which.dropFirst())")
        }
    }

    private var keptCount: Int { entry.map { Journal.keptPhotos($0, removed: removed).count } ?? 0 }
    public var total: Int { keptCount + drafts.count }
    public var isFull: Bool { total >= Journal.limits.photos }
    public var addLabel: String { total > 0 ? "Add another photo" : "Add photos" }

    /// Takes the pictures that fit; `tooMany` when some didn't.
    public mutating func add(_ ids: [String]) -> (taken: [String], tooMany: Bool) {
        let room = max(0, Journal.limits.photos - total)
        let taken = Array(ids.prefix(room))
        drafts += taken.map { Draft(id: $0) }
        return (taken, ids.count > room)
    }

    public mutating func describe(_ id: String, _ alt: String) {
        guard let i = drafts.firstIndex(where: { $0.id == id }) else { return }
        drafts[i].alt = alt
    }

    public mutating func remove(_ id: String) { drafts.removeAll { $0.id == id } }
    public mutating func clear() { drafts = [] }
    public mutating func removeKept(_ index: Int) { removed.insert(index) }

    /// Waits while four are going on the entry already.
    public mutating func keep(_ index: Int) {
        if !isFull { removed.remove(index) }
    }

    /// The `images` an edit writes; nil leaves them alone.
    public func images(for uploaded: [EntryImage]) -> [EntryImage]? {
        entry.flatMap { Journal.imagesForEdit($0, removed: removed, uploaded: uploaded) }
    }

    /// A journal's line under its photos.
    func line(locked: Bool, online: Bool) -> String {
        let most = Journal.limits.photos
        if locked { return Journal.spacePhotos }
        if !online { return "New photos need a connection. You can save without them." }
        if total > most { return "\(total) of \(most). Remove one to save." }
        if total == most { return "\(total) of \(most). That is the most an entry holds." }
        if total > 0 { return "\(total) of \(most). Room for \(most - total) more." }
        return "Up to \(most), each with a few words for anyone who can’t see it."
    }
}
