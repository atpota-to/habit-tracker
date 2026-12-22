// Where it counts from: the list of collections in your repo and the name you
// can type instead (docs/ios/port/12-screens-trackers.md §10.9, §13.1;
// `src/screens/tracker/settings/ConnectionFields.jsx#SourcePicker`). Its words
// are `ConnectionWords`, its choices `ConnectionForm.sourceChoices`. A choice
// here is always a tap, so choosing one always folds the list to it.

import Foundation

public struct SourcePickerState: Sendable, Hashable {
    /// `SHORT_LIST`: how many are shown before Show all and the search field.
    public static let shortList = 6

    public enum Choice: Sendable, Hashable {
        case source(String)
        /// Type a collection name.
        case typed
    }

    public var query = ""
    public private(set) var showsAll = false
    public private(set) var isTyping = false
    private var hasLeftField = false
    private var isOpen: Bool

    /// `collection` is the draft's as the form opens: with one it opens folded.
    public init(collection: String?) { isOpen = JSText.trim(collection ?? "").isEmpty }

    /// The list as drawn.
    public struct Shown: Sendable, Hashable {
        /// Folded, the chosen one alone.
        public var cards: [SourceChoice] = []
        public var chosen: Choice?
        public var offersSearch = false
        /// Reading what's in your account, over the cards.
        public var isLoading = false
        /// Nothing listed, and why; `retries` says so as an error, with Try again.
        public var note: String?
        public var retries = false
        /// A search that found nothing.
        public var noMatch: String?
        /// "Show all 9".
        public var more: String?
        /// Folded: Choose another opens the list again.
        public var isFolded = false
        /// Type a collection name is offered, and open when `chosen` is it.
        public var offersTyped = false
        /// Nothing chosen and a save or Next tried: the group says so, and
        /// every card is marked.
        public var isMissing = false
        /// The typed name's problem; its hint stands in when nil.
        public var typedError: String?
    }

    public func shown(_ repo: ConnectionFormState.Repo, collection stored: String?, tried: Bool) -> Shown {
        let collection = JSText.trim(stored ?? "")
        // The chosen one is a card whether or not the repo lists it (yet), so
        // it doesn't turn into a typed name while the list loads.
        let known = isTyping || collection.isEmpty ? repo.collections : repo.collections + [collection]
        let all = ConnectionForm.sourceChoices(known)
        let mine = all.first { $0.value == collection }
        let typedMode = isTyping || (!collection.isEmpty && mine == nil)
        var out = Shown()
        out.isFolded = !isOpen && !collection.isEmpty
        let found = out.isFolded ? [] : ConnectionForm.sourceChoices(known, query: query)
        out.cards = !query.isEmpty || showsAll ? found : Array(found.prefix(Self.shortList))
        if query.isEmpty, let mine, !out.cards.contains(mine) { out.cards.insert(mine, at: 0) }
        out.chosen = typedMode ? .typed : mine.map { .source($0.value) }
        out.offersSearch = !out.isFolded && all.count > Self.shortList
        out.isLoading = repo.status == .loading
        if all.isEmpty {
            switch repo.status {
            case .loading: break
            case .offline: out.note = ConnectionWords.sourcesOffline
            case .failed:
                out.note = ConnectionWords.sourcesFailed
                out.retries = true
            case .ready: out.note = ConnectionWords.noSources
            }
        }
        if !query.isEmpty, found.isEmpty { out.noMatch = ConnectionWords.noSourceMatch }
        if query.isEmpty, !showsAll, found.count > out.cards.count { out.more = "Show all \(found.count)" }
        out.offersTyped = !out.isFolded || typedMode
        out.isMissing = tried && collection.isEmpty && !typedMode
        if typedMode {
            let why = ConnectionForm.typedError(collection)
            out.typedError = !why.isEmpty ? why : (tried || hasLeftField) && collection.isEmpty ? ConnectionWords.typeTheName : nil
        }
        return out
    }

    /// The collection to put in the draft; nil for Type a collection name,
    /// whose field starts on the one already there.
    public mutating func pick(_ choice: Choice) -> String? {
        guard case .source(let collection) = choice else {
            isTyping = true
            return nil
        }
        isTyping = false
        isOpen = false
        query = ""
        return collection
    }

    /// What the typed field puts in the draft.
    public func typed(_ text: String) -> String { JSText.trim(text) }

    /// The typed field was left, so an empty one says so.
    public mutating func leftField() { hasLeftField = true }

    /// Focus goes to the first one it reveals, the card at the count shown
    /// before.
    public mutating func showAll() { showsAll = true }

    /// Focus stays on the chosen one.
    public mutating func chooseAnother() { isOpen = true }
}
