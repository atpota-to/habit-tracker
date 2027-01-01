// A preview launch (docs/ios/README.md A4.3): from the arguments, everything
// the app is made of but the app. The real store, services and models run
// over it unchanged: the records are in memory, writes land there, and no
// request leaves the device. `Tracker/App/Preview/` builds an `AppContainer`
// from one; `-fixture evening:3 -route /trackers -social` is a whole state.
//
// The fixtures are written from the web harness's own
// (`ios/Tools/preview-fixtures.mjs`), so a screen can be laid beside its shot
// of the same variant, route and moment.

#if DEBUG
import Foundation

public struct PreviewWorld: Sendable {
    public let arguments: PreviewArguments
    /// Where to go, a shortcut already looked up; nil: Home.
    public let route: String?
    /// The moment, always the same one.
    public let clock: FixedStoreClock
    /// Keys of what is made here, from that moment on.
    public let ids: any IDSource
    /// Addresses on hosts that don't exist, which `transport` answers; no
    /// AppView without `-social`.
    public let config: AppConfig
    /// Under every service that makes a request, a picture's too.
    public let transport: any HTTPTransport
    /// `TrackerStore`'s, over the same records.
    public let services: PreviewStoreServices
    public let tokens: InMemorySessionTokenStore
    public let authenticator: PreviewAuthenticator
    /// What this device keeps: check-in times, Later, when the notifications
    /// were read.
    public let kv: any KeyValueStore
    /// The store's folder, a new one, with the saved snapshot in it.
    public let files: StoreFiles
    /// What the last launch saved; nil on a device that has saved nothing.
    public let snapshot: StoreSnapshot?
    /// The account signed in; nil signed out.
    public let did: String?
    public let handle: String
    public let displayName: String
    @MainActor public let connectivity: PreviewConnectivity

    let host: PreviewHost
    /// With `-groups`, as they began.
    let groups: PreviewGroups?

    /// - Parameters:
    ///   - timeZone: where the app runs: a fixture's evening is an evening there.
    ///   - file: one of the bundled files by its whole name (`fixture-default.json`).
    public init(_ arguments: PreviewArguments, timeZone: TimeZone = .current, file: (String) throws -> Data) throws {
        try self.init(arguments, timeZone: timeZone) { name in
            guard let json = try TrackerJSON.decode(file(name)).objectValue else { throw PreviewArgumentError("\(name) is no fixture") }
            return json
        }
    }

