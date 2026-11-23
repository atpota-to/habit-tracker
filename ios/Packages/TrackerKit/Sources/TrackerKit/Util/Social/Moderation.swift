// utils/moderation.js (06 §2.11, §3.9): the words and the subject of a
// report, the one way moderation names a person, and the line beside a
// Block. The report sheet and every place that offers Report read these.
//
// A report is private: it goes to the app's moderators through the BFF and
// is never a record (docs/MODERATION.md). Nothing here sends one;
// `reportSubject` is what `ReportService.submitReport` is handed.
//
// The JS compares strings by code unit (`===`, `startsWith`), so every
// comparison here is on bytes. Swift's `==` calls "é" and "e" with a
// combining accent one string, and the Kelvin sign a "K", so two DIDs that
// differ only that way would read as the viewer's own; and `hasPrefix` goes
// by character, so an accent typed after "at://" would hide it.

/// REPORT_TYPES: what can be reported, in the JS's order.
public enum ReportType: String, CaseIterable, Sendable, Codable {
    case account, tracker, entry, comment, challenge

    /// `REPORT_TYPES.includes(raw)`: the type a string names, spelled exactly.
    static func named(_ raw: String?) -> ReportType? {
        guard let raw else { return nil }
        return allCases.first { JSText.utf8Equal($0.rawValue, raw) }
    }
}

/// What a report is about, as `openReport` is handed it: the thing, whose it
/// is, and the words that name both.
///
/// `type` is a `ReportType`'s raw value; any other string is a target
/// nothing can report. `did` is the account reported, or whose the thing
/// is. `uri` and `collection` are the record's (every type but account).
/// `label` is the thing in words: a tracker's or a challenge's name, an
/// entry's reading ("Run 8.4 km"), a reply's text. `trackerName` is the
/// older name for a tracker's `label`. `noun` is `note` for a note on a
/// challenge, which is a comment the UI calls a note.
public struct ReportTarget: Sendable, Hashable, Codable {
    public var type: String
    public var did: String?
    public var uri: String?
    public var collection: String?
    public var handle: String?
    public var name: String?
    public var label: String?
    public var trackerName: String?
    public var noun: String?

    public init(type: String, did: String? = nil, uri: String? = nil, collection: String? = nil, handle: String? = nil,
                name: String? = nil, label: String? = nil, trackerName: String? = nil, noun: String? = nil) {
        self.type = type
        self.did = did
        self.uri = uri
        self.collection = collection
        self.handle = handle
        self.name = name
        self.label = label
        self.trackerName = trackerName
        self.noun = noun
    }

    public init(type: ReportType, did: String? = nil, uri: String? = nil, collection: String? = nil, handle: String? = nil,
                name: String? = nil, label: String? = nil, trackerName: String? = nil, noun: String? = nil) {
        self.init(type: type.rawValue, did: did, uri: uri, collection: collection, handle: handle, name: name,
                  label: label, trackerName: trackerName, noun: noun)
    }
}

/// A person as the words need them (00 §3.16): a handle and a display name,
/// with the DID and the avatar address the screens carry beside them.
public struct PersonRef: Sendable, Hashable, Codable {
    public var did: String?
    public var handle: String?
    public var name: String?
    public var avatar: String?

    public init(did: String? = nil, handle: String? = nil, name: String? = nil, avatar: String? = nil) {
        self.did = did
        self.handle = handle
        self.name = name
        self.avatar = avatar
    }
}

/// The subject `ReportService.submitReport` sends: an account by its DID
/// (`uri` and `collection` nil), or a record by its URI, with whose it is
/// and its collection (nil when the target named none).
public struct ReportSubject: Sendable, Hashable, Codable {
    public var type: ReportType
    public var did: String
    public var uri: String?
    public var collection: String?

    public init(type: ReportType, did: String, uri: String? = nil, collection: String? = nil) {
        self.type = type
        self.did = did
        self.uri = uri
        self.collection = collection
    }
}

/// What a send that failed means, for the sheet's words.
public enum ReportFailure: String, CaseIterable, Sendable {
    /// No connection.
    case offline
    /// Nowhere to keep reports yet.
    case unavailable
    /// The session lapsed.
    case signedOut = "signed-out"
    /// Too many reports in a short time.
    case rateLimited = "rate-limited"
    /// Anything else: try again.
    case error

    /// FAILURE_WORDS: the line each failure shows (ink with the alert icon, never red).
    public var words: String {
        switch self {
        case .offline: "Reporting needs a connection. Send it once you’re back online."
        case .unavailable: "Reporting isn’t available in this app yet, so it can’t be sent."
        case .signedOut: "Your sign-in has lapsed. Sign in again, then send it: what you chose here is kept."
        case .rateLimited: "You’ve sent a lot of reports in a short time. Try again in a while."
        case .error: "Couldn’t send the report. Try again."
        }
    }
}

