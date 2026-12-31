// A preview's launch arguments (docs/ios/README.md A4.3): what each says, the
// ones that say nothing, and `-route`'s shortcuts against the web's own
// (`shoot.mjs#resolvePath`, `socialFixture.mjs#socialPath`, as
// `preview-worlds-london.json` has them). 00 §4.6 names no suite for it.

import Foundation
import Testing
@testable import TrackerKit

struct PreviewArgumentsTests {
    private func read(_ line: String) throws -> PreviewArguments? {
        try PreviewArguments(launch: ["/Applications/Tracker.app/Tracker"] + line.split(separator: " ").map(String.init))
    }

    @Test func anOrdinaryLaunchHasNone() throws {
        #expect(try read("") == nil)
        #expect(try read("-NSDoubleLocalizedStrings YES") == nil)
        #expect(try read("-route /trackers -social") == nil)
    }

    @Test func eachIsRead() throws {
        #expect(try read("-fixture default") == PreviewArguments())
        #expect(try read("-fixture artboard -AppleLanguages (en)") == PreviewArguments())
        #expect(try read("-fixture evening:done -clock 2026-10-19T07:30") == PreviewArguments("evening:done", clock: "2026-10-19T07:30"))
        #expect(try read("-fixture evening:3 -route detail:Run -now 2026-10-21T14:00")
            == PreviewArguments("evening:3", route: "detail:Run", now: "2026-10-21T14:00"))
        #expect(try read("-route /friends -social -unread -fixture default")
            == PreviewArguments(route: "/friends", social: true, unread: true))
        for mode in PreviewArguments.AppViewMode.allCases {
            #expect(try read("-fixture default -social \(mode.rawValue)") == PreviewArguments(social: true, appView: mode))
        }
        #expect(try read("-fixture areas -spaces") == PreviewArguments("areas", spaces: .on))
        #expect(try read("-fixture areas -spaces off -cold") == PreviewArguments("areas", spaces: .off, cold: true))
        #expect(try read("-fixture default -spaces member") == PreviewArguments(spaces: .member))
        #expect(try read("-fixture default -spaces member-closed -social") == PreviewArguments(social: true, spaces: .memberClosed))
        #expect(try read("-fixture default -offline -booting") == PreviewArguments(offline: true, booting: true))
        #expect(try read("-fixture default -offline 8") == PreviewArguments(offline: true, offlineAfter: 8))
        #expect(try read("-fixture default -offline told") == PreviewArguments(offline: true, offlineWhenTold: true))
        #expect(try read("-fixture default -first-load hold") == PreviewArguments(firstLoad: .hold))
        #expect(try read("-fixture default -first-load fail") == PreviewArguments(firstLoad: .fail))
        #expect(try read("-fixture default -units imperial") == PreviewArguments(units: .init(.imperial)))
        #expect(try read("-fixture default -units device:metric") == PreviewArguments(units: .init(.metric, device: true)))
        #expect(try read("-fixture default -region de_DE") == PreviewArguments(region: "de_DE"))
        for stripe in PreviewArguments.Stripe.allCases {
            #expect(try read("-fixture default -stripe \(stripe.rawValue)") == PreviewArguments(stripe: stripe))
        }
        #expect(try read("-fixture default -limits 5/1") == PreviewArguments(stripe: .configured, limits: FreeLimits(trackers: 5, boards: 1)))
        #expect(try read("-fixture default -limits 5 -stripe supporter") == PreviewArguments(stripe: .supporter, limits: FreeLimits(trackers: 5, boards: nil)))
        for bad in ["0/1", "x", "5/1/1", "/"] { #expect(throws: PreviewArgumentError.self) { try read("-fixture default -limits \(bad)") } }
        #expect(try read("-fixture default -support-state billingRetry -storekit")
            == PreviewArguments(supportState: .billingRetry, storeKit: true))
        #expect(try read("-fixture default -social -referrals 12") == PreviewArguments(social: true, referrals: 12))
        #expect(try read("-fixture first-run -referral Mira -bsky-profile") == PreviewArguments("first-run", referral: "Mira", bskyProfile: true))
        #expect(try read("-fixture first-run -bsky-profile hold") == PreviewArguments("first-run", bskyProfile: true, bskyLookup: .hold))
        #expect(try read("-fixture first-run -bsky-profile error -offline")
            == PreviewArguments("first-run", offline: true, bskyProfile: true, bskyLookup: .error))
        #expect(try read("-fixture default -accounts -social") == PreviewArguments(social: true, accounts: true))
        #expect(try read("-fixture default -glance -unread") == PreviewArguments(unread: true, glance: true))
        #expect(try read("-fixture default -deleting") == PreviewArguments(deleting: true))
        for state in DeletionSample.allCases {
            #expect(try read("-fixture default -deleting \(state.rawValue)") == PreviewArguments(deleting: true, deletes: state))
            #expect(try read("-fixture default -deletes \(state.rawValue) -keep new") == PreviewArguments(deletes: state, keep: .new))
        }
        #expect(try read("-fixture default -deletes spaces")?.spaces == .on && read("-fixture default -keep on")?.keep == .on)
        #expect(try read("-fixture default -groups") == PreviewArguments(groups: true))
        #expect(try read("-fixture default -groups -group-session -social") == PreviewArguments(social: true, groups: true, groupSession: .signedIn))
        #expect(try read("-fixture default -groups error -group-session") == PreviewArguments(groups: true, groupReads: .error, groupSession: .signedIn))
        #expect(try read("-fixture default -group-session denied") == PreviewArguments(groups: true, groupSession: .denied))
        // A flag with nothing after it takes the next one for a flag.
        #expect(try read("-fixture default -spaces -social -offline") == PreviewArguments(social: true, spaces: .on, offline: true))
    }

    @Test func aVariantIsItsFlagsInAnyOrder() throws {
        #expect(PreviewArguments("workouts,evening:6").variant == "evening:6,workouts")
        #expect(PreviewArguments("evening").variant == "evening:0")
        #expect(PreviewArguments("default, metrics,metrics").variant == "metrics")
        let visitor = PreviewArguments("signed-out")
        #expect(visitor.signedOut && visitor.variant == "artboard")
        #expect(PreviewArguments("signed-out,metrics").variant == "metrics")
        // Its private parts live in the personal space.
        #expect(PreviewArguments("private-fields").spaces == .on)
        #expect(PreviewArguments("private-fields", spaces: .off).spaces == .off)
    }

    /// `-group-session` brings the groups, and they bring the spaces, unless a
    /// launch says which.
    @Test func groupsAreMadeOfSpaces() throws {
        #expect(try read("-fixture default -groups")?.spaces == .on)
        #expect(try read("-fixture default -group-session")?.spaces == .on && read("-fixture default -group-session")?.groups == true)
        #expect(try read("-fixture default -spaces member -groups")?.spaces == .member)
        #expect(try read("-fixture default -spaces")?.groups == false)
    }

    @Test func someonesHostGoesWrong() throws {
        func host(_ word: String) throws -> PreviewArguments.HostFailure? { try read("-fixture default -social -pds \(word)")?.host }
        #expect(try host("error") == .init(mode: .error))
        #expect(try host("hold:mira") == .init(mode: .hold, who: "mira"))
        #expect(try host("error:did:plc:preview7friend7mira") == .init(mode: .error, who: "did:plc:preview7friend7mira"))
        #expect(try host("hold:listRecords") == .init(mode: .hold, method: "com.atproto.repo.listRecords"))
        #expect(try host("hold:alex/com.atproto.repo.GETRECORD") == .init(mode: .hold, who: "alex", method: "com.atproto.repo.getRecord"))
    }

    @Test(arguments: [
        ("-fixture", "-fixture needs a value"),
        ("-fixture default -now -social", "-now needs a value"),
        ("-fixture default -referral", "-referral needs a value"),
        ("-fixture default -social often", "-social often: want hold | error | empty"),
        ("-fixture default -spaces on", "-spaces on: want off | member | member-closed"),
        ("-fixture default -first-load slow", "-first-load slow: want hold | fail"),
        ("-fixture default -push maybe", "-push maybe: want granted | default | denied | system"),
        ("-fixture default -referrals 0", "-referrals 0: want a whole number from 1 to 100"),
        ("-fixture default -referrals 101", "-referrals 101: want a whole number from 1 to 100"),
        ("-fixture default -referrals few", "-referrals few: want a whole number from 1 to 100"),
        ("-fixture default -offline soon", "-offline soon: want told or a whole number of seconds from 1 to 60"),
        ("-fixture default -stripe never", "-stripe never: want off | configured | supporter | appstore"),
        ("-fixture default -units stone", "-units stone: want metric | imperial | device:metric | device:imperial"),
        ("-fixture default -groups -spaces off", "-groups needs private spaces, which -spaces off takes away"),
        ("-fixture default -group-session -spaces off", "-group-session needs private spaces, which -spaces off takes away"),
        ("-fixture default -groups on", "-groups on: want error | hold"),
        ("-fixture default -group-session on", "-group-session on: want denied"),
        ("-fixture default -pds gone", "-pds gone: want error | hold, optionally :<who>, :<method> or :<who>/<method>"),
        ("-fixture default -pds hold:mira/likes", "-pds hold:mira/likes: after the slash, a read (listRecords, getRecord, describeRepo)"),
    ])
    func aWrongOneIsSaid(_ line: String, _ words: String) throws {
        #expect { try read(line) } throws: { ($0 as? PreviewArgumentError)?.description == words }
    }

    // MARK: Over the fixtures

    @Suite(.enabled(if: PreviewRig.isInRepo, "the app's fixtures aren't here"))
    struct Fixtures {
        private func refusal(_ arguments: PreviewArguments) -> String? {
            do {
                _ = try PreviewRig.world(arguments)
                return nil
            } catch {
                return (error as? PreviewArgumentError)?.description ?? "\(error)"
            }
        }

        @Test func whatIsNotThereIsSaid() throws {
            #expect(refusal(PreviewArguments("gym"))?.contains("evening:3") == true)
            #expect(refusal(PreviewArguments(now: "teatime"))?.contains("teatime") == true)
            #expect(refusal(PreviewArguments(clock: "teatime"))?.contains("-clock teatime") == true)
            #expect(refusal(PreviewArguments(host: .init(mode: .error))) == "-pds needs -social or -fixture signed-out")
            #expect(refusal(PreviewArguments(social: true, host: .init(mode: .error, who: "nobody")))?.contains("alex, mira") == true)
            #expect(refusal(PreviewArguments("first-run", referral: "nobody"))?.hasPrefix("-referral nobody: not one of the fixture people (mira, ") == true)
            let nothing = try #require(refusal(PreviewArguments(route: "detail:Nothing")))
            #expect(nothing.hasPrefix("No tracker named Nothing in the fixture. Have: ") && nothing.contains("Run") && nothing.contains("Water"))
            #expect(refusal(PreviewArguments(route: "detail:Mira/Run"))?.contains("-social") == true)
            #expect(refusal(PreviewArguments(route: "space:Resting pulse"))?.contains("-spaces") == true)
        }

        @Test func shortcutsLeadWhereTheWebsDo() throws {
            let asked = PreviewTransportTests.said("routes")
            #expect(asked.count == 70)
            // One world for each state, its shortcuts looked up in it.
            for (_, group) in Dictionary(grouping: asked, by: { "\($0["fixture"] ?? .null) \($0["spaces"] ?? .null) \($0["social"] ?? .null)" }) {
                let first = try #require(group.first)
                let spaces: PreviewArguments.Spaces = first["spaces"] == .bool(true) ? .on : .unset
                let records = try PreviewRecordsAt(variant: PreviewArguments(first["fixture"]?.stringValue ?? "").variant, spaces: spaces, now: nil,
                                                   cal: JSCalendar(timeZone: PreviewRig.london), withPeople: first["social"] == .bool(true), read: PreviewRig.json)
                let routes = PreviewRoutes(records: records, servesSpaces: spaces == .on)
                for ask in group {
                    let target = try #require(ask["route"]?.stringValue)
                    #expect((try? routes.path(target)) == ask["path"]?.stringValue, "\(target)")
                }
            }
        }

        @Test func aWorldOpensOnItsRoute() throws {
            // As the app makes it, from the files.
            let home = try PreviewWorld(PreviewArguments(), timeZone: PreviewRig.london, file: PreviewRig.file)
            #expect(home.route == nil && home.did == "did:plc:preview7harness7fixturez")
            #expect(try PreviewRig.world(PreviewArguments(route: "/trackers?group=folder")).route == "/trackers?group=folder")
            #expect(try PreviewRig.world(PreviewArguments(route: "person:Mira", social: true)).route == "/profile/did:plc:preview7friend7mira")
        }

        /// `shoot.mjs#resolvePath`'s two, and the others.
        @Test func aGroupIsOpenedByName() throws {
            func route(_ name: String) throws -> String? { try PreviewRig.world(PreviewArguments(route: "group:\(name)", groups: true)).route }
            #expect(try route("longrun") == "/friends/groups?group=longrun.groups.test")
            #expect(try route("walkers") == "/friends/groups?group=walkers.groups.test")
            #expect(try route("swimmers") == "/friends/groups?group=swim.groups.test" && route("Lido Early Swimmers") == route("swimmers"))
            #expect(try route("closed") == "/friends/groups?group=closed.groups.test" && route("track.groups.test") == route("track"))
            #expect(refusal(PreviewArguments(route: "group:longrun")) == "-route group:longrun: group:<name> needs -groups")
            #expect(refusal(PreviewArguments(route: "group:rowers", groups: true))
                == "-route group:rowers: no group rowers. Have: longrun, walkers, swimmers, closed, track")
        }

        @Test func aGroupsSheetIsAskedFor() throws {
            let world = try PreviewRig.world(PreviewArguments(groupSession: .signedIn))
            func sheet(_ words: String) throws -> PreviewGroupSheet? { try world.groupSheet(words) }
            for kind in PreviewGroupSheet.Kind.allCases {
                let asked = try #require(try sheet("group:longrun/\(kind.rawValue)"))
                #expect(asked.kind == kind && asked.did == "did:plc:preview7group7longrun" && asked.handle == "longrun.groups.test")
            }
            #expect(PreviewGroupSheet.Kind.allCases.count == 12)
            #expect(try sheet("group:walkers/ask")?.handle == "walkers.groups.test" && sheet("group:Tuesday Track Club/ask")?.handle == "track.groups.test")
            // Any other sheet is someone else's to read.
            #expect(try sheet("log:Run") == nil && sheet("groups") == nil && sheet("compose") == nil)
            let want = "want group:<name>/details | visibility | policy | rules | roles | tracking | listing | invite | sent | delete | leave | ask"
            for words in ["group", "group:", "group:longrun", "group:longrun/", "group:longrun/members", "group:longrun/roles/new"] {
                #expect(throws: PreviewArgumentError("-sheet \(words): \(want)")) { try sheet(words) }
            }
            #expect(throws: PreviewArgumentError("-sheet group:rowers/ask: no group rowers. Have: longrun, walkers, swimmers, closed, track")) {
                try sheet("group:rowers/ask")
            }
            #expect(throws: PreviewArgumentError("-sheet group:longrun/roles: group:<name> needs -groups")) {
                try PreviewRig.world(PreviewArguments()).groupSheet("group:longrun/roles")
            }
        }

        /// As `socialFixture.mjs#referrerRef` and `flags.mjs#bskyProfileRecord` have them.
        @Test func firstRunsInviteAndProfile() async throws {
            func pending(_ who: String?) throws -> String? {
                try PreviewRig.world(PreviewArguments("first-run", referral: who)).kv.string(forKey: ReferralService.pendingRefKey)
            }
            #expect(try pending("Mira") == pending("mira") && pending("mira")?.contains("mira") == true)
            #expect(try pending("did:plc:preview7friend7mira") == "did:plc:preview7friend7mira")
            #expect(try pending(nil) == nil)

            func probe(_ lookup: PreviewArguments.HostMode?) async throws -> (ProfileProbe, name: String?) {
                let world = try PreviewRig.world(PreviewArguments("first-run", bskyProfile: true, bskyLookup: lookup)), did = try #require(world.did)
                let client = BFFClient(config: world.config, transport: world.transport, tokens: world.tokens, kv: world.kv,
                                       isKnownOffline: { false }, clock: world.clock)
                return (await FirstRunProfile.probeBskyProfile(client.agent(as: did), did: did), world.displayName)
            }
            let (found, name) = try await probe(nil)
            #expect(found.status == .found && found.record?["displayName"]?.stringValue == name)
            #expect(found.record?["description"] == "Runner, lifter, slow gardener.")
            #expect(try await probe(.error).0.status == .failed)
        }

        /// `shoot.mjs#deviceAccounts`: three on this device, two signed in.
        @Test func theOtherAccounts() async throws {
            func client(_ words: PreviewArguments) throws -> (PreviewWorld, BFFClient) {
                let world = try PreviewRig.world(words)
                return (world, BFFClient(config: world.config, transport: world.transport, tokens: world.tokens, kv: world.kv,
                                         isKnownOffline: { false }, clock: world.clock))
            }
            let (world, here) = try client(PreviewArguments(accounts: true))
            #expect(await here.initialize().session?.did == world.did)
            let accounts = await here.accounts(), mira = "did:plc:preview7friend7mira"
            #expect(accounts.map(\.entry.displayName) == ["Alex Rivera", "Mira Okafor", "Jonas Berg"])
            #expect(accounts.map(\.signedIn) == [true, true, false] && accounts.map(\.active) == [true, false, false])
            let now = world.clock.now(), cal = world.clock.cal
            #expect(accounts.map { AccountList.lastHereWords($0.entry.lastUsed, now, cal: cal) } == ["here today", "here yesterday", "here a week ago"])
            // Mira's token opens as her, on her own records.
            #expect(await here.switchTo(mira).ok)
            #expect(await here.open(mira).session?.did == mira)
            let (theirs, visitor) = try client(PreviewArguments("signed-out", accounts: true))
            #expect(theirs.did == nil)
            #expect(await visitor.initialize().session == nil)
            #expect(await visitor.accounts().map(\.signedIn) == [false, false, false])
            // And without it, nobody else is on this device.
            let (_, alone) = try client(PreviewArguments())
            _ = await alone.initialize()
            #expect(await alone.accounts().count == 1)
        }

        @Test func whoseHostIsLookedUpAsTheWebDoes() throws {
            let asked = PreviewTransportTests.said("hosts")
            #expect(asked.count == 13)
            for ask in asked {
                let who = try #require(ask["who"]?.stringValue)
                let faults = try? {
                    let arguments = try #require(try PreviewArguments(launch: ["-fixture", "default", "-social", "-pds", who.isEmpty ? "error" : "error:\(who)"]))
                    return try PreviewRig.world(arguments).host.faults
                }()
                #expect((faults == nil) == (ask["refused"] == .bool(true)), "\(who)")
                #expect(faults?.person == ask["did"]?.stringValue && faults?.method == ask["method"]?.stringValue, "\(who)")
            }
        }
    }
}
