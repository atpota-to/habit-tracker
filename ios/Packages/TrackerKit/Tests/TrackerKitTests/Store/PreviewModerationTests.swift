// A preview's moderation (docs/ios/port/28-moderation.md §9; `-moderator`,
// `-moderated`): the fake backend's queue and the fake index's rules
// (sql/038), asked by the app's own service as the app asks them. The web's
// fakes are `scripts/preview/moderation.mjs`; nothing here is hashed against
// them, so what these check is the rules, not parity.

import Foundation
import Testing
@testable import TrackerKit

@Suite(.enabled(if: PreviewRig.isInRepo, "the app's fixtures aren't here"))
struct PreviewModerationTests {
    private static let me = "did:plc:preview7harness7fixturez", mira = "did:plc:preview7friend7mira"
    private static let entries = "trackerapp_entry_records", trackers = "trackerapp_tracker_records"

    private struct Rig {
        let world: PreviewWorld
        let db: AppViewClient
        let service: ModerationService

        init(_ arguments: PreviewArguments) throws {
            world = try PreviewRig.world(arguments)
            let made = AppViewClient(config: world.config, transport: world.transport, sleep: { _ in })
            let db = try #require(made)
            self.db = db
            service = ModerationService(config: world.config, transport: world.transport, db: db) { _ in PreviewTransport.sessionToken }
        }

        /// A table or a view's rows, as the public key reads them.
        func rows(_ name: String, _ query: String = "select=*") async throws -> [JSONObject] {
            let url = try #require(URL(string: "\(PreviewTransport.appView)/rest/v1/\(name)?\(query)"))
            let answer = try await world.transport.send(HTTPRequest(method: .GET, url: url))
            return (try answer.json().arrayValue ?? []).compactMap(\.objectValue)
        }

        func dids(_ name: String, _ column: String = "did") async throws -> Set<String> {
            Set(try await rows(name).compactMap { $0[column]?.stringValue })
        }

        func capabilities() async throws -> JSONObject? {
            let url = try #require(URL(string: PreviewTransport.backend + "/oauth/session"))
            let answer = try await world.transport.send(HTTPRequest(method: .GET, url: url, headers: ["Authorization": "Bearer \(PreviewTransport.sessionToken)"]))
            return try answer.json().objectValue?["capabilities"]?.objectValue
        }
    }

    // MARK: The flags

