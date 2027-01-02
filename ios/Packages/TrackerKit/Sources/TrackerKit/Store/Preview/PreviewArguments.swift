// What a preview launch asks for (docs/ios/README.md A4.3): the launch
// arguments every screen is checked with, each meaning what the flag of its
// name means to the web's harness (`scripts/preview/shoot.mjs`, its README).
//
//   -fixture <variant>        the sample account: `default` (`artboard`), or a
//                             variant of `fixture.mjs`; two joined by a comma
//                             where the exporter wrote them; `signed-out`
//   -route <web path>         `/trackers`, or a shortcut: `detail:Run`
//   -now <iso>                the moment, local; the artboards' by default
//   -clock <iso>              the app's own clock, where it isn't that moment: last
//                             night's check-in, read the morning after
//   -social [hold|error|empty]   everyone else, and the AppView, which holds,
//                             fails or knows nobody (`--appview`)
//   -spaces [off|member|member-closed]   private spaces, served or not; the group
//                             somebody else's, who lists its members to the
//                             others in it, or to nobody
//   -groups [hold|error]      Atmosphere Groups, on a host kept in memory
//                             (`PreviewGroupHost`); private spaces with them. What
//                             only the sheets that run a group read of it never
//                             comes, or fails
//   -group-session [denied]   signed in as Saturday Long Run already, or every
//                             sign-in as a group turned down; -groups with it
//   -pds <mode>[:<who>|:<method>|:<who>/<method>]   someone's host goes wrong
//   -offline [<s>|told]       the network goes once the account has loaded, or failed
//                             to; or so many seconds later, on a page that is read;
//                             or when a UI test says so (`PreviewNetwork`)
//   -booting                  the session check never answers
//   -first-load <hold|fail>   nor does the first load, or it fails once
//   -cold                     no saved snapshot
//   -units <system>, -units device:<system>
//   -region <locale>          how the phone writes figures and dates: `de_DE`;
//                             left out, as the artboards were drawn
//   -unread                   last night's notifications are still new
//   -push <granted|default|denied|system>   whether the app may notify
//                             (`?push=`): allowed, as the artboards draw it,
//                             unless said; `system` asks the phone itself
//   -stripe <off|configured|supporter|appstore>   what the backend says of
//                             supporting the app; left out, that it can't say
//   -limits <trackers>[/<boards>]   what the backend lets an account use
//                             without supporting the app (D-43): `5/1`, or
//                             `5` for trackers alone; left out, no limit
//   -support-state <name>     the Support sheet as it is in one state
//                             (`SupportSample`), whatever anyone says
//   -storekit                 ask the App Store what is sold, and buy from it.
//                             Only from Xcode's Run, whose scheme puts
//                             `Config/Tracker.storekit` in its place: an app
//                             started any other way reaches Apple's own
//   -terms <accepted|due|fail>   what the backend says of the terms: this
//                             version is accepted, none is (and accepting it
//                             is kept), or none is and it can't be kept; left
//                             out, it keeps none, and nobody is asked
//   -email <kept|news|unconfirmed|none|fail>   a backend that keeps email
//                             addresses: this account's, confirmed, both choices
//                             off; the newsletter on; not confirmed; none kept;
//                             or it can't say
//   -referrals <n>            how many people joined through the account's link
//                             (with -social; 1 to 100)
//   -referral <who>           a pending invite from one of the people (first run asks)
//   -accounts                 this device has signed in with more accounts: Mira,
//                             still signed in, and Jonas, signed out
//   -bsky-profile [hold|error]   the account has a Bluesky profile (first run
//                             offers it), or its read never answers, or fails
//   -glance                   the phone's own widgets, controls and Live Activity
//                             show the sample account; with `-now` at the
//                             phone's time, which is what they go by
//   -deleting [<state>], -deletes <state>, -keep <new|on>
//                             the account's data being deleted (`PreviewDeletion`)
//   -moderator                the account is a moderator (web D-66; brings
//                             -social): the menus that carry Report gain the
//                             moderator's items, and Settings' Moderation has a
//                             queue of reports (`PreviewModeration`)
//   -moderated <marks>        what a moderator did before the app opened (brings
//                             -social): stop:<person>, limit:<person>,
//                             hide:detail:<p>/<tracker>, hide:activity:<p>,
//                             hide:challenge:<Name>, joined by commas

