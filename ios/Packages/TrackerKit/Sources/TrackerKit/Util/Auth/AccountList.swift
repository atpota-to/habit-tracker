// Util/Auth/AccountList.swift (owner 03, C-196; docs/ios/port/03-services.md
// §3.4, §2.2a; `src/utils/accounts.js`): the accounts this device has signed
// in with, one entry per DID, newest first, and the words about them. Pure:
// `BFFClient` keeps the list in the app's `KeyValueStore`, public fields only
// (a handle, a name, an avatar's address), in the web's JSON.
//
// `signedOut` marks one whose session was ended here or refused by the
// backend: it stays listed, so signing back in is one press, until it is
// forgotten. Whether an account is signed in now is whether its token is
// held, never that mark alone.

import Foundation

/// One entry of `tracker-accounts`.
public struct AccountEntry: Codable, Sendable, Hashable {
    public var did: String
    public var handle: String?
    public var displayName: String?
    public var avatar: String?
    /// Epoch milliseconds; 0 when unknown.
    public var lastUsed: Double
    /// Written only as true.
    public var signedOut: Bool?

    public init(did: String, handle: String? = nil, displayName: String? = nil, avatar: String? = nil,
                lastUsed: Double = 0, signedOut: Bool? = nil) {
        self.did = did
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
        self.lastUsed = lastUsed
        self.signedOut = signedOut
    }

    /// A saved entry as it is, before `AccountList` cleans it; nil for
    /// anything without a DID.
    init?(json: JSONValue) {
        guard let o = json.objectValue, let did = o["did"]?.stringValue else { return nil }
        self.init(did: did, handle: o["handle"]?.stringValue, displayName: o["displayName"]?.stringValue,
                  avatar: o["avatar"]?.stringValue, lastUsed: o["lastUsed"]?.doubleValue ?? 0,
                  signedOut: o["signedOut"] == .bool(true) ? true : nil)
    }

    public init(from decoder: any Decoder) throws {
        guard let entry = AccountEntry(json: try JSONValue(from: decoder)) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "An account without a DID"))
        }
        self = entry
    }

    public func encode(to encoder: any Encoder) throws {
        try json.json.encode(to: encoder)
    }

    /// The web's JSON: a missing field is `null`, the mark only when set.
    var json: OrderedJSON {
        func text(_ value: String?) -> OrderedJSON { value.map(OrderedJSON.string) ?? .null }
        var members: [OrderedJSON.Member] = [
            .init("did", .string(did)), .init("handle", text(handle)), .init("displayName", text(displayName)),
            .init("avatar", text(avatar)), .init("lastUsed", .double(lastUsed)),
        ]
        if signedOut == true { members.append(.init("signedOut", .bool(true))) }
        return .object(members)
    }
}

/// An account of `BFFClient.accounts()`.
public struct DeviceAccount: Sendable, Hashable, Identifiable {
    public var entry: AccountEntry
    /// Its token is held here and it isn't marked signed out: a switch away.
    public var signedIn: Bool
    /// The account the app is in.
    public var active: Bool
    public var id: String { entry.did }

    public init(entry: AccountEntry, signedIn: Bool, active: Bool) {
        self.entry = entry
        self.signedIn = signedIn
        self.active = active
    }
}

public enum AccountList {
    /// `ACCOUNTS_KEY`.
    public static let key = "tracker-accounts"
    /// More than this many on one device is unusual; the oldest signed-out go first.
    private static let keep = 12

    // MARK: The list

    /// Newest first, one per DID, malformed entries dropped.
    public static func sortAccounts(_ list: [AccountEntry]) -> [AccountEntry] {
        sorted(list, entry: { $0 }, with: { $1 })
    }

    /// The saved list, newest first; bad JSON or anything but an array is none.
    public static func readAccounts(_ kv: any KeyValueStore) -> [AccountEntry] {
        guard let raw = kv.string(forKey: key), let saved = try? TrackerJSON.decode(Data(raw.utf8)),
              let entries = saved.arrayValue else { return [] }
        return sortAccounts(entries.compactMap(AccountEntry.init(json:)))
    }

    /// Writes the list; an empty one removes the key.
    public static func writeAccounts(_ kv: any KeyValueStore, _ list: [AccountEntry]) {
        let kept = sortAccounts(list)
        kv.setString(kept.isEmpty ? nil : OrderedJSON.array(kept.map(\.json)).stringify(), forKey: key)
    }

