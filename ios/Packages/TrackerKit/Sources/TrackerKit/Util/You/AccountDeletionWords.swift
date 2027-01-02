// Every word of Delete account (docs/design/account-deletion.md §13;
// `src/utils/accountDeletion.js`): the page, its confirmation, what is said
// while it goes on and when it can't, and the done page. Where iOS says
// something else than the web, the document's row says so.

import Foundation

/// A sentence about support, and whether Manage subscription goes with it.
public struct DeletionBillingLine: Sendable, Hashable, Identifiable {
    public var text: String
    public var manages: Bool
    public var id: String { text }

    public init(_ text: String, manages: Bool = false) {
        self.text = text
        self.manages = manages
    }
}

/// One group this account made, for the page that says who loses it.
public struct DeletionGroup: Sendable, Hashable {
    public var name: String
    /// How many are in it, the owner too; nil when nobody could see.
    public var people: Int?

    public init(name: String, people: Int?) {
        self.name = name
        self.people = people
    }
}

/// What `/settings/delete-account` is drawn from.
public struct DeletionPageFacts: Sendable, Hashable {
    /// nil until a whole load has come back.
    public var counts: DeletionCounts?
    /// Every group this account made, its own alone in it or not.
    public var ownGroups: [DeletionGroup]
    /// They have a private space, or are in a group.
    public var hasSpaces: Bool
    /// In a circle of someone else's, which only its owner can take them
    /// out of.
    public var isInOthersGroup: Bool
    /// In an Atmosphere Group, or nobody could say: they can leave one
    /// themselves, and one they started goes on without them (C-302).
    public var isInAtGroup: Bool
    public var hasChallenges: Bool
    public var hasLibraryTracker: Bool
    public var savedToHealth: Bool
    /// The backend's `billing`; nil when it couldn't be read, or isn't yet.
    public var billing: [SupportBill]?
    /// It was asked for and couldn't be read: what may be theirs is said.
    public var isBillingUnread: Bool
    /// Support is theirs or was.
    public var everSupported: Bool

    public init(counts: DeletionCounts? = nil, ownGroups: [DeletionGroup] = [], hasSpaces: Bool = false, isInOthersGroup: Bool = false,
                isInAtGroup: Bool = false, hasChallenges: Bool = false, hasLibraryTracker: Bool = false, savedToHealth: Bool = false, billing: [SupportBill]? = nil,
                isBillingUnread: Bool = false, everSupported: Bool = false) {
        self.counts = counts
        self.ownGroups = ownGroups
        self.hasSpaces = hasSpaces
        self.isInOthersGroup = isInOthersGroup
        self.isInAtGroup = isInAtGroup
        self.hasChallenges = hasChallenges
        self.hasLibraryTracker = hasLibraryTracker
        self.savedToHealth = savedToHealth
        self.billing = billing
        self.isBillingUnread = isBillingUnread
        self.everSupported = everSupported
    }
}

/// The done page, whole.
public struct DeletionDonePage: Sendable, Hashable {
    public var title: String
    public var lede: String
    /// What is left; empty when nothing is.
    public var left: [String]
    public var notes: [DeletionBillingLine]
}

public enum AccountDeletionWords {
    private static let app = AppInfo.name
    /// Where a person can write (`legal.js#CONTACT_EMAIL`).
    public static let contact = "contact@atpota.to"

    // MARK: The page (§13.1)

    public static let title = "Delete account"
    public static let dataTitle = "Delete my \(app) data"
    public static let dataLede = "Your Atmosphere account stays, with everything other apps keep in it. This goes:"
    public static let dataFoot = "Every other device is signed out when it finishes, and what it hasn’t sent is lost. This can’t be undone."
    public static let staysTitle = "This stays"
    public static let download = "Download your data"
    public static let downloadNote = "Your photos and replies aren’t in the file. Save the ones you want first."
    public static let deleteData = "Delete my data"
    public static let offline = "You’re offline."
    public static let accountTitle = "Delete my whole account"
    public static let privacy = "Privacy policy"
    public static let manage = "Manage subscription"