#if DEBUG
import Foundation

/// A launch argument this launch can't be made from, in words.
public struct PreviewArgumentError: Error, Equatable, CustomStringConvertible {
    public let description: String

    init(_ words: String) {
        description = words
    }
}

public struct PreviewArguments: Sendable, Hashable {
    /// `--spaces`: whether the backend has asked for spaces and the host
    /// serves them. Left out, neither has, and an area's private part is
    /// nowhere. The web's harness has no `member`: the account's group is then
    /// somebody else's, which lists who is in it to its members, or keeps that
    /// to itself.
    public enum Spaces: String, Sendable {
        case unset = "none", on, off, member, memberClosed = "member-closed"

        public var isServed: Bool { self != .unset && self != .off }
        /// The account's group is somebody else's.
        var isMember: Bool { self == .member || self == .memberClosed }
    }

    /// `--group-session`: in as the sample's first group from the start; or
    /// its host says no, which the web's harness can't show.
    public enum GroupSession: String, Sendable { case signedIn = "on", denied }

    /// `--appview`: how the AppView answers.
    public enum AppViewMode: String, Sendable, CaseIterable { case hold, error, empty }

    /// `--first-load`: how the account's first read of each collection goes.
    public enum FirstLoad: String, Sendable, CaseIterable { case hold, fail }

    /// `--pds`: how the people's host answers a read; and a group's, one that
    /// only running it makes, which the web's harness can't stop.
    public enum HostMode: String, Sendable, CaseIterable { case error, hold }

    /// `--pds <mode>:<who>/<method>`.
    public struct HostFailure: Sendable, Hashable {
        public var mode: HostMode
        /// A key, a name, a handle or a DID; nil for everyone.
        public var who: String?
        /// The one read that goes wrong, whole (`com.atproto.repo.listRecords`); nil for every one.
        public var method: String?

        public init(mode: HostMode, who: String? = nil, method: String? = nil) {
            self.mode = mode
            self.who = who
            self.method = method
        }
    }

    /// `?push=`: how a stand-in for the notification centre answers, or the
    /// phone's own.
    public enum Push: String, Sendable, CaseIterable { case granted, notAsked = "default", denied, system }

    /// Apple Health (25), which the web's harness has none of: the phone's own,
    /// or one kept in memory with a few weeks of samples. `linked` has some of
    /// the account's trackers using it already; `empty` holds nothing,
    /// `limited` shares ten days, `refused` lets nothing be saved, and
    /// `restricted` can't be asked. `history` has years of them,
    /// `history-limited` shares those from 21 September, `history-many` has
    /// 4,000 runs, and `history-unread` can't list them.
    public enum Health: String, Sendable, CaseIterable {
        case system, samples, linked, empty, limited, refused, restricted, history
        case historyLimited = "history-limited", historyMany = "history-many", historyUnread = "history-unread"

        /// Years of samples, or what is shared of them.
        public var hasYears: Bool { [.history, .historyLimited, .historyMany, .historyUnread].contains(self) }
    }

    /// `--stripe`: nothing sold here, sold on the web, or already given, on
    /// the web or in the app.
    public enum Stripe: String, Sendable, CaseIterable { case off, configured, supporter, appstore }

    /// `--terms` (D-40).
    public enum TermsMode: String, Sendable, CaseIterable { case accepted, due, fail }

    /// `--email` (D-41).
    public enum EmailMode: String, Sendable, CaseIterable {
        case kept, news, unconfirmed, none, fail

        /// Whether an address is kept for the account.
        var isHeld: Bool { self == .kept || self == .news || self == .unconfirmed }
    }

    /// `--units`: the account's own choice, or only the device's region.
    public struct Units: Sendable, Hashable {
        public var system: UnitSystem
        public var device: Bool

        public init(_ system: UnitSystem, device: Bool = false) {
            self.system = system
            self.device = device
        }
    }