    /// From files already read.
    init(_ arguments: PreviewArguments, timeZone: TimeZone, json: PreviewRecordsAt.Reader) throws {
        self.arguments = arguments
        let cal = JSCalendar(timeZone: timeZone)
        // Whoever's link it was is somebody, `-social` or not.
        let withPeople = arguments.social || arguments.signedOut || arguments.referral != nil || arguments.accounts
        let records = try PreviewRecordsAt(variant: arguments.variant, spaces: arguments.spaces, now: arguments.now, cal: cal,
                                           withPeople: withPeople, withGroups: arguments.groups, read: json)
        guard let now = PreviewRecordsAt.moment(arguments.now ?? records.built, cal: cal) else {
            throw PreviewArgumentError("-now \(arguments.now ?? ""): not a date-time")
        }
        guard let shown = PreviewRecordsAt.moment(arguments.clock ?? arguments.now ?? records.built, cal: cal) else {
            throw PreviewArgumentError("-clock \(arguments.clock ?? ""): not a date-time")
        }
        let owner = records.owner
        did = arguments.signedOut ? nil : owner.did
        handle = owner.handle
        displayName = owner.displayName

        // Signed out there is no account to keep a choice, so it is the device's.
        let units = arguments.units
        let ofDevice = units.map { $0.device || arguments.signedOut } ?? false
        clock = FixedStoreClock(now: shown, timeZone: timeZone, locale: Locale(identifier: arguments.region ?? (ofDevice && units?.system == .imperial ? "en_US" : "en_GB")))
        ids = PreviewIDSource(now: shown)

        // The records, and what goes wrong with them.
        let routes = PreviewRoutes(records: records, servesSpaces: arguments.spaces.isServed)
        route = try arguments.route.map(routes.path)
        var account = records.account
        if arguments.social { account.apply(drop: [], put: records.own) }
        if let units, !ofDevice {
            account = account.mapRows { row in
                guard row.collection == TrackerCollection.preferences.nsid else { return row }
                var row = row
                row.value["units"] = .string(units.system.rawValue)
                return row
            }
        }
        var faults = PreviewHost.Faults(account: owner.did, firstLoad: arguments.firstLoad, booting: arguments.booting,
                                         bskyProfile: arguments.bskyLookup)
        if let failure = arguments.host {
            guard let people = records.directory else { throw PreviewArgumentError("-pds needs -social or -fixture signed-out") }
            faults.people = failure.mode
            faults.method = failure.method
            faults.person = try failure.who.map { who in
                if routes.isOwner(who) { return owner.did }
                return try Self.person(who, in: people, "-pds", others: ["alex"]).did
            }
        }
        faults.groups = arguments.groupReads
        faults.deletion = PreviewDeletion(state: arguments.deletes, billing: Self.billing(arguments.stripe))
        let kept = arguments.keep.map(PreviewKept.init), gone = kept?.gone ?? []
        let host = PreviewHost(faults: faults, ids: ids, kept: kept)
        host.seed(account.repos.filter { arguments.spaces.isServed || $0.space == nil }.flatMap { $0.collections.flatMap(\.rows) }
            .filter { gone.isEmpty || !gone.contains($0.uri) })
        host.seed(records.people.rows)
        if arguments.bskyProfile {
            // No picture: a preview serves no image.
            let collection = "app.bsky.actor.profile"
            host.seed([PreviewRow(did: owner.did, collection: collection, rkey: singletonRkey, value: [
                "$type": .string(collection), "displayName": .string(owner.displayName),
                "description": "Runner, lifter, slow gardener.", "createdAt": "2025-03-02T09:00:00.000Z",
            ])])
        }
        if arguments.spaces.isServed { host.open(records.spaces, members: records.members) }
        var groupHost: PreviewGroupHost?
        if let groups = records.groups {
            host.seed(groups.repos.rows)
            host.open(groups.spaces, members: [:])
            groupHost = PreviewGroupHost(groups, over: host, clock: clock, owner: owner.did, session: arguments.groupSession)
        }
        self.host = host
        self.groups = records.groups
        connectivity = PreviewConnectivity(host)

        // The network over them.
        let catalogues = PreviewCatalogues(json: try json("fixture-catalogues.json"))
        var appView: PreviewTransport.Later<PreviewAppView>?
        var moderation: PreviewModeration?
        if arguments.social, let people = records.directory {
            let repos = account.repos + records.people.repos
                + Self.referred(arguments.referrals, by: owner.did, among: people, now: now, cal: cal)
            // What moderators have done, and the queue (`-moderator`, `-moderated`).
            if arguments.moderator || arguments.moderated != nil {
                let marks = try PreviewModeration.marks(arguments.moderated).map { mark -> (mark: PreviewModeration.Mark, subject: PreviewModeration.Subject) in
                    guard mark.action == "hide" else {
                        return (mark, PreviewModeration.Subject(type: ReportType.account.rawValue,
                                                                did: try Self.person(mark.arg, in: people, "-moderated").did))
                    }
                    guard let subject = PreviewModeration.record(at: try routes.path(mark.shortcut)) else {
                        throw PreviewArgumentError("-moderated: \"\(mark.shortcut)\" names no record (hide:detail:Mira/Run, hide:activity:Mira, hide:challenge:<Name>)")
                    }
                    return (mark, subject)
                }
                moderation = PreviewModeration(marks: marks, moderator: arguments.moderator, me: owner.did, people: people, repos: repos,
                                               now: now, clock: clock)
            }
            appView = PreviewTransport.Later { [moderation] in
                PreviewAppView(repos: repos, me: owner.did, now: now, people: people, supporters: records.supporters,
                               exempt: records.exempt, declarations: records.groups?.declarations ?? [], columns: catalogues.columns,
                               mode: arguments.appView, moderation: moderation)
            }
        }
        transport = PreviewTransport(host: host, account: owner, servesSpaces: arguments.spaces.isServed, people: records.directory,
                                     members: (arguments.spaces.isServed ? records.group : []) + (records.groups?.people ?? []), groups: groupHost,
                                     appView: appView, moderation: moderation, catalogues: catalogues, stripe: arguments.stripe,
                                     limits: arguments.limits, terms: arguments.terms, email: arguments.email)
        config = AppConfig(backendURL: URL(string: PreviewTransport.backend), supabaseURL: arguments.social ? URL(string: PreviewTransport.appView) : nil,
                           supabaseAnonKey: arguments.social ? "preview-harness-anon-key" : nil, webAppURL: URL(string: PreviewTransport.webApp),
                           oauthCallbackURL: AppConfig.defaultOAuthCallback,
                           privacyPolicyURL: URL(string: PreviewTransport.webApp + LegalPage.privacy.path))
        var handles = Dictionary((records.directory?.all ?? []).map { ($0.handle, $0.did) }, uniquingKeysWith: { first, _ in first })
        handles[owner.handle] = owner.did
        services = PreviewStoreServices(host: host, clock: clock, handles: handles) { [appView] dids in appView?.get().accountsHere(dids) }
        authenticator = PreviewAuthenticator()

        // The device.
        let shareKey = "tracker-share-\(owner.did)"
        let fresh: any KeyValueStore = kept?.kv ?? (MemoryKeyValueStore() as any KeyValueStore)
        let kv: any KeyValueStore = arguments.deletes == .device ? PreviewStubbornStore(kv: fresh, key: shareKey) : fresh
        self.kv = kv
        files = StoreFiles(root: FileManager.default.temporaryDirectory.appendingPathComponent("preview-\(UUID().uuidString)", isDirectory: true))
        let others = arguments.accounts ? try Self.accounts(owner, records.directory, now: now, signedIn: !arguments.signedOut) : (list: [], tokens: [:])
        AccountList.writeAccounts(kv, others.list)
        guard !arguments.signedOut else {
            tokens = InMemorySessionTokenStore()
            snapshot = nil
            return
        }
        tokens = InMemorySessionTokenStore(tokens: others.tokens.merging([owner.did: PreviewTransport.sessionToken]) { $1 }, active: owner.did)
        kv.setString("1", forKey: "tracker-had-session")
        if let who = arguments.referral, let people = records.directory {
            let person = try Self.person(who, in: people, "-referral")
            kv.setString(who.hasPrefix("did:") ? person.did : person.handle, forKey: ReferralService.pendingRefKey)
        }
        if kept?.isOn == false { kept?.setGone([]) }
        if arguments.deletes == .device { kv.setString("{}", forKey: shareKey) }
        if arguments.deleting, !DeletionFlags(kv: kv).isFlagged(owner.did) {
            // It had come some way when the app was closed.
            _ = DeletionFlags(kv: kv).begin(owner.did, DeletionFlag(
                handle: owner.handle, deleted: Self.goneBefore, total: Self.goneBefore + account.repos.filter { $0.did == owner.did && $0.space == nil }
                    .flatMap(\.collections).filter { AccountDeletion.isOurs($0.nsid) }.reduce(0) { $0 + $1.rows.count },
                spaces: arguments.spaces.isServed ? records.spaces.map(\.uri) : [], billing: faults.deletion.billing))
        }
        for (part, key) in [("settings", CheckinDeviceStore.settingsKey(did: owner.did)), ("later", CheckinDeviceStore.laterKey(did: owner.did))] {
            guard let held = records.device[part], held.objectValue?.isEmpty == false else { continue }
            kv.setString(OrderedJSON(held).stringify(), forKey: key)
        }
        let unread = arguments.social && (arguments.unread || route?.hasPrefix("/notifications") == true)
        let seen = unread ? records.notificationsSeen ?? now : now
        kv.setString(jsNumberString(Double(JSEpoch.ms(seen))), forKey: NotificationStore.seenKey(did: owner.did))

        // A first load is a device that has saved nothing.
        guard !arguments.cold, arguments.firstLoad == nil else {
            snapshot = nil
            return
        }
        SpaceStore.remember(arguments.spaces.isServed ? (records.spaces + (records.groups?.spaces ?? [])).map(\.uri) : nil, of: owner.did, in: kv)
        let saved = Self.snapshot(of: account, did: owner.did, spaces: arguments.spaces, kept: records.keptParts, personal: records.spaces)
        snapshot = saved
        let at = files.snapshot(did: owner.did)
        try FileManager.default.createDirectory(at: at.deletingLastPathComponent(), withIntermediateDirectories: true)
        try TrackerJSON.encoder.encode(saved).write(to: at, options: .atomic)
    }

