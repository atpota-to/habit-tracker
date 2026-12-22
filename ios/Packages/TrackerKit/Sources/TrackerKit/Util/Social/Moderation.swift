// The words and the subject of a report (docs/ios/port/06-utils-social.md
// §2.11, §3.9; `src/utils/moderation.js`): the one report sheet and every
// place that offers Report or Block read it. A report is never a record: it
// goes to the app's server, and nobody reports their own things.

import Foundation

/// What can be reported.
public enum ReportType: String, CaseIterable, Sendable, Codable { case account, tracker, entry, comment, challenge }

/// What Report was pressed on.
public struct ReportTarget: Sendable, Hashable, Codable {
    /// A `ReportType`; anything else can't be reported.
    public var type: String
    /// The account reported, or whose the thing is.
    public var did: String?
    /// The record's address (every type but an account).
    public var uri: String?
    /// Its NSID.
    public var collection: String?
    public var handle: String?
    public var name: String?
    /// The thing in words: a tracker's or a challenge's name, an entry's
    /// reading ("Run 8.4 km"), a reply's text.
    public var label: String?
    /// A tracker's name where `label` is missing.
    public var trackerName: String?
    /// "note" for a note on a challenge (a comment the app calls a note).
    public var noun: String?

    public init(type: String, did: String?, uri: String? = nil, collection: String? = nil, handle: String? = nil,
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
}

/// Someone, as a menu or a confirm names them.
public struct PersonRef: Sendable, Hashable {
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

/// What a report sends: the account, or the record and whose it is.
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

/// Why a report wasn't sent.
public enum ReportFailure: String, Sendable, CaseIterable {
    /// No connection.
    case offline
    /// The server has nowhere to keep reports yet.
    case unavailable
    /// The session lapsed.
    case signedOut = "signed-out"
    /// Too many reports in a short time.
    case rateLimited = "rate-limited"
    /// Anything else: try again.
    case error

    /// `FAILURE_WORDS`: what the sheet says.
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
    private static let thisAccount = "this account"

    private static func clean(_ s: String?) -> String {
        JSText.trim(JSText.collapseWS(s ?? ""))
    }

    /// `@handle` from a handle with or without its `@`; "" for none.
    private static func atHandle(_ handle: String?) -> String {
        let bare = RichText.withoutLeading("@", clean(handle))
        return bare.isEmpty ? "" : "@\(bare)"
    }

    /// "@miraokafor.bsky.social", else their name, else "this account".
    public static func whoWords(_ p: PersonRef?) -> String {
        [atHandle(p?.handle), clean(p?.name)].first { !$0.isEmpty } ?? thisAccount
    }

    /// The one way moderation names a person: their name, else "@handle", else
    /// "this account". Where both are known the handle is the line under the
    /// title, so a name never stands alone for an account.
    public static func personWords(_ p: PersonRef?) -> String {
        personWords(name: p?.name, handle: p?.handle)
    }

    private static func personWords(name: String?, handle: String?) -> String {
        let name = clean(name)
        if !name.isEmpty, name.unicodeScalars.first != "@", !JSText.utf8Equal(name, "Someone") { return name }
        let handle = atHandle(handle)
        return handle.isEmpty ? thisAccount : handle
    }

    /// The line beside every Block: what it does, that they aren't told, and
    /// that a block is a public record. That you stop following them only when
    /// you do.
    public static func blockWords(following: Bool = false) -> String {
        "You won’t see each other’s check-ins, likes or replies here"
            + (following ? ", and you’ll stop following them." : ".")
            + " They aren’t told, but blocks are public records, as on Bluesky."
    }

    /// Whose it is: their name, else "@handle", else "".
    public static func ownerWords(_ t: ReportTarget?) -> String {
        let name = clean(t?.name)
        return name.isEmpty ? atHandle(t?.handle) : name
    }