    /// The list with `who` signed in at `now` (epoch ms): added, or its
    /// fields refreshed (one the session lacks keeps what was saved), no
    /// longer signed out.
    public static func rememberAccount(_ list: [AccountEntry], _ who: BFFSessionInfo, now: Double) -> [AccountEntry] {
        let saved = sortAccounts(list)
        guard isDid(who.did) else { return saved }
        let old = saved.first { $0.did == who.did }
        let next = AccountEntry(did: who.did, handle: text(who.handle) != nil && !isDid(who.handle) ? who.handle : old?.handle,
                                displayName: text(who.displayName) ?? old?.displayName,
                                avatar: text(who.avatar) ?? old?.avatar, lastUsed: now)
        var rest = saved.filter { $0.did != who.did }
        while rest.count + 1 > keep {
            rest.remove(at: rest.lastIndex { $0.signedOut == true } ?? rest.count - 1)
        }
        return sortAccounts([next] + rest)
    }

    /// The list with `did` marked signed out; one that isn't listed isn't added.
    public static func markSignedOut(_ list: [AccountEntry], _ did: String) -> [AccountEntry] {
        sortAccounts(list).map { e in
            var e = e
            if e.did == did { e.signedOut = true }
            return e
        }
    }

    public static func forgetAccountEntry(_ list: [AccountEntry], _ did: String) -> [AccountEntry] {
        sortAccounts(list).filter { $0.did != did }
    }

    /// Fresher public fields merged in, keeping `lastUsed` and `signedOut`.
    public static func refreshAccounts(_ list: [AccountEntry], _ profiles: [String: AccountProfile]) -> [AccountEntry] {
        func first(_ new: String?, _ old: String?) -> String? { (new ?? "").isEmpty ? old : new }
        return sortAccounts(list).compactMap { e in
            guard let p = profiles[e.did] else { return e }
            return clean(AccountEntry(did: e.did, handle: first(p.handle, e.handle),
                                      displayName: first(p.displayName, e.displayName),
                                      avatar: first(p.avatar, e.avatar), lastUsed: e.lastUsed, signedOut: e.signedOut))
        }
    }

    /// Is an entry missing a face or a handle worth a public read?
    public static func needsRefresh(_ entry: AccountEntry) -> Bool {
        (entry.handle ?? "").isEmpty || (entry.avatar ?? "").isEmpty
    }

    /// The account you're in, the others signed in here and the signed-out
    /// ones, each newest first. `refused`: a session check said it ended.
    public static func partitionAccounts(_ list: [DeviceAccount], activeDid: String?, tokens: Set<String>,
                                         refused: Set<String> = [])
        -> (current: DeviceAccount?, others: [DeviceAccount], signedOut: [DeviceAccount]) {
        var current: DeviceAccount?
        var others: [DeviceAccount] = []
        var signedOut: [DeviceAccount] = []
        for a in sorted(list) {
            if a.entry.did == activeDid {
                current = a
            } else if tokens.contains(a.entry.did), !refused.contains(a.entry.did), a.entry.signedOut != true {
                others.append(a)
            } else {
                signedOut.append(a)
            }
        }
        return (current, others, signedOut)
    }

    /// Who you carry on as after signing out of `did`: the newest other account signed in here.
    public static func nextAccountAfter(_ list: [DeviceAccount], _ did: String?, _ tokens: Set<String>) -> DeviceAccount? {
        sorted(list).first { $0.entry.did != did && tokens.contains($0.entry.did) && $0.entry.signedOut != true }
    }

    // MARK: Words

    /// A row's name: the display name, else the handle, else the DID.
    public static func accountName(_ entry: AccountEntry?) -> String {
        if let name = named(entry?.displayName) { return name }
        return named(entry?.handle) ?? entry?.did ?? ""
    }

    /// `@handle`, else the DID.
    public static func accountHandle(_ entry: AccountEntry?) -> String {
        named(entry?.handle).map { "@\($0)" } ?? entry?.did ?? ""
    }

    /// `@handle`, else the name: how a sentence names an account.
    public static func accountLabel(_ entry: AccountEntry?) -> String {
        named(entry?.handle).map { "@\($0)" } ?? accountName(entry)
    }