    /// Records `-deleting`'s deletion had taken before the app was closed.
    private static let goneBefore = 640

    /// What `-stripe` has the backend say goes on being billed (§9.2).
    private static func billing(_ stripe: PreviewArguments.Stripe?) -> [SupportBill] {
        switch stripe {
        case .supporter: [SupportBill(provider: "stripe", renews: true, until: "2026-12-01T00:00:00.000Z")]
        case .appstore: [SupportBill(provider: "apple", renews: true, until: "2027-07-01T00:00:00.000Z")]
        case .off, .configured, nil: []
        }
    }

    /// `shoot.mjs#deviceAccounts`: the account itself, now; Mira yesterday,
    /// still signed in with her own token; Jonas nine days ago, signed out.
    private static func accounts(_ owner: PreviewTransport.Account, _ people: PreviewPeople?, now: Date, signedIn: Bool) throws
        -> (list: [AccountEntry], tokens: [String: String]) {
        guard let people else { return ([], [:]) }
        let mira = try person("mira", in: people, "-accounts"), jonas = try person("jonas", in: people, "-accounts")
        let at = Double(JSEpoch.ms(now)), day = Double(JSEpoch.msPerDay)
        let list = [
            AccountEntry(did: owner.did, handle: owner.handle, displayName: owner.displayName, lastUsed: at, signedOut: signedIn ? nil : true),
            AccountEntry(did: mira.did, handle: mira.handle, displayName: mira.displayName, lastUsed: at - day),
            AccountEntry(did: jonas.did, handle: jonas.handle, displayName: jonas.displayName, lastUsed: at - 9 * day, signedOut: true),
        ]
        return (list, signedIn ? [mira.did: PreviewTransport.token(of: mira)] : [:])
    }