    /// What goes, a line each.
    public static func goes(_ f: DeletionPageFacts, locale: Locale) -> [String] {
        var lines = ["Your trackers, entries and photos, check-ins, areas, boards and challenges"]
        let counted = counted(f.counts, locale)
        if !counted.isEmpty {
            lines = ["\(counted.joined(separator: ", ")), your photos, and your check-ins, areas, boards and challenges"]
        }
        lines.append("Your follows, likes, replies and blocks, your \(app) profile and your settings")
        if f.hasSpaces { lines.append("Your private space, and what you added to groups and circles") }
        lines.append("What our server keeps under your account: sign-ins, reminders, reports you sent and supporter status")
        lines.append("What’s on this device")
        if let groups = groups(f.ownGroups, locale: locale) { lines.append(groups) }
        if f.hasChallenges { lines.append("Challenges you made end for everyone. The trackers people joined with stay theirs.") }
        if f.isInOthersGroup { lines.append("You stay on the member list of circles you’re in until their owners remove you.") }
        if hasStripe(f.billing) { lines.append("Your support through Stripe ends. The days left aren’t refunded.") }
        if f.isBillingUnread { lines.append("Support through Stripe, if you pay that way, ends. The days left aren’t refunded.") }
        return lines
    }

    /// "9 trackers", "1,204 entries": those there are any of, once a whole load
    /// has counted them.
    private static func counted(_ c: DeletionCounts?, _ locale: Locale) -> [String] {
        guard let c else { return [] }
        return (c.trackers > 0 ? [amount(c.trackers, "tracker", "trackers", locale)] : [])
            + (c.entries > 0 ? [amount(c.entries, "entry", "entries", locale)] : [])
    }

    /// The circles that end for someone else; nil when there is none. One whose
    /// members were read, and are its owner alone, ends for nobody else.
    static func groups(_ all: [DeletionGroup], locale: Locale) -> String? {
        let named = all.filter { $0.people.map { $0 > 1 } ?? true }
        guard !named.isEmpty else { return nil }
        let list = named.map { group in
            let people = group.people.map { amount($0, "person", "people", locale) } ?? "we couldn’t see who’s in it"
            return "\(group.name) (\(people))"
        }
        return "\(amount(named.count, "circle", "circles", locale)) you made, for everyone in \(named.count == 1 ? "it" : "them"): "
            + "\(list.joined(separator: ", "))."
    }

    public static func stays(_ f: DeletionPageFacts) -> [String] {
        var lines = ["Posts you shared to Bluesky"]
        if f.hasLibraryTracker { lines.append("Books in Bookhive and films in Popfeed") }
        if f.savedToHealth { lines.append("What \(app) saved to Apple Health") }
        if f.isInAtGroup {
            lines.append("Atmosphere Groups you started or joined, and your place in them. Leave or delete a group on its page first.")
        }
        lines.append("Copies others already made")
        lines.append("What others wrote to you, and reports others sent about you, so they can be looked into")
        if f.everSupported || f.isBillingUnread || f.billing?.isEmpty == false {
            lines.append("A record of past payments, without your account, so a late notice from Stripe or Apple can’t bring your support back")
        }
        lines.append("Server logs and backups, until they run out")
        return lines
    }

    /// How long it takes when the host's limit stretches it; nil when it doesn't.
    public static func howLong(_ total: Int?, host: String?) -> String? {
        guard let total, total > AccountDeletion.anHour else { return nil }
        func parts(_ size: Int) -> Int { (total + size - 1) / size }
        let time = total > AccountDeletion.aDay ? "\(parts(AccountDeletion.aDay)) days" : "\(parts(AccountDeletion.anHour)) hours"
        return "\(start(host)) may only let an app delete about 5,000 records an hour, so this can take about \(time). "
            + "It isn’t finished until this page says so: keep \(app) on this device until then."
    }

    public static func accountLede(host: String?, handle: String?) -> String {
        let who = handle.flatMap(AccountList.named).map { "@\($0)" } ?? "your handle"
        return "This deletes the account itself: your Bluesky, and what every other Atmosphere app keeps in it. It’s done on "
            + "\(host.map { "\($0)’s" } ?? "your host’s") own page, with your password and a code by email. Make sure it says \(who) there, "
            + "then choose Delete account. Once it’s gone, we delete what our server keeps."
    }

    public static let accountStripe = "Your support through Stripe goes on billing unless you delete your \(app) data first."
    /// Their support couldn't be read.
    public static let accountStripePerhaps = "If you pay for support through Stripe, it goes on billing unless you delete your \(app) data first."
    public static func open(_ host: String?) -> String { "Open \(host ?? "your host")" }
    public static func noPage(_ host: String?) -> String { "No such page? Ask \(middle(host))." }
    /// The button is off: neither our server nor the network names the host.
    public static let noHost = "Your host didn’t answer. Try again."

    public static func hasStripe(_ billing: [SupportBill]?) -> Bool { billing?.contains { $0.provider == "stripe" } == true }