public enum Moderation {
    // MARK: Naming a person

    /// whoWords: "@miraokafor.bsky.social", else their name, else "this
    /// account" (never a made-up name).
    public static func whoWords(_ p: PersonRef?) -> String {
        let handle = bareHandle(p?.handle)
        if !handle.isEmpty { return "@" + handle }
        let name = clean(p?.name)
        return name.isEmpty ? "this account" : name
    }

    /// personWords: the one way moderation names a person (menus, the block
    /// confirm and its toast, the report sheet's title and its Block offer):
    /// their name, else "@handle", else "this account". A name that starts
    /// with "@" or is the placeholder "Someone" is no name.
    public static func personWords(_ p: PersonRef?) -> String {
        personWords(name: p?.name, handle: p?.handle)
    }

    /// blockWords: the line beside every Block, where the decision is made.
    /// What a block does, that they aren't told, and that a block is a
    /// public record. "You'll stop following them" only when you do.
    public static func blockWords(following: Bool = false) -> String {
        let seen = following
            ? "You won’t see each other’s check-ins, likes or replies here, and you’ll stop following them."
            : "You won’t see each other’s check-ins, likes or replies here."
        return seen + " They aren’t told, but blocks are public records, as on Bluesky."
    }

    /// ownerWords: whose the thing is. Their name, else "@handle", else ""
    /// (the detail line leaves it out).
    public static func ownerWords(_ t: ReportTarget?) -> String {
        let name = clean(t?.name)
        if !name.isEmpty { return name }
        let handle = bareHandle(t?.handle)
        return handle.isEmpty ? "" : "@" + handle
    }

    // MARK: A reply in a line

    /// snippet: a reply's or a note's text on one line, cut on a word to at
    /// most `max` UTF-16 units, with an ellipsis.
    ///
    /// The cut keeps `max - 1` units. It steps back to the last space when
    /// that space is past the half of `max`, then drops trailing spaces and
    /// `,.;:!?-`. It is worked in UTF-16 units, as the JS works it, so a
    /// cut inside a surrogate pair behaves the same: the JS keeps the first
    /// half of the pair, which stands between the text and the ellipsis and
    /// stops the trailing drop. A Swift `String` cannot hold that half, so
    /// it alone is left out (06 §2.0.1).
    public static func snippet(_ text: String?, max: Int = 60) -> String {
        let t = clean(text)
        let units = Array(t.utf16)
        if units.count <= max { return t }
        // `max - 1`: an Int cannot go below its smallest, and slice(0, n) reads both as "nothing".
        let cut = sliced(units, to: max == .min ? max : max - 1)
        let at = cut.lastIndex(of: 0x20) ?? -1
        var kept = Double(at) > Double(max) * 0.5 ? sliced(cut, to: at) : cut
        // .replace(/[\s,.;:!?-]+$/, '')
        while let last = kept.last, isTail(last) { kept.removeLast() }
        if let last = kept.last, UTF16.isLeadSurrogate(last) { kept.removeLast() }
        return String(decoding: kept, as: UTF16.self) + "…"
    }

    // MARK: Reports

    /// canReportTarget: may this viewer report it? A known type, a DID, an
    /// at-uri for anything but an account, and never the viewer's own
    /// (account or content). With no viewer the last test is skipped, so a
    /// signed-out caller still gets a decision.
    public static func canReportTarget(_ t: ReportTarget?, viewerDid: String?) -> Bool {
        guard let t, let type = ReportType.named(t.type) else { return false }
        guard let did = t.did, !did.isEmpty else { return false }
        if let viewerDid, !viewerDid.isEmpty, JSText.utf8Equal(did, viewerDid) { return false }
        if type != .account {
            guard let uri = t.uri, uri.utf8.starts(with: "at://".utf8) else { return false }
        }
        return true
    }

    /// reportSubject: what a report of this target sends, or nil when the
    /// target can't be reported (a type nobody knows, no DID, a record with
    /// no at-uri). It does not ask whose it is: `canReportTarget` does.
    public static func reportSubject(_ t: ReportTarget?) -> ReportSubject? {
        guard let t, canReportTarget(t, viewerDid: nil), let type = ReportType.named(t.type), let did = t.did else { return nil }
        if type == .account { return ReportSubject(type: .account, did: did) }
        let collection = t.collection.flatMap { $0.isEmpty ? nil : $0 }
        return ReportSubject(type: type, did: did, uri: t.uri, collection: collection)
    }

    /// reportTitle: the sheet's title, naming what is reported. "Report
    /// @mira.bsky.social", "Report “Morning run”", "Report this check-in",
    /// "Report this reply" (or "Report this note"), "Report this challenge".
    public static func reportTitle(_ t: ReportTarget?) -> String {
        guard let t, let type = ReportType.named(t.type) else { return "Report" }
        switch type {
        case .account:
            return "Report " + personWords(name: t.name, handle: t.handle)
        case .tracker:
            let name = label(of: t)
            return name.isEmpty ? "Report this tracker" : "Report “\(name)”"
        case .entry:
            return "Report this check-in"
        case .comment:
            return isNote(t) ? "Report this note" : "Report this reply"
        case .challenge:
            return "Report this challenge"
        }
    }