    /// `socialFixture.mjs`' `--referrals`: that many of the crowd, past every
    /// other use of it, joined through the account's link days back.
    private static func referred(_ count: Int, by did: String, among people: PreviewPeople, now: Date, cal: JSCalendar) -> [PreviewRepos.Repo] {
        let collection = TrackerCollection.referral.nsid
        return people.all.lazy.filter(\.isCrowd).dropFirst(1150).prefix(count).enumerated().map { k, person in
            let at = ISOTime.string(JSEpoch.date(ms: JSEpoch.ms(now) - (3 + k % 40) * 86_400_000))
            let value: JSONObject = ["$type": .string(collection), "referrer": .string(did), "via": "link", "createdAt": .string(at)]
            return PreviewRepos.Repo(did: person.did, collections: [
                .init(nsid: collection, rows: [PreviewRow(did: person.did, collection: collection, rkey: singletonRkey, value: value)]),
            ])
        }
    }

    /// One of the people, by a flag's word for them.
    private static func person(_ who: String, in people: PreviewPeople, _ flag: String, others: [String] = []) throws -> PreviewPerson {
        if let person = people.named(who) { return person }
        let known = others + people.all.filter { !$0.isCrowd && !$0.isYou && !$0.isBlocked }.map(\.key)
        throw PreviewArgumentError("\(flag) \(who): not one of the fixture people (\(known.joined(separator: ", ")); a name, handle or DID works too)")
    }

