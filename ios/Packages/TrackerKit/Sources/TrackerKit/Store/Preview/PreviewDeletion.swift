// Deleting the sample account's data (docs/design/account-deletion.md §13.3
// to §13.5): a preview launch can stand in any state of it, each reached the
// way a person reaches it, over a host and a backend that answer as that state
// needs. It deletes from the fixture's own records, in memory.
//
//   -deleting [<state>]   its deletion had begun when the app last closed: it
//                         asks, or with a state goes on at once and stands there
//   -deletes <state>      a deletion begun by hand comes to that state
//   -keep <new|on>        this device's values, and which records are gone,
//                         are kept for a launch with `-keep on`

#if DEBUG
import Foundation

/// A state a deletion can be seen in.
public enum DeletionSample: String, Sendable, CaseIterable {
    case records, spaces, server, offline, limit
    case silent, refused, deactivated, barred, scope, signedOut = "signed-out", busy, noSpaces = "no-spaces", noServer = "no-server"
    /// Something is still on this device.
    case device
    case done
    /// Done, with records the host refused left in the account.
    case left

    /// Which of them are about private spaces: the launch then has some.
    var needsSpaces: Bool { self == .spaces || self == .noSpaces }
}

extension PreviewArguments {
    public enum Keep: String, Sendable, CaseIterable { case new, on }
}

/// How the sample account's host and backend act while its data goes.
struct PreviewDeletion: Sendable {
    /// The most its host will ever let go of, in `refused` and `left`.
    static let refusals = 3
    static let limited = RateLimit(limit: 5000, remaining: 120, resetIn: 4200)

    var state: DeletionSample?
    /// What the App Store or Stripe goes on billing, as the backend says it.
    var billing: [SupportBill] = []

    /// How one request ends.
    enum Answer: Sendable, Equatable {
        case works(RateLimit? = nil)
        case never
        case fails(status: Int, code: String, base: Bool = false)
        /// It works, and the connection goes with it.
        case goes
    }

    /// `applyWrites`: `gone` records are gone already.
    func batch(gone: Int) -> Answer {
        switch state {
        case .records where gone > 0: .never
        case .offline where gone > 0: .goes
        case .limit where gone > 0: .works(Self.limited)
        case .deactivated where gone > 0: .fails(status: 400, code: "RepoDeactivated")
        case .barred where gone > 0: .fails(status: 400, code: "RepoTakendown")
        case .scope: .fails(status: 403, code: "SCOPE_MISSING", base: true)
        case .signedOut where gone > 0: .fails(status: 401, code: "OAUTH_SESSION_MISSING")
        default: .works()
        }
    }

    /// `listRecords` and `describeRepo`, once some are gone.
    func read(gone: Int) -> Answer { state == .silent && gone > 0 ? .fails(status: 502, code: "UpstreamFailure") : .works() }

    /// `listSpaces`, once the deletion is under way.
    func spaces(gone: Int) -> Answer {
        switch state {
        case .spaces where gone > 0: .never
        case .noSpaces where gone > 0: .fails(status: 502, code: "UpstreamFailure")
        default: .works()
        }
    }

    /// `POST /account/delete`, with nothing of the app's left at the host.
    var server: Answer {
        switch state {
        case .server: .never
        case .noServer: .fails(status: 500, code: "SERVER_DELETE_FAILED")
        default: .works()
        }
    }

    /// Whether the host never lets go of this record: the first few it is asked about.
    var refuses: Bool { state == .refused || state == .left }
}

/// What a launch finds of one before it, and leaves for one after it.
struct PreviewKept: Sendable {
    static let goneKey = "preview-gone"

    let kv: any KeyValueStore

    /// `new` starts over.
    init(_ keep: PreviewArguments.Keep) {
        kv = UserDefaultsKeyValueStore(suiteName: "preview.kept")
        if keep == .new { kv.removeAll(withPrefix: "") }
    }

    /// Whether another launch was here.
    var isOn: Bool { kv.string(forKey: Self.goneKey) != nil }

    var gone: Set<String> { Set((kv.string(forKey: Self.goneKey) ?? "").split(separator: "\n").map(String.init)) }
    func setGone(_ uris: Set<String>) { kv.setString(uris.sorted().joined(separator: "\n"), forKey: Self.goneKey) }
}

/// A device that won't let go of one value, for `-deleting device`.
struct PreviewStubbornStore: KeyValueStore {
    let kv: any KeyValueStore
    let key: String

    func string(forKey key: String) -> String? { kv.string(forKey: key) }
    func data(forKey key: String) -> Data? { kv.data(forKey: key) }
    func setString(_ value: String?, forKey key: String) { if key != self.key || value != nil { kv.setString(value, forKey: key) } }
    func setData(_ value: Data?, forKey key: String) { if key != self.key || value != nil { kv.setData(value, forKey: key) } }
    func removeAll(withPrefix prefix: String) { for key in kv.keys(withPrefix: prefix) where key != self.key { kv.setString(nil, forKey: key) } }
    func keys(withPrefix prefix: String) -> [String] { kv.keys(withPrefix: prefix) }
}
#endif