    @Test func theFlagsBringTheIndex() throws {
        #expect(PreviewArguments(moderator: true).social && PreviewArguments(moderated: "stop:Mira").social)
        #expect(!PreviewArguments().social && !PreviewArguments().moderator && PreviewArguments().moderated == nil)
        let parsed = try #require(try PreviewArguments(launch: ["-fixture", "default", "-moderator", "-moderated", "limit:Mira,hide:detail:Mira/Run"]))
        #expect(throws: PreviewArgumentError.self) { try PreviewArguments(launch: ["-fixture", "default", "-moderated", "ban:Mira"]) }
        #expect(parsed.moderator && parsed.moderated == "limit:Mira,hide:detail:Mira/Run" && parsed.social)
        #expect(try PreviewModeration.marks("stop:Mira, hide:activity:Mira ,") == [
            .init(action: "stop", head: "person", arg: "Mira"), .init(action: "hide", head: "activity", arg: "Mira"),
        ])
        #expect(try PreviewModeration.marks(nil).isEmpty)
        for bad in ["nope", "stop", "ban:Mira", "hide:detail"] {
            #expect(throws: PreviewArgumentError.self) { try PreviewModeration.marks(bad) }
        }
        // A mark that names nobody, or no record, stops the launch with a reason.
        #expect(throws: PreviewArgumentError.self) { try PreviewRig.world(PreviewArguments(moderated: "stop:Nobody Atall")) }
        #expect(throws: PreviewArgumentError.self) { try PreviewRig.world(PreviewArguments(moderated: "hide:detail:Mira/No such tracker")) }
    }

    @Test func onlyTheSampleAccountWithTheFlagIsAModerator() async throws {
        let staff = try Rig(PreviewArguments(moderator: true)), other = try Rig(PreviewArguments(social: true))
        #expect(try await staff.capabilities()?["moderator"] == true)
        #expect(try await other.capabilities()?["moderator"] == false)
        // Without the flag the backend refuses, as the real one does anyone not on its list.
        await #expect(throws: XRPCError(status: 403, code: "not_moderator", message: "Not a moderator")) {
            try await other.service.loadQueue(as: Self.me)
        }
        // Marks alone make nobody a moderator.
        let marked = try Rig(PreviewArguments(moderated: "limit:Mira"))
        #expect(try await marked.capabilities()?["moderator"] == false)
        await #expect(throws: XRPCError.self) { try await marked.service.loadQueue(as: Self.me) }
    }

    // MARK: The queue

    @Test func aModeratorsQueueHoldsReportsThatOpen() async throws {
        let rig = try Rig(PreviewArguments(moderator: true))
        let queue = try await rig.service.loadQueue(as: Self.me)
        #expect(!queue.reports.isEmpty && queue.standing.isEmpty && queue.log.isEmpty)
        // Newest first, none about the account itself, and a record's has a line to show.
        #expect(queue.reports.map(\.at) == queue.reports.map(\.at).sorted(by: >))
        #expect(queue.reports.allSatisfy { $0.did != Self.me && $0.did?.isEmpty == false })
        let groups = Moderator.reportGroups(queue.reports)
        #expect(groups.count < queue.reports.count, "two people reported one check-in")
        for report in queue.reports where report.uri != nil { #expect(queue.excerpts[report.uri ?? ""] != nil) }
    }

    @Test func actingChangesTheQueueAndTheIndex() async throws {
        let rig = try Rig(PreviewArguments(moderator: true))
        let before = try await rig.service.loadQueue(as: Self.me)
        let report = try #require(before.reports.first { $0.uri != nil && $0.type == "entry" }), uri = try #require(report.uri)
        let owner = try #require(report.did)
        #expect(try await rig.rows(Self.entries).contains { $0["uri"]?.stringValue == uri })
        #expect(try await rig.service.loadModerated(dids: [owner], uris: [uri]) == .none)

        let subject = try #require(Moderator.moderationSubject(ReportTarget(type: "entry", did: owner, uri: uri)))
        let done = try await rig.service.moderate(as: Self.me, .act(action: "hide", subject: subject, note: nil))
        let action = try #require(done.action)
        #expect(!done.already && action.action == "hide" && action.uri == uri && action.by == Self.me && action.isLive)
        #expect(action.reports.values.reduce(0, +) == before.reports.filter { $0.uri == uri }.count)
        // Hidden for everyone: out of the index's rows, named by the probe, its reports answered.
        #expect(try await rig.rows(Self.entries).contains { $0["uri"]?.stringValue == uri } == false)
        #expect(try await rig.service.loadModerated(dids: [owner], uris: [uri]) == .init(dids: [], uris: [uri]))
        let after = try await rig.service.loadQueue(as: Self.me)
        #expect(after.standing.map(\.id) == [action.id] && after.log.map(\.id) == [action.id])
        #expect(after.reports.count == before.reports.count - action.reports.values.reduce(0, +))
        // Done twice, it is the one that stands.
        let again = try await rig.service.moderate(as: Self.me, .act(action: "hide", subject: subject, note: nil))
        #expect(again.already && again.action?.id == action.id)

        // Undone, with its reports put back.
        let lifted = try await rig.service.moderate(as: Self.me, .lift(id: Moderator.idJSON(action.id), reopen: true))
        #expect(lifted.action?.isLive == false && lifted.action?.liftedBy == Self.me)
        #expect(try await rig.rows(Self.entries).contains { $0["uri"]?.stringValue == uri })
        let back = try await rig.service.loadQueue(as: Self.me)
        #expect(back.reports.count == before.reports.count && back.standing.isEmpty && back.log.first?.isLive == false)
        #expect(try await rig.service.moderate(as: Self.me, .lift(id: Moderator.idJSON(action.id), reopen: false)).already)
    }

    @Test func theBackendsRefusals() async throws {
        let rig = try Rig(PreviewArguments(moderator: true))
        let mine = try #require(Moderator.moderationSubject(ReportTarget(type: "account", did: Self.me)))
        await #expect(throws: XRPCError(status: 400, code: "protected", message: "A moderator can’t be moderated here")) {
            try await rig.service.moderate(as: Self.me, .act(action: "stop", subject: mine, note: nil))
        }
        await #expect(throws: XRPCError(status: 404, code: "not_found", message: "No such action")) {
            try await rig.service.moderate(as: Self.me, .lift(id: 999, reopen: false))
        }
        let mira = try #require(Moderator.moderationSubject(ReportTarget(type: "account", did: Self.mira)))
        await #expect(throws: XRPCError(status: 400, code: "invalid", message: "Unknown action")) {
            try await rig.service.moderate(as: Self.me, .act(action: "ban", subject: mira, note: nil))
        }
    }

    // MARK: The index

    @Test func aStoppedAccountIsInNothing() async throws {
        let plain = try Rig(PreviewArguments(social: true)), rig = try Rig(PreviewArguments(moderated: "stop:Mira"))
        for name in [Self.entries, Self.trackers, "trackerapp_feed_entries", "trackerapp_tracker_discovery", "trackerapp_levels"] {
            #expect(try await plain.dids(name).contains(Self.mira), "\(name)")
            #expect(try await rig.dids(name).contains(Self.mira) == false, "\(name)")
            // Nobody else lost a row. (A read is cut at the index's most rows,
            // so with hers gone, the next people's come into a long one.)
            let now = try await rig.dids(name), before = try await plain.dids(name).subtracting([Self.mira])
            #expect(before.subtracting(now).sorted() == [], "\(name)")
        }
        // The probe says so, only of who was asked about.
        #expect(try await rig.service.loadModerated(dids: [Self.mira, Self.me], uris: []) == .init(dids: [Self.mira], uris: []))
        #expect(try await rig.service.loadModerated(dids: [Self.me], uris: []) == .none)
        #expect(try await plain.service.loadModerated(dids: [Self.mira], uris: []) == .none)
    }

    @Test func anAccountKeptOffFeedsKeepsItsPages() async throws {
        let plain = try Rig(PreviewArguments(social: true)), rig = try Rig(PreviewArguments(moderated: "limit:Mira"))
        // Off the feeds, Discover and the leaderboard.
        for name in ["trackerapp_feed_entries", "trackerapp_tracker_discovery", "trackerapp_xp_leaderboard"] {
            #expect(try await plain.dids(name).contains(Self.mira), "\(name)")
            #expect(try await rig.dids(name).contains(Self.mira) == false, "\(name)")
        }
        // Still read by a link: the tables, the profile's views, the levels.
        for name in [Self.entries, Self.trackers, "trackerapp_profile_entries", "trackerapp_profile_trackers", "trackerapp_levels"] {
            #expect(try await rig.dids(name).contains(Self.mira), "\(name)")
        }
        // And the probe never names it: its pages open.
        #expect(try await rig.service.loadModerated(dids: [Self.mira], uris: []) == .none)
    }

    @Test func aHiddenTrackerTakesItsEntries() async throws {
        let plain = try Rig(PreviewArguments(social: true)), rig = try Rig(PreviewArguments(moderated: "hide:detail:Mira/Run"))
        let gone = Set(try await plain.rows(Self.trackers).compactMap { $0["uri"]?.stringValue })
            .subtracting(try await rig.rows(Self.trackers).compactMap { $0["uri"]?.stringValue })
        let uri = try #require(gone.first)
        #expect(gone.count == 1 && uri.hasPrefix("at://\(Self.mira)/"))
        #expect(try await plain.rows(Self.entries).contains { $0["tracker_uri"]?.stringValue == uri })
        #expect(try await rig.rows(Self.entries).contains { $0["tracker_uri"]?.stringValue == uri } == false)
        #expect(try await rig.rows("trackerapp_profile_trackers").contains { $0["uri"]?.stringValue == uri } == false)
        // Her other trackers stay.
        #expect(try await rig.dids(Self.trackers).contains(Self.mira))
        #expect(try await rig.service.loadModerated(dids: [Self.mira], uris: [uri]) == .init(dids: [], uris: [uri]))
        // The app's reads fall on the views, which this index has.
        let feed = FeedService(db: rig.db, bsky: BskyService(appView: PublicAppView(hosts: HostSettings(kv: rig.world.kv), transport: rig.world.transport)),
                               levels: LevelingService(db: rig.db), levelCache: UserLevelCache())
        #expect(try await feed.loadPublicTrackers(Self.mira).contains { $0.uri == uri } == false)
    }

    // MARK: sql/038 as it was reviewed

    /// A hidden tracker's check-ins are hidden with it: the probe answers
    /// hidden for a check-in's own address.
    @Test func aHiddenTrackersCheckInsAnswerHidden() async throws {
        let plain = try Rig(PreviewArguments(social: true)), rig = try Rig(PreviewArguments(moderated: "hide:detail:Mira/Run"))
        let gone = Set(try await plain.rows(Self.trackers).compactMap { $0["uri"]?.stringValue })
            .subtracting(try await rig.rows(Self.trackers).compactMap { $0["uri"]?.stringValue })
        let tracker = try #require(gone.first)
        let under = try await plain.rows(Self.entries).filter { $0["tracker_uri"]?.stringValue == tracker }.compactMap { $0["uri"]?.stringValue }
        let entry = try #require(under.first)
        let other = try #require(try await rig.rows(Self.entries).first { $0["did"]?.stringValue == Self.mira }?["uri"]?.stringValue)
        #expect(try await rig.service.loadModerated(dids: [], uris: [entry, other]) == .init(dids: [], uris: [entry]))
        #expect(try await plain.service.loadModerated(dids: [], uris: [entry]) == .none)
    }

    /// A row is also not served when one of its record columns other than
    /// its own `uri` names a record OF a stopped account: a reply under their
    /// check-in, a like on it, a place in their challenge.
    @Test func whatNamesAStoppedAccountsRecordIsNotServed() async throws {
        let jonas = "did:plc:preview7friend7jonas"
        let plain = try Rig(PreviewArguments(social: true)), rig = try Rig(PreviewArguments(moderated: "stop:Jonas"))
        var others = 0
        for (table, rule) in PreviewModeration.columns {
            let named = rule.records.filter { $0 != "uri" }
            func names(_ row: JSONObject) -> Bool { named.contains { row[$0]?.stringValue?.hasPrefix("at://\(jonas)/") == true } }
            let before = try await plain.rows(table).filter(names)
            // Other people's rows about his records: those are what the rule adds.
            others += before.filter { row in !rule.accounts.contains { row[$0]?.stringValue == jonas } }.count
            #expect(try await rig.rows(table).contains(where: names) == false, "\(table)")
        }
        #expect(others > 0, "the fixture has other people's rows naming his records")
        #expect(PreviewModeration.columns.count == 16)
        #expect(PreviewModeration.columns["trackerapp_challenge_participant_records"]?.records == ["challenge_uri", "tracker_uri"])
    }

    /// The board is closed to the app's key once sql/038 is in, and read only
    /// through its view, which also leaves out a stopped account's challenge
    /// and the place of anyone counting with a hidden tracker.
    @Test func theBoardIsReadOnlyThroughItsView() async throws {
        let board = "trackerapp_challenge_leaderboard", view = ChallengeService.standings
        let plain = try Rig(PreviewArguments(social: true)), rig = try Rig(PreviewArguments(moderated: "hide:detail:Mira/Run"))
        #expect(PreviewModeration.closed == [board])
        // An index without the moderation fakes still answers by the old name.
        #expect(try await plain.rows(board).isEmpty == false)
        let url = try #require(URL(string: "\(PreviewTransport.appView)/rest/v1/\(board)?select=*"))
        let refused = try await rig.world.transport.send(HTTPRequest(method: .GET, url: url))
        let code = try refused.json().objectValue?["code"]
        #expect(refused.status == 401)
        #expect(code == "42501")

        // Whoever counts it with the hidden tracker has no place.
        let hidden = try #require(Set(try await plain.rows(Self.trackers).compactMap { $0["uri"]?.stringValue })
            .subtracting(try await rig.rows(Self.trackers).compactMap { $0["uri"]?.stringValue }).first)
        let counting = try await plain.rows(PreviewModeration.participantTable).filter { $0["tracker_uri"]?.stringValue == hidden }
        let places = Set(counting.map { "\($0["challenge_uri"]?.stringValue ?? "") \($0["did"]?.stringValue ?? "")" })
        #expect(!places.isEmpty, "Mira counts two challenges with her Run")
        func place(_ row: JSONObject) -> String { "\(row["challenge_uri"]?.stringValue ?? "") \(row["participant_did"]?.stringValue ?? "")" }
        #expect(try await plain.rows(view).contains { places.contains(place($0)) })
        #expect(try await rig.rows(view).contains { places.contains(place($0)) } == false)
        // Her place in the participant table goes too: it names the hidden tracker.
        #expect(try await rig.rows(PreviewModeration.participantTable).contains { $0["tracker_uri"]?.stringValue == hidden } == false)
        // The app's own read goes by the view, and answers.
        let challenge = try #require(counting.first?["challenge_uri"]?.stringValue)
        let read = await ChallengeService(db: rig.db).loadChallengeStandings(challenge)
        #expect(read.answered && !read.failed && !read.rows.isEmpty && !read.rows.contains { $0.participantDid == Self.mira })

        // A stopped account's challenge has no board at all.
        let jonas = "did:plc:preview7friend7jonas", stopped = try Rig(PreviewArguments(moderated: "stop:Jonas"))
        #expect(try await plain.rows(view).contains { $0["challenge_uri"]?.stringValue?.hasPrefix("at://\(jonas)/") == true })
        #expect(try await stopped.rows(view).contains { $0["challenge_uri"]?.stringValue?.hasPrefix("at://\(jonas)/") == true } == false)
        #expect(try await stopped.rows(view).contains { $0["participant_did"]?.stringValue == jonas } == false)
    }

    /// A limit asked where a stop stands does nothing and answers the stop: a
    /// limit never lowers a stop.
    @Test func aLimitNeverLowersAStop() async throws {
        let rig = try Rig(PreviewArguments(moderator: true, moderated: "stop:Mira"))
        let before = try await rig.service.loadQueue(as: Self.me)
        let stop = try #require(before.standing.first { $0.did == Self.mira })
        #expect(stop.action == "stop")
        let mira = try #require(Moderator.moderationSubject(ReportTarget(type: "account", did: Self.mira)))
        let done = try await rig.service.moderate(as: Self.me, .act(action: "limit", subject: mira, note: nil))
        #expect(done.already && done.action?.id == stop.id && done.action?.action == "stop" && done.action?.isLive == true)
        let after = try await rig.service.loadQueue(as: Self.me)
        #expect(after.standing.map(\.id) == before.standing.map(\.id) && after.log.count == before.log.count)
        #expect(try await rig.service.loadModerated(dids: [Self.mira], uris: []) == .init(dids: [Self.mira], uris: []))
        // The words for it, with no Undo to offer (`ModeratorStoreTests`).
        #expect(Moderator.alreadyWords("limit", done.action, PersonRef(did: Self.mira, handle: "mira.test", name: "Mira Okafor"))
            .hasSuffix("is already not shown to anyone."))
        // A stop where a limit stands does take its place.
        let limited = try Rig(PreviewArguments(moderator: true, moderated: "limit:Mira"))
        let raised = try await limited.service.moderate(as: Self.me, .act(action: "stop", subject: mira, note: nil))
        #expect(!raised.already && raised.action?.action == "stop")
        #expect(try await limited.service.loadQueue(as: Self.me).standing.map(\.action) == ["stop"])
    }
}