    /// reportDetail: the line under the title, saying exactly which one (""
    /// when the title already says it all). An account's handle where the
    /// title shows a name; whose a tracker is; an entry's reading and whose;
    /// a reply's words and whose; a challenge's name and who made it.
    public static func reportDetail(_ t: ReportTarget?) -> String {
        guard let t, let type = ReportType.named(t.type) else { return "" }
        let owner = ownerWords(t)
        switch type {
        case .account:
            // The title names them; the handle says which account, when the title doesn't.
            let handle = bareHandle(t.handle)
            if handle.isEmpty { return "" }
            let shown = "@" + handle
            return JSText.utf8Equal(personWords(name: t.name, handle: t.handle), shown) ? "" : shown
        case .tracker:
            return owner.isEmpty ? "" : "By " + owner
        case .entry:
            return joined(label(of: t), owner)
        case .comment:
            let said = snippet(t.label)
            return joined(said.isEmpty ? "" : "“\(said)”", owner)
        case .challenge:
            return joined(label(of: t), owner.isEmpty ? "" : "made by " + owner)
        }
    }

    /// reportFailure: what a send that failed means. `status` and `code` are
    /// what `submitReport` threw (the HTTP status, absent when the request
    /// never got an answer; the body's `code`). Offline is asked first.
    public static func reportFailure(status: Int?, code: String?, online: Bool = true) -> ReportFailure {
        if !online { return .offline }
        if let code, JSText.utf8Equal(code, "not_configured") || JSText.utf8Equal(code, "not-configured") { return .unavailable }
        if status == 401 { return .signedOut }
        if status == 429 { return .rateLimited }
        if let code, JSText.utf8Equal(code, "rate_limited") { return .rateLimited }
        return .error
    }

    /// reportDraftKey: where an unsent report's reason and note wait across
    /// a sign-in, one key per thing reported: `report-draft:<type>:<did>`
    /// for an account, else `report-draft:<type>:<uri, or the DID without
    /// one>`. "" without a type or a DID, which keeps nothing.
    public static func reportDraftKey(_ t: ReportTarget?) -> String {
        guard let t, !t.type.isEmpty, let did = t.did, !did.isEmpty else { return "" }
        let isAccount = JSText.utf8Equal(t.type, ReportType.account.rawValue)
        let thing = isAccount ? did : t.uri.flatMap { $0.isEmpty ? nil : $0 } ?? did
        return "report-draft:\(t.type):\(thing)"
    }

    // MARK: The JS's private helpers

    /// clean: `String(s ?? '').replace(/\s+/g, ' ').trim()`.
    static func clean(_ s: String?) -> String {
        JSText.trim(JSText.collapseWS(s ?? ""))
    }

    /// bareHandle: the handle cleaned, without one leading "@".
    static func bareHandle(_ h: String?) -> String {
        RichText.withoutLeading(UInt8(ascii: "@"), clean(h))
    }

    private static func personWords(name: String?, handle: String?) -> String {
        let name = clean(name)
        if !name.isEmpty, name.utf8.first != UInt8(ascii: "@"), !JSText.utf8Equal(name, "Someone") { return name }
        let handle = bareHandle(handle)
        return handle.isEmpty ? "this account" : "@" + handle
    }

    /// labelOf: the thing in words. Its `label`, else a tracker's `trackerName`.
    private static func label(of t: ReportTarget) -> String {
        if let label = t.label, !label.isEmpty { return clean(label) }
        return JSText.utf8Equal(t.type, ReportType.tracker.rawValue) ? clean(t.trackerName) : ""
    }

    private static func isNote(_ t: ReportTarget) -> Bool {
        t.noun.map { JSText.utf8Equal($0, "note") } ?? false
    }

    /// `[a, b].filter(Boolean).join(' · ')`.
    private static func joined(_ a: String, _ b: String) -> String {
        [a, b].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// JS `units.slice(0, end)`: a negative `end` counts back from the end.
    private static func sliced(_ units: [UInt16], to end: Int) -> [UInt16] {
        Array(units.prefix(end < 0 ? Swift.max(units.count + end, 0) : end))
    }

    /// Whether a UTF-16 unit is in `[\s,.;:!?-]`. Half a surrogate pair is not.
    private static func isTail(_ unit: UInt16) -> Bool {
        guard let scalar = Unicode.Scalar(unit) else { return false }
        switch scalar {
        case ",", ".", ";", ":", "!", "?", "-": return true
        default: return JSText.isWhitespace(scalar)
        }
    }
}