    /// The variant's flags, sorted, joined by commas; `artboard` for none.
    public var variant: String
    public var signedOut: Bool
    public var route: String?
    /// As written; nil is the artboards' moment.
    public var now: String?
    /// As written; nil stands at `now`.
    public var clock: String?
    public var social: Bool
    /// nil: it answers.
    public var appView: AppViewMode?
    public var spaces: Spaces
    public var host: HostFailure?
    public var offline: Bool
    /// How many seconds after the account has loaded.
    public var offlineAfter: Int
    /// Not until it is told to go.
    public var offlineWhenTold: Bool
    public var booting: Bool
    public var firstLoad: FirstLoad?
    public var cold: Bool
    public var units: Units?
    /// The phone's region; nil: the artboards'.
    public var region: String?
    public var unread: Bool
    public var push: Push
    public var stripe: Stripe?
    public var limits: FreeLimits?
    public var supportState: SupportSample?
    public var terms: TermsMode?
    public var email: EmailMode?
    public var storeKit: Bool
    public var referrals: Int
    /// Whose link this account came by: a key, a name, a handle or a DID.
    public var referral: String?
    public var accounts: Bool
    public var bskyProfile: Bool
    /// How a read of that profile goes wrong; nil: it answers.
    public var bskyLookup: HostMode?
    /// nil: there is no Apple Health.
    public var health: Health?
    public var glance: Bool
    /// The account's deletion had begun when the app last closed.
    public var deleting: Bool
    /// Where a deletion comes to stand; nil: it goes to its end.
    public var deletes: DeletionSample?
    /// nil: what this launch leaves on the device goes with it.
    public var keep: Keep?
    public var groups: Bool
    /// How what only running a group reads goes wrong.
    public var groupReads: HostMode?
    /// nil: signed in as no group yet, and any host says yes.
    public var groupSession: GroupSession?
    /// The account is a moderator (web D-66).
    public var moderator: Bool
    /// What a moderator did before the app opened, as written; nil: nothing.
    public var moderated: String?

    /// `variant` as `-fixture` takes it: `default`, `evening:3`, `signed-out`.
    public init(_ variant: String = "default", route: String? = nil, now: String? = nil, clock: String? = nil, social: Bool = false,
                appView: AppViewMode? = nil, spaces: Spaces = .unset, host: HostFailure? = nil, offline: Bool = false, offlineAfter: Int = 0,
                offlineWhenTold: Bool = false, booting: Bool = false, firstLoad: FirstLoad? = nil, cold: Bool = false, units: Units? = nil,
                region: String? = nil, unread: Bool = false, push: Push = .granted, stripe: Stripe? = nil, limits: FreeLimits? = nil,
                supportState: SupportSample? = nil, terms: TermsMode? = nil, email: EmailMode? = nil,
                storeKit: Bool = false, referrals: Int = 0, referral: String? = nil, accounts: Bool = false,
                bskyProfile: Bool = false, bskyLookup: HostMode? = nil, health: Health? = nil, glance: Bool = false,
                deleting: Bool = false, deletes: DeletionSample? = nil, keep: Keep? = nil, groups: Bool = false,
                groupReads: HostMode? = nil, groupSession: GroupSession? = nil, moderator: Bool = false, moderated: String? = nil) {
        var flags = variant.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        signedOut = flags.contains("signed-out")
        flags = flags.compactMap { flag in
            switch flag {
            case "", "default", "artboard", "signed-out": nil
            case "evening": "evening:0"
            default: flag
            }
        }
        self.variant = flags.isEmpty ? "artboard" : Set(flags).sorted().joined(separator: ",")
        self.route = route
        self.now = now
        self.clock = clock
        // The index is where moderation is enforced.
        self.social = social || moderator || moderated != nil
        self.appView = appView
        // The variant's private parts live in the personal space, so the web
        // makes the run say whether there is one; here there is. A group is
        // made of spaces.
        self.groups = groups || groupSession != nil
        let needsSpaces = flags.contains("private-fields") || deletes?.needsSpaces == true || self.groups
        self.spaces = spaces == .unset && needsSpaces ? .on : spaces
        self.host = host
        self.offline = offline
        self.offlineAfter = offlineAfter
        self.offlineWhenTold = offlineWhenTold
        self.booting = booting
        self.firstLoad = firstLoad
        self.cold = cold
        self.units = units
        self.region = region
        self.unread = unread
        self.push = push
        // Limits come only with something to buy.
        self.stripe = stripe ?? (limits == nil ? nil : .configured)
        self.limits = limits
        self.supportState = supportState
        self.terms = terms
        self.email = email
        self.storeKit = storeKit
        self.referrals = referrals
        self.referral = referral
        self.accounts = accounts
        self.bskyProfile = bskyProfile
        self.bskyLookup = bskyLookup
        self.health = health
        self.glance = glance
        self.deleting = deleting
        self.deletes = deletes
        self.keep = keep
        self.groupReads = groupReads
        self.groupSession = groupSession
        self.moderator = moderator
        self.moderated = moderated
    }

