// Accepting the terms (D-40), and what that step says about the account's
// email address (D-41): the rules and every word of it
// (docs/ios/port/11-screens-home-checkin.md §2.19; `src/utils/terms.js`).
//
// An account is asked once for each `version`, at launch, before first run and
// before the app. The server keeps each acceptance, and the gate asks only on
// what this launch's own session check said, so an unknown (offline, a server
// with nowhere to keep one) never holds anyone.
//
// `version` and `policyDate` are this build's copy of `constants/legal.js`'s,
// and say which terms the person was shown: raised there, they reach this app
// with its next release.

import Foundation

public enum Terms {
    /// `TERMS_VERSION`.
    public static let version = 1
    /// `POLICY_DATE`.
    public static let policyDate = "January 3, 2027"

    /// `termsDue`. `accepted` is the newest version the account had accepted
    /// when this launch asked, 0 for none; nil isn't known, and never due.
    public static func isDue(_ accepted: Int?, version: Int = version) -> Bool {
        guard let accepted, accepted >= 0 else { return false }
        return accepted < version
    }

    /// `termsChanged`: whether it has accepted an earlier version.
    public static func changed(_ accepted: Int?) -> Bool { (accepted ?? 0) > 0 }

    /// A piece of a sentence: words, or a page it links.
    public enum Part: Sendable, Hashable {
        case words(String)
        case page(LegalPage)

        public var text: String {
            switch self {
            case .words(let text): text
            case .page(let page): page.title
            }
        }
    }

    /// The step's words (`termsWords`).
    public struct Words: Sendable, Hashable {
        public var title: String
        /// What to read, with the two pages in their places.
        public var read: [Part]
        public var publicRecords = "What you track is saved as public records in your Atmosphere account, unless you keep it in a private space."
        /// Only where the server keeps addresses.
        public var email: String?
        /// The newsletter's tick; only where it keeps one for this account.
        public var news: String?
        public var agree = "By choosing Agree and continue, you agree to both, and confirm you’re 18 or older."
        public var submit = "Agree and continue"
        public var saving = "Saving…"

        /// `read` as one sentence.
        public var sentence: String { read.map(\.text).joined() }
    }

    /// - Parameters:
    ///   - contact: what the server does with the account's address.
    public static func words(accepted: Int?, contact: EmailContact = EmailContact()) -> Words {
        let app = AppInfo.name, changed = changed(accepted)
        return Words(
            title: changed ? "Updated terms and privacy" : "Terms and privacy",
            read: changed
                ? [.words("The "), .page(.terms), .words(" and the "), .page(.privacy),
                   .words(" changed on \(policyDate). Please read them before you go on.")]
                : [.words("\(app) has "), .page(.terms), .words(" and a "), .page(.privacy), .words(". Please read them before you go on.")],
            email: contact.isOffered
                ? "\(app) keeps the email address your account host shares with it, to reach you about your account and about changes to these terms."
                : nil,
            news: contact.isOffered && contact.isHeld ? "Also email me the newsletter: tips and news about \(app)" : nil)
    }

    /// Why an acceptance wasn't kept.
    public enum Refusal: String, Sendable, Hashable, CaseIterable {
        /// Nothing answered.
        case offline
        case failed

        /// `termsFailure`.
        public var words: String {
            switch self {
            case .offline: "That didn’t reach the server. Check your connection and try again."
            case .failed: "That wasn’t saved. Try again."
            }
        }
    }
}

/// What the server does with the account's email address (`contact`).
public struct EmailContact: Sendable, Hashable {
    /// It keeps addresses.
    public var isOffered: Bool
    /// It keeps this account's.
    public var isHeld: Bool

    public init(isOffered: Bool = false, isHeld: Bool = false) {
        self.isOffered = isOffered
        self.isHeld = isHeld
    }
}

/// The address the account's host gave at sign-in and the two choices over it
/// (`backend/api/account/email.js`; `src/services/emailService.js`).
public struct EmailChoices: Sendable, Hashable {
    /// Each off until the person turns it on.
    public enum Key: String, Sendable, CaseIterable { case news, notifications }

    /// nil when none is kept.
    public var email: String?
    public var confirmed: Bool
    public var news: Bool
    public var notifications: Bool

    public init(email: String? = nil, confirmed: Bool = false, news: Bool = false, notifications: Bool = false) {
        self.email = email
        self.confirmed = confirmed
        self.news = news
        self.notifications = notifications
    }

    /// `readChoices`: nil for anything but an answer that says it worked.
    init?(json: JSONObject) {
        guard json["success"] == .bool(true) else { return nil }
        self.init(email: json["email"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }, confirmed: json["confirmed"] == .bool(true),
                  news: json["news"] == .bool(true), notifications: json["notifications"] == .bool(true))
    }

    public subscript(key: Key) -> Bool {
        get { key == .news ? news : notifications }
        set { if key == .news { news = newValue } else { notifications = newValue } }
    }
}