    /// A reply's text on one line, cut on a word to at most `max` UTF-16 units,
    /// an ellipsis last.
    public static func snippet(_ text: String?, max: Int = 60) -> String {
        let words = clean(text)
        if JSText.utf16Count(words) <= max { return words }
        let cut = JSText.utf16Prefix(words, max - 1)
        let space = JSText.utf16LastIndex(of: " ", in: cut)
        var kept = (Double(space) > Double(max) * 0.5 ? JSText.utf16Prefix(cut, space) : cut).unicodeScalars
        while let last = kept.last, JSText.isWhitespace(last) || ",.;:!?-".unicodeScalars.contains(last) {
            kept.removeLast()
        }
        return String(kept) + "…"
    }

    private static func labelWords(_ t: ReportTarget?) -> String {
        if let label = t?.label, !label.isEmpty { return clean(label) }
        return t?.type == ReportType.tracker.rawValue ? clean(t?.trackerName) : ""
    }

    /// Whether this viewer may report it: a known type, whose it is, the
    /// record's address for anything but an account, and never their own.
    public static func canReportTarget(_ t: ReportTarget?, viewerDid: String?) -> Bool {
        guard let t, let type = ReportType(rawValue: t.type), let did = t.did, !did.isEmpty else { return false }
        if let viewerDid, !viewerDid.isEmpty, JSText.utf8Equal(did, viewerDid) { return false }
        return type == .account || (t.uri ?? "").utf8.starts(with: "at://".utf8)
    }

    /// What the report sends; nil when the target can't be reported.
    public static func reportSubject(_ t: ReportTarget?) -> ReportSubject? {
        guard let t, canReportTarget(t, viewerDid: nil), let type = ReportType(rawValue: t.type), let did = t.did
        else { return nil }
        if type == .account { return ReportSubject(type: .account, did: did) }
        return ReportSubject(type: type, did: did, uri: t.uri, collection: t.collection?.isEmpty == false ? t.collection : nil)
    }

    /// The sheet's title, naming what is reported.
    public static func reportTitle(_ t: ReportTarget?) -> String {
        switch t.flatMap({ ReportType(rawValue: $0.type) }) {
        case .account: return "Report \(personWords(name: t?.name, handle: t?.handle))"
        case .tracker:
            let name = labelWords(t)
            return name.isEmpty ? "Report this tracker" : "Report “\(name)”"
        case .entry: return "Report this check-in"
        case .comment: return t?.noun == "note" ? "Report this note" : "Report this reply"
        case .challenge: return "Report this challenge"
        case nil: return "Report"
        }
    }

    /// The line under the title, saying exactly which one; "" when the title
    /// already does.
    public static func reportDetail(_ t: ReportTarget?) -> String {
        let owner = ownerWords(t)
        func joined(_ a: String, _ b: String) -> String { [a, b].filter { !$0.isEmpty }.joined(separator: " · ") }
        switch t.flatMap({ ReportType(rawValue: $0.type) }) {
        case .account:
            let handle = atHandle(t?.handle)
            return JSText.utf8Equal(personWords(name: t?.name, handle: t?.handle), handle) ? "" : handle
        case .tracker: return owner.isEmpty ? "" : "By \(owner)"
        case .entry: return joined(labelWords(t), owner)
        case .comment:
            let said = snippet(t?.label)
            return joined(said.isEmpty ? "" : "“\(said)”", owner)
        case .challenge: return joined(labelWords(t), owner.isEmpty ? "" : "made by \(owner)")
        case nil: return ""
        }
    }

    /// What a send that failed means, from the answer's status and error code
    /// (both nil when there was no answer).
    public static func reportFailure(status: Int?, code: String?, online: Bool = true) -> ReportFailure {
        if !online { return .offline }
        if code == "not_configured" || code == "not-configured" { return .unavailable }
        if status == 401 { return .signedOut }
        if status == 429 || code == "rate_limited" { return .rateLimited }
        return .error
    }

    /// Where an unsent report's reason and note wait across a sign-in, one per
    /// thing reported; "" for no target.
    public static func reportDraftKey(_ t: ReportTarget?) -> String {
        guard let t, !t.type.isEmpty, let did = t.did, !did.isEmpty else { return "" }
        let subject = t.type == ReportType.account.rawValue || (t.uri ?? "").isEmpty ? did : t.uri!
        return "report-draft:\(t.type):\(subject)"
    }
}