    // MARK: The snapshot

    /// What the store saves once it has read all of `repos`: the public
    /// records, and the private parts as far as this device has read them.
    private static func snapshot(of repos: PreviewRepos, did: String, spaces: PreviewArguments.Spaces, kept: Set<String>,
                                 personal: [PreviewHost.Space]) -> StoreSnapshot {
        let mine = repos.repo(did)
        func records(_ rows: [PreviewRow]) -> [RepoRecord] {
            rows.map { RepoRecord(uri: $0.uri, rkey: $0.rkey, cid: PreviewHost.cid($0.uri), collection: $0.collection, space: $0.space, value: $0.value) }
        }
        func held(_ collection: TrackerCollection) -> [RepoRecord] { records(mine?[collection.nsid] ?? []) }
        let space = personal.first { $0.type == SpaceType.personal.nsid }?.uri
        func parts(_ collection: TrackerCollection) -> [RepoRecord] {
            guard spaces.isServed || kept.contains(collection.nsid) else { return [] }
            return records(repos.repo(did, space: space)?[collection.nsid] ?? [])
        }

        var slices = RecordSlices()
        slices.trackers = Substrate.order.flatMap { held($0.collection) }.newestFirst()
        slices.entryParts = parts(.entryPart)
        slices.folderParts = parts(.folderPart)
        slices.entriesByTracker = held(.entry).byTracker { $0.value }.mapValues { $0.inEntryOrder() }
        if !slices.entryParts.isEmpty {
            slices.entriesByTracker = FieldPrivacy.joinEntryParts(slices.entriesByTracker, parts: slices.entryParts, did: did, trackers: slices.trackers)
        }
        for slice in ListSlice.allCases where slice != .entryParts && slice != .folderParts {
            slices[slice] = slice == .checkinRecords ? held(slice.collection).inOccurrenceOrder() : held(slice.collection).newestFirst()
        }
        for slice in SingletonSlice.allCases {
            slices[slice] = held(slice.collection).first
        }
        let running = held(.timer).first.flatMap { ClockResolution.clock(from: $0.value) }
        return StoreSnapshot(slices, runningTimer: running, known: Set(SingletonSlice.allCases))
    }

    // MARK: As it runs

    /// `-offline`: the network goes once the account's first load is over: in, as
    /// a device's does, or failed (`-first-load fail`), or so long after that,
    /// or once `told` has returned. Returns at once without it.
    @MainActor public func follow(_ store: TrackerStore, told: () async -> Void = {}) async {
        if arguments.deletes == .offline {
            // It goes with one of the deletion's own requests.
            while !host.isOffline { guard (try? await Task.sleep(for: .milliseconds(20))) != nil else { return } }
        } else {
            guard arguments.offline else { return }
            while did != nil, store.loadedAt == nil, store.status != .error {
                guard (try? await Task.sleep(for: .milliseconds(20))) != nil else { return }
            }
            guard (try? await Task.sleep(for: .seconds(arguments.offlineAfter))) != nil else { return }
            if arguments.offlineWhenTold { await told() }
            guard !Task.isCancelled else { return }
            host.goOffline()
        }
        connectivity.isOnline = false
        store.sync.set(online: false)
        store.connectivityChanged(online: false)
    }
}

/// `navigator.onLine`, for a preview.
@MainActor public final class PreviewConnectivity: ConnectivityProvider {
    private let host: PreviewHost
    private var isOn = true

    /// Never true once a request has met no network, as on a device: the
    /// deletion asks this as soon as one fails.
    public internal(set) var isOnline: Bool {
        get { isOn && !host.isOffline }
        set { isOn = newValue }
    }

    nonisolated init(_ host: PreviewHost) { self.host = host }
}
#endif