    /// When this device last used the account, `here yesterday`; `""` when unknown.
    public static func lastHereWords(_ lastUsed: Double, _ now: Date, cal: JSCalendar) -> String {
        guard lastUsed.isFinite, lastUsed != 0 else { return "" }
        let today = Double(JSEpoch.ms(cal.startOfDay(now)))
        let days = max(0, ((today - lastUsed) / Double(JSEpoch.msPerDay)).rounded(.up))
        // JS `Math.round`: a half goes up.
        func round(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
        switch days {
        case 0: return "here today"
        case 1: return "here yesterday"
        case ..<7: return "here \(Int(days)) days ago"
        case ..<30:
            let weeks = round(days / 7)
            return weeks == 1 ? "here a week ago" : "here \(weeks) weeks ago"
        case ..<365:
            let months = max(1, round(days / 30))
            return months == 1 ? "here a month ago" : "here \(months) months ago"
        default: return "here over a year ago"
        }
    }

    /// The line under an account's name: `@alex.bsky.social · here yesterday`.
    public static func accountMeta(_ entry: AccountEntry?, _ now: Date, cal: JSCalendar) -> String {
        [accountHandle(entry), lastHereWords(entry?.lastUsed ?? 0, now, cal: cal)].filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// The Accounts row's value: how many are signed in here, once there is more than one.
    public static func accountsRowValue(_ signedInCount: Int) -> String {
        signedInCount > 1 ? "\(signedInCount) signed in" : ""
    }

    /// Leaving with `pending` changes still queued. They stay on this device
    /// and sync `when`, but for the `unkept` of them its storage wouldn't take:
    /// those go with the app's memory, and `back` is what won't bring them
    /// back. `""` with none.
    static func pendingWords(_ pending: Int, unkept: Int, when: String, back: String) -> String {
        guard pending > 0 else { return "" }
        let lost = min(pending, max(0, unkept)), kept = pending - lost
        let waiting = kept > 0 ? kept : lost
        var out = [waiting == 1 ? "One change hasn’t synced yet." : "\(waiting) changes haven’t synced yet."]
        if kept > 0 { out.append(kept == 1 ? "It stays on this device and syncs \(when)." : "They stay on this device and sync \(when).") }
        if lost > 0 {
            let them = lost == 1 ? "it" : "them"
            let what = kept > 0 ? "\(lost == 1 ? "one" : "\(lost)") more" : them
            out.append("This device can’t keep \(what), and \(back) won’t bring \(them) back.")
        }
        return out.joined(separator: " ")
    }

    /// Switching away with changes still queued: they are kept for this
    /// account. `""` with none.
    public static func switchPendingWords(_ pending: Int, _ from: AccountEntry?, unkept: Int = 0) -> String {
        let who = from.map(accountLabel) ?? "this account"
        return pendingWords(pending, unkept: unkept, when: "when you’re back as \(who)", back: "coming back as \(who)")
    }

    /// Signing out while another account is signed in here; `""` without one.
    public static func carryOnWords(_ next: AccountEntry?) -> String {
        next.map { "You’ll carry on as \(accountLabel($0))." } ?? ""
    }

    // MARK: Cleaning

    static func isDid(_ value: String?) -> Bool {
        value?.utf8.starts(with: "did:".utf8) ?? false
    }

    /// Trimmed, or nil when nothing is left.
    private static func text(_ value: String?) -> String? {
        guard let t = value.map(JSText.trim), !t.isEmpty else { return nil }
        return t
    }

    /// A name or a handle worth printing: there, and not a DID.
    static func named(_ value: String?) -> String? {
        guard let value, !value.isEmpty, !isDid(value) else { return nil }
        return value
    }

    private static func clean(_ e: AccountEntry) -> AccountEntry? {
        guard isDid(e.did) else { return nil }
        return AccountEntry(did: e.did, handle: isDid(e.handle) || e.handle == "handle.invalid" ? nil : text(e.handle),
                            displayName: text(e.displayName), avatar: text(e.avatar),
                            lastUsed: e.lastUsed.isFinite ? e.lastUsed : 0, signedOut: e.signedOut == true ? true : nil)
    }

    private static func sorted(_ list: [DeviceAccount]) -> [DeviceAccount] {
        sorted(list, entry: \.entry, with: { DeviceAccount(entry: $1, signedIn: $0.signedIn, active: $0.active) })
    }

    /// `sortAccounts` over anything that holds an entry.
    private static func sorted<T>(_ list: [T], entry: (T) -> AccountEntry, with: (T, AccountEntry) -> T) -> [T] {
        var seen: Set<String> = []
        return list.compactMap { item in clean(entry(item)).map { with(item, $0) } }
            .stableSorted { entry($0).lastUsed > entry($1).lastUsed }
            .filter { seen.insert(entry($0).did).inserted }
    }
}