    // MARK: What goes on billing

    /// The App Store's and Patreon's lines, each only when it is so. What this
    /// device's App Store holds is read before what our server says of it.
    public static func billing(_ billing: [SupportBill]?, store: AppStoreReading, now: Date, locale: Locale, cal: JSCalendar) -> [DeletionBillingLine] {
        var lines: [DeletionBillingLine] = []
        var apple = billing?.last { $0.provider == "apple" }.map { (renews: $0.renews, until: $0.until.flatMap { JSDate.parseMs($0, cal: cal) }.map { JSEpoch.date(ms: Int($0)) }) }
        if case .subscription(let s) = store {
            let retrying = s.renewal == .inGracePeriod || s.renewal == .inBillingRetry
            let live = retrying || s.renewal == .subscribed
            apple = live ? (renews: s.willAutoRenew || retrying, until: s.expiresAt) : nil
        }
        if let apple {
            if apple.renews == false {
                let ends = apple.until.map { "ends on \(day($0, now: now, locale: locale, cal: cal))" } ?? "is ending"
                lines.append(.init("Your App Store support \(ends). Apple won’t bill it again."))
            } else {
                lines.append(.init("Apple goes on billing your support until you cancel it.", manages: true))
            }
        }
        if billing?.contains(where: { $0.provider == "patreon" && $0.renews != false }) == true {
            lines.append(.init("Patreon goes on billing until you cancel there."))
        }
        if billing == nil {
            lines.append(.init("If you pay for support through the App Store or Patreon, it goes on billing until you cancel it there.",
                               manages: !lines.contains(where: \.manages)))
        }
        return lines
    }

    // MARK: The confirmation (§13.2)

    public static let confirmTitle = "Delete your \(app) data?"
    public static let keep = "Keep it"
    public static let confirm = "Delete it all"
    public static let checking = "Checking"

    public static func confirmLines(_ f: DeletionPageFacts, locale: Locale) -> [String] {
        let undone = "This can’t be undone."
        let counted = counted(f.counts, locale)
        var lines = ["Everything \(app) keeps in this account. \(undone)"]
        if !counted.isEmpty {
            lines = ["\(counted.joined(separator: " and ")), and everything else \(app) keeps in this account. \(undone)"]
        } else if f.counts?.total == 0, !f.hasSpaces {
            lines = ["This account has nothing in it yet. What our server and this device keep goes too. \(undone)"]
        }
        if let groups = groups(f.ownGroups, locale: locale) { lines.append(groups) }
        return lines
    }

    /// Nowhere to keep the flag: nothing begins.
    public static let cantKeep = "This device won’t let \(app) save anything, so it couldn’t go on after a stop."
    /// Our server, before anything begins.
    public static let notYet = "Our server isn’t answering, so nothing is deleted yet."

    // MARK: While it goes on (§13.3)

    public static let deleting = "Deleting your data"
    /// What a screen reader hears as Records begins; the figure is the line.
    public static let records = "Deleting your records."
    public static let question = "Go on deleting?"
    public static let keepOpen = "Keep \(app) open."
    public static let waits = "Deleting waits while you use another account."

    public static func button(_ button: DeletionButton, host: String?) -> String {
        switch button {
        case .goOn: "Go on deleting"
        case .signIn: "Sign in"
        case .openHost: open(host)
        case .tryAgain: "Try again"
        case .goOnWithoutSpaces: "Go on without them"
        case .leaveRest: "Delete what our server keeps and leave the rest"
        case .notNow: "Not now"
        case .stop: "Stop"
        case .accounts: "Accounts"
        }
    }

    public static let stopTitle = "Stop deleting?"
    public static let stopLine = "What’s gone stays gone. The rest stays in your account, and you can start again from Settings."
    public static func stopped(_ deleted: Int, locale: Locale) -> String {
        "Stopped. " + (deleted == 1 ? "1 record was deleted." : "\(deleted == 0 ? "No" : num(deleted, locale)) records were deleted.")
    }

    public static func questionLines(deleted: Int, locale: Locale) -> [String] {
        var first = "You started deleting this account’s \(app) data."
        if deleted > 0 { first += deleted == 1 ? " 1 record is gone." : " \(num(deleted, locale)) records are gone." }
        return [first, "Everything \(app) keeps in this account now goes too, also what you saved since."]
    }

    /// "640 of 1,316 deleted", and never more than there were.
    public static func figure(deleted: Int, total: Int?, locale: Locale) -> String {
        guard let total, deleted <= total else { return "\(num(deleted, locale)) deleted" }
        return "\(num(deleted, locale)) of \(num(total, locale)) deleted"
    }