    /// The arguments of a launch, the app's own name first or not. nil when
    /// none of them is `-fixture`: an ordinary launch. Arguments that aren't
    /// these are someone else's, and left alone.
    public init?(launch arguments: [String]) throws {
        var values: [String: String] = [:]
        var flags: Set<String> = []
        var rest = arguments[...]
        while let word = rest.popFirst() {
            guard let flag = Flag(rawValue: word) else { continue }
            flags.insert(word)
            guard flag.takesValue else { continue }
            // A value never starts as a flag does.
            if let next = rest.first, !next.hasPrefix("-") {
                values[word] = next
                rest.removeFirst()
            } else if !flag.valueIsOptional {
                throw PreviewArgumentError("\(word) needs a value")
            } else {
                values[word] = nil
            }
        }
        guard flags.contains(Flag.fixture.rawValue) else { return nil }
        func value(_ flag: Flag) -> String? { values[flag.rawValue] }
        func has(_ flag: Flag) -> Bool { flags.contains(flag.rawValue) }
        func one<T: RawRepresentable>(_ flag: Flag, of known: [T]) throws -> T? where T.RawValue == String {
            guard let word = value(flag) else { return nil }
            guard let asked = known.first(where: { $0.rawValue == word }) else { throw Self.unknown(flag, word, known.map(\.rawValue)) }
            return asked
        }
        func one<T: RawRepresentable & CaseIterable>(_ flag: Flag, _: T.Type) throws -> T? where T.RawValue == String {
            try one(flag, of: Array(T.allCases))
        }

        let spaces = try one(.spaces, of: [Spaces.off, .member, .memberClosed]) ?? (has(.spaces) ? .on : .unset)
        if spaces == .off, let flag = [Flag.groups, .groupSession].first(where: has) {
            throw PreviewArgumentError("\(flag.rawValue) needs private spaces, which -spaces off takes away")
        }
        let groupSession = has(.groupSession) ? try one(.groupSession, of: [GroupSession.denied]) ?? .signedIn : nil
        // A bad mark is said before anything is made.
        _ = try PreviewModeration.marks(value(.moderated))
        self.init(value(.fixture) ?? "default", route: value(.route), now: value(.now), clock: value(.clock), social: has(.social),
                  appView: try one(.social, AppViewMode.self), spaces: spaces, host: try value(.pds).map(Self.hostFailure),
                  offline: has(.offline), offlineAfter: try value(.offline).map(Self.seconds) ?? 0, offlineWhenTold: value(.offline) == Self.told,
                  booting: has(.booting), firstLoad: try one(.firstLoad, FirstLoad.self),
                  cold: has(.cold), units: try value(.units).map(Self.units), region: value(.region), unread: has(.unread),
                  push: try one(.push, Push.self) ?? .granted, stripe: try one(.stripe, Stripe.self), limits: try value(.limits).flatMap(Self.limits),
                  supportState: try one(.supportState, SupportSample.self), terms: try one(.terms, TermsMode.self),
                  email: try one(.email, EmailMode.self), storeKit: has(.storeKit),
                  referrals: try value(.referrals).map(Self.referrals) ?? 0, referral: value(.referral), accounts: has(.accounts),
                  bskyProfile: has(.bskyProfile), bskyLookup: try one(.bskyProfile, HostMode.self), health: try one(.health, Health.self),
                  glance: has(.glance), deleting: has(.deleting),
                  deletes: try one(.deletes, DeletionSample.self) ?? one(.deleting, DeletionSample.self), keep: try one(.keep, Keep.self),
                  groups: has(.groups), groupReads: try one(.groups, HostMode.self), groupSession: groupSession,
                  moderator: has(.moderator), moderated: value(.moderated))
    }