    /// The one line of a state, which a screen reader is told as it changes;
    /// nil for the question, whose lines are `questionLines`, and Records,
    /// whose line is the figure.
    public static func line(_ stage: DeletionStage, host: String?, tries: Int, now: Date, locale: Locale, cal: JSCalendar) -> String? {
        switch stage {
        case .question, .records: nil
        case .spaces: "Deleting your private spaces."
        case .server: "Deleting what our server keeps. This takes about half a minute."
        case .device: "Clearing this device."
        case .offline: "You’re offline. It goes on when you’re back."
        case .limit(let until): limit(until, host: host, now: now, locale: locale, cal: cal)
        case .halted(let halt): self.halt(halt, host: host, tries: tries, locale: locale)
        }
    }

    static func limit(_ until: Date, host: String?, now: Date, locale: Locale, cal: JSCalendar) -> String {
        let words = DateWords(locale: locale, cal: cal)
        let clock = words.string(until, .hourMinute)
        let day = cal.dayKey(until)
        let at = until <= now || day == cal.dayKey(now) ? "at about \(clock)"
            : day == cal.dayKey(cal.addingDays(1, to: now)) ? "tomorrow at about \(clock)"
            : "on \(words.string(until, .weekdayLong)) at about \(clock)"
        return "\(start(host)) limits how much can be deleted at a time. It goes on \(at) if \(app) is still open."
    }

    // MARK: When it can't go on (§13.4)

    static func halt(_ halt: DeletionHalt, host: String?, tries: Int, locale: Locale) -> String {
        let name = start(host)
        let more = tries >= AccountDeletion.manyTries ? " If it keeps failing, write to \(contact)." : ""
        switch halt {
        case .hostSilent: return "\(name) isn’t answering.\(more)"
        case .refused(let count): return "\(name) refused to delete \(amount(count, "record", "records", locale)).\(more)"
        case .deactivated:
            return "Your account is deactivated at \(middle(host)), so its records can’t be deleted now. "
                + "Reactivate it and come back, or delete the whole account there.\(more)"
        case .barred: return "\(name) doesn’t let any app change this account now.\(more)"
        case .scope: return "Sign in again first, so \(app) may delete everything it saved."
        case .signedOut: return "Sign in again to go on."
        case .busy:
            return "Something else is still saving \(app) records in this account, such as another device or an agent. "
                + "Close it there, then try again."
        case .spaces: return "Your private spaces didn’t load, so they aren’t deleted yet.\(more)"
        case .server: return "Our server isn’t answering, so what it keeps isn’t deleted yet.\(more)"
        case .device: return "This device wouldn’t let go of everything. Try again."
        }
    }

    // MARK: Done (§13.5)

    public static let done = "Done"

    /// - Parameters:
    ///   - store: this device's App Store, read before the note's word for it.
    ///   - next: the account the app carries on as.
    public static func donePage(_ note: DeletionNote, store: AppStoreReading, next: AccountEntry?, now: Date, locale: Locale,
                                cal: JSCalendar) -> DeletionDonePage {
        let host = note.host.isEmpty ? nil : note.host
        var notes: [DeletionBillingLine] = []
        switch note.stripe {
        case .cancelled: notes.append(.init("Your support through Stripe is cancelled."))
        case .pending:
            notes.append(.init("Your support through Stripe isn’t cancelled yet. We keep trying until it is. "
                + "If you’re charged again, write to \(contact)."))
        case nil: break
        }
        notes += billing(note.billing, store: store, now: now, locale: locale, cal: cal)
        if note.spacesOff { notes.append(.init("Private spaces are switched off here at the moment, so none was looked for.")) }
        notes.append(.init("If \(middle(host)) still lists \(app) as a connected app, you can remove it there."))
        if next != nil { notes.append(.init(AccountList.carryOnWords(next))) }
        guard !note.left.isNothing else {
            return DeletionDonePage(
                title: "Your data is deleted",
                lede: "Your \(app) records, what our server kept under your account and what was on this device are gone. "
                    + "Your Atmosphere account is still yours.",
                left: [], notes: notes)
        }
        return DeletionDonePage(title: "Most of your data is deleted",
                                lede: "What our server kept under your account and what was on this device are gone. This is left:",
                                left: left(note.left, host: host, locale: locale), notes: notes)
    }

    static func left(_ left: DeletionNote.Left, host: String?, locale: Locale) -> [String] {
        let again = "sign in here and choose Delete account again"
        var lines: [String] = []
        switch left.records {
        case .refused:
            let they = left.count == 1 ? "It’s" : "They’re"
            lines.append("\(left.count > 0 ? amount(left.count, "record", "records", locale) : "Some records") \(middle(host)) refused to delete. \(they) still in your account.")
        case .deactivated:
            lines.append("Your records, because your account is deactivated at \(middle(host)). Reactivate it, \(again), "
                + "or delete the whole account there.")
        case .barred:
            lines.append("Your records, because \(middle(host)) doesn’t let any app change this account now. "
                + "Only \(middle(host)) can delete them.")
        case .silent:
            lines.append("Perhaps your records: \(middle(host)) didn’t answer. When it does, \(again).")
        case .signin, .busy:
            lines.append("Some records in your account. Sign in here and choose Delete account again.")
        case nil: break
        }
        if let spaces = left.spaces {
            lines.append("\(spaces == .known ? "Your private spaces" : "Any private spaces you have"): they couldn’t be reached. "
                + "Sign in here later and choose Delete account again.")
        }
        if !left.other.isEmpty {
            lines.append("Records from an early version, which this app can’t delete: \(left.other.joined(separator: ", ")).")
        }
        return lines
    }

    // MARK: Elsewhere (§13.6)

    /// How long `heard` and `emptied` stay: two sentences, said once.
    static let heardTTL: Duration = .milliseconds(8000)

    /// Another device deleted the account: `unsent` went with this one's queue.
    public static func heard(handle: String?, unsent: Int, locale: Locale) -> String {
        let who = handle.flatMap(AccountList.named) == nil ? "This account’s" : "\(label(handle))’s"
        let gone = "\(who) \(app) data was deleted, so it’s signed out and cleared here."
        guard unsent > 0 else { return gone }
        return "\(gone) \(amount(unsent, "change that was", "changes that were", locale)) never sent \(unsent == 1 ? "is" : "are") gone."
    }

    /// The first drain after a sign-in found the account emptied.
    public static func emptied(_ unsent: Int, locale: Locale) -> String {
        "This account’s \(app) data was deleted, so \(amount(unsent, "change", "changes", locale)) waiting here "
            + "\(unsent == 1 ? "wasn’t" : "weren’t") sent."
    }

    public static let accountsRow = "Deleting isn’t finished"
    public static let welcomeRow = "Deleting isn’t finished. Sign in to go on."
    /// What Siri, a widget or the Shortcuts app hears meanwhile.
    public static let meanwhile = "You’re deleting this account’s data."

    /// Forget's first press, when it would lose something (§8).
    public static func forgetUnsent(_ account: AccountEntry?, count: Int, locale: Locale) -> String {
        "\(AccountList.accountLabel(account)) has \(amount(count, "change that was", "changes that were", locale)) never sent. "
            + "Forget it again to lose \(count == 1 ? "it" : "them")."
    }

    public static func forgetDeleting(_ account: AccountEntry?) -> String {
        "Deleting \(AccountList.accountLabel(account)) isn’t finished. Forget it again to leave the rest in the account."
    }

    /// Why a Forget did nothing yet; nil when it did, or there was nothing to
    /// forget.
    public static func forget(_ answer: ForgetAnswer, _ account: AccountEntry?, locale: Locale) -> String? {
        switch answer {
        case .forgotten, .refused: nil
        case .unsent(let count): forgetUnsent(account, count: count, locale: locale)
        case .deleting: forgetDeleting(account)
        case .stuck: halt(.device, host: nil, tries: 0, locale: locale)
        }
    }

    // MARK: Pieces

    private static func num(_ n: Int, _ locale: Locale) -> String { JSFormat.formatNum(Double(n), locale: locale) }

    private static func amount(_ n: Int, _ one: String, _ many: String, _ locale: Locale) -> String {
        "\(num(n, locale)) \(n == 1 ? one : many)"
    }

    private static func label(_ handle: String?) -> String { handle.flatMap(AccountList.named).map { "@\($0)" } ?? "this account" }
    private static func start(_ host: String?) -> String { host ?? "Your host" }
    private static func middle(_ host: String?) -> String { host ?? "your host" }

    /// "3 March", with the year when it isn't this one.
    private static func day(_ date: Date, now: Date, locale: Locale, cal: JSCalendar) -> String {
        let sameYear = cal.parts(of: now).year == cal.parts(of: date).year
        return DateWords(locale: locale, cal: cal).string(date, sameYear ? .dayMonthLong : .dayMonthLongYear)
    }
}