    private enum Flag: String {
        case fixture = "-fixture", route = "-route", now = "-now", clock = "-clock", social = "-social", spaces = "-spaces", pds = "-pds"
        case offline = "-offline", booting = "-booting", firstLoad = "-first-load", cold = "-cold", units = "-units", region = "-region"
        case unread = "-unread", push = "-push", stripe = "-stripe", limits = "-limits", supportState = "-support-state", storeKit = "-storekit"
        case terms = "-terms", email = "-email"
        case referrals = "-referrals", referral = "-referral"
        case accounts = "-accounts", bskyProfile = "-bsky-profile", health = "-health", glance = "-glance"
        case deleting = "-deleting", deletes = "-deletes", keep = "-keep"
        case groups = "-groups", groupSession = "-group-session"
        case moderator = "-moderator", moderated = "-moderated"

        var takesValue: Bool {
            switch self {
            case .booting, .cold, .unread, .storeKit, .accounts, .glance, .moderator: false
            default: true
            }
        }

        var valueIsOptional: Bool { [.social, .spaces, .offline, .bskyProfile, .deleting, .groups, .groupSession].contains(self) }
    }

    private static func unknown(_ flag: Flag, _ word: String, _ known: [String]) -> PreviewArgumentError {
        PreviewArgumentError("\(flag.rawValue) \(word): want \(known.joined(separator: " | "))")
    }

    /// `flags.mjs#parseReferrals`.
    private static func referrals(_ word: String) throws -> Int {
        guard let n = Int(word), 1...100 ~= n else { throw PreviewArgumentError("-referrals \(word): want a whole number from 1 to 100") }
        return n
    }

    /// `flags.mjs#parseLimits`, less its `-/1`: a value here never starts as a
    /// flag does.
    private static func limits(_ word: String) throws -> FreeLimits? {
        let parts = word.split(separator: "/", omittingEmptySubsequences: false)
        let counts = parts.compactMap { Int($0) }
        guard 1...2 ~= parts.count, counts.count == parts.count, counts[0] > 0, counts.allSatisfy({ $0 >= 0 }) else {
            throw PreviewArgumentError("-limits \(word): want <trackers>[/<boards>], as 5/1 or 5")
        }
        return FreeLimits(trackers: counts[0], boards: counts.count > 1 ? counts[1] : nil)
    }

    private static let told = "told"

    private static func seconds(_ word: String) throws -> Int {
        if word == told { return 0 }
        guard let n = Int(word), 1...60 ~= n else {
            throw PreviewArgumentError("-offline \(word): want \(told) or a whole number of seconds from 1 to 60")
        }
        return n
    }

    /// `flags.mjs#parseUnits`.
    private static func units(_ word: String) throws -> Units {
        let device = word.hasPrefix("device:")
        guard let system = UnitSystem(rawValue: device ? String(word.dropFirst("device:".count)) : word) else {
            throw unknown(.units, word, ["metric", "imperial", "device:metric", "device:imperial"])
        }
        return Units(system, device: device)
    }

    private static let reads = ["listRecords", "getRecord", "describeRepo"]

    /// `flags.mjs#parsePds`, and `shoot.mjs#pdsWho`'s split of the read off
    /// the person.
    private static func hostFailure(_ word: String) throws -> HostFailure {
        func method(_ name: Substring) -> String? {
            let prefix = "com.atproto.repo."
            var name = name.lowercased()
            if name.hasPrefix(prefix) { name.removeFirst(prefix.count) }
            return reads.first { $0.lowercased() == name }.map { prefix + $0 }
        }
        let parts = word.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard let mode = HostMode(rawValue: String(parts[0])) else {
            throw PreviewArgumentError("-pds \(word): want error | hold, optionally :<who>, :<method> or :<who>/<method>")
        }
        guard parts.count == 2, !parts[1].isEmpty else { return HostFailure(mode: mode) }
        guard let slash = parts[1].lastIndex(of: "/") else {
            let read = method(parts[1])
            return HostFailure(mode: mode, who: read == nil ? String(parts[1]) : nil, method: read)
        }
        guard let read = method(parts[1][parts[1].index(after: slash)...]) else {
            throw PreviewArgumentError("-pds \(word): after the slash, a read (\(reads.joined(separator: ", ")))")
        }
        let who = parts[1][..<slash]
        return HostFailure(mode: mode, who: who.isEmpty ? nil : String(who), method: read)
    }
}
#endif
