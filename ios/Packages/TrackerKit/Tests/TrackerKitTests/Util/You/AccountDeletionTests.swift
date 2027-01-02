// docs/design/account-deletion.md §16: the order of the collections, what
// follows a failure, whose a space is, what is kept on the device, and every
// word of §13 beside `src/utils/accountDeletion.js`.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

struct AccountDeletionTests {
    private static let alex = "did:plc:alex", blair = "did:plc:blair"
    private static let app = AppInfo.name
    private let gb = Locale(identifier: "en_GB")
    private let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)

    private func at(_ iso: String) throws -> Date { try #require(ISO8601DateFormatter().date(from: iso)) }

    // MARK: The order (§3.1)

    /// A collection that is added to the app and not here would be left in the
    /// account while the page says that all of it is gone.
    @Test func everyCollectionOfTheAppsIsInTheOrder() {
        let inOrder = AccountDeletion.steps.flatMap(\.self)
        #expect(Set(inOrder) == Set(TrackerCollection.allCases.filter { !$0.isSpaceOnly }))
        #expect(inOrder.count == 23 && Set(inOrder).count == 23)
        #expect(TrackerCollection.allCases.allSatisfy { AccountDeletion.isOurs($0.nsid) })
    }

    @Test func whatNamesAnotherGoesFirst() {
        let ns = trackerNS + "."
        let shuffled = ["preferences", "number", "habit", "entry", "folder", "block", "like", "checkin", "progress"].map { ns + $0 }
        #expect(AccountDeletion.ours(shuffled + ["app.bsky.feed.post", ns + "entry"]).map(AccountDeletion.shortName)
            == ["checkin", "entry", "like", "folder", "number", "habit", "block", "progress", "preferences"])
    }

    @Test func nothingBesideTheAppsOwnName() {
        for other in ["app.bsky.feed.post", "app.ethogram", "app.ethograms.entry", "app.ethogramentry", "app.other.ethogram.entry",
                      "APP.ETHOGRAM.entry", "", "app.ethogram."] {
            #expect(!AccountDeletion.isOurs(other), "\(other)")
            #expect(AccountDeletion.shortName(other) == other)
        }
    }

    // MARK: After a failure (§5.4)

    private func after(_ error: XRPCError, _ ask: AccountDeletion.Ask = .read, tries: Int = 1, limited: Int = 1, online: Bool = true)
        -> AccountDeletion.AfterFailure {
        AccountDeletion.afterFailure(error, of: ask, tries: tries, limited: limited, online: online)
    }

    private func error(_ status: Int?, _ code: String? = nil) -> XRPCError { XRPCError(status: status, code: code, message: "") }

    @Test func eachFailuresRow() {
        for ask in [AccountDeletion.Ask.read, .batch, .single] {
            #expect(after(error(nil), ask, online: false) == .waitForConnection)
            #expect(after(error(429), ask) == .wait(60) && after(error(429), ask, limited: 3) == .wait(240))
            #expect(after(error(401, "FRONTEND_SESSION_INVALID"), ask) == .halt(.signedOut(canLeave: false)))
            #expect(after(error(401, "OAUTH_SESSION_MISSING"), ask) == .halt(.signedOut(canLeave: true)))
            #expect(after(error(nil, "ACCOUNT_CHANGED"), ask) == .halt(.signedOut(canLeave: false)))
            for code in ["RepoDeactivated", "AccountDeactivated"] { #expect(after(error(400, code), ask) == .halt(.deactivated)) }
            for code in ["RepoSuspended", "RepoTakendown", "RepoNotFound", "AccountTakedown"] {
                #expect(after(error(400, code), ask) == .halt(.barred))
            }
        }
        var scope = error(403, "SCOPE_MISSING")
        #expect(after(scope, .batch) == .without)
        scope.base = true
        #expect(after(scope, .batch) == .halt(.scope))
        // Whatever the host says to a question, it is asked again three times.
        for status in [nil, 400, 404, 500, 502] {
            #expect((1 ... 4).map { after(error(status), .read, tries: $0) } == [.again(2), .again(8), .again(30), .halt(.hostSilent)])
        }
        // A batch that is refused goes one by one, and one that isn't answered is tried again first.
        #expect(after(error(400), .batch) == .oneByOne && after(error(404, "RecordNotFound"), .batch) == .oneByOne)
        #expect((1 ... 3).map { after(error(500), .batch, tries: $0) } == [.again(2), .again(8), .oneByOne])
        // A server in front of the host refuses nothing.
        for status in [400, 403, 404] {
            #expect((1 ... 3).map { after(error(status, "HOST_UNCLEAR"), .batch, tries: $0) } == [.again(2), .again(8), .oneByOne])
            #expect((1 ... 3).map { after(error(status, "HOST_UNCLEAR"), .single, tries: $0) } == [.again(2), .again(8), .unanswered])
        }
        for status in [400, 413] { #expect(after(error(status), .single) == .refused, "\(status): about the request, whoever says it") }
        #expect((1 ... 3).map { after(error(503), .single, tries: $0) } == [.again(2), .again(8), .unanswered])
        // What a server in front of the host says while it is away refuses nothing.
        for (status, code) in [(404, "HOST_UNCLEAR"), (403, "HOST_UNCLEAR"), (404, nil), (404, "XRPCNotSupported"), (403, nil), (405, nil), (410, ""),
                               (410, "HOST_UNCLEAR"), (401, nil), (401, "HOST_UNCLEAR"), (402, nil)] as [(Int, String?)] {
            #expect((1 ... 3).map { after(error(status, code), .batch, tries: $0) } == [.again(2), .again(8), .oneByOne], "\(status)")
            #expect((1 ... 3).map { after(error(status, code), .single, tries: $0) } == [.again(2), .again(8), .unanswered], "\(status)")
        }
    }

    @Test func theHostsLimit() {
        #expect(AccountDeletion.roomWait(nil) == nil)
        #expect(AccountDeletion.roomWait(RateLimit(limit: 5000, remaining: 500, resetIn: 900)) == nil)
        #expect(AccountDeletion.roomWait(RateLimit(limit: 5000, remaining: 499, resetIn: 900)) == 900)
        #expect(AccountDeletion.roomWait(RateLimit(limit: 5000, remaining: 0, resetIn: -4)) == 1)
        #expect(AccountDeletion.limitWait(nil, times: 1) == 60 && AccountDeletion.limitWait(30, times: 2) == 60)
        #expect(AccountDeletion.limitWait(60, times: 90) == 900 && AccountDeletion.limitWait(7200, times: 4) == 7200)
    }

    /// Whether a call to the server that failed may have worked all the same.
    @Test func whatAFailedCallSays() {
        for status in [400, 403, 404, 405, 408, 409, 415, 429] { #expect(AccountDeletion.serverSaid(error(status)) == .no, "\(status)") }
        for status in [nil, 500, 502, 503, 504] { #expect(AccountDeletion.serverSaid(error(status)) == .perhaps, "\(status ?? 0)") }
        for failed in [error(401, "FRONTEND_SESSION_INVALID"), error(401), error(nil, "ACCOUNT_CHANGED"), .notAuthenticated] {
            #expect(AccountDeletion.serverSaid(failed) == .notThisTime, "\(failed)")
        }
    }

    // MARK: Whose a space is (§6)

    @Test func aSpaceThatIsGone() {
        for status in [400, 403, 404, 410] { #expect(AccountDeletion.saysGone(error(status, "SpaceNotFound")), "\(status)") }
        for status in [nil, 401, 408, 429, 500, 503] { #expect(!AccountDeletion.saysGone(error(status, "SpaceNotFound")), "\(status ?? 0)") }
        // With no name it is a server in front of the host, not its word.
        for status in [400, 403, 404, 410] { #expect(!AccountDeletion.saysGone(error(status)), "\(status)") }
        #expect(!AccountDeletion.saysGone(error(404, "XRPCNotSupported")), "the SDK's name for a bare 404")
        for code in ["HOST_UNCLEAR", "SCOPE_MISSING", "RepoDeactivated", "RepoTakendown"] { #expect(!AccountDeletion.saysGone(error(403, code)), "\(code)") }
    }

    @Test func whoseASpaceIs() {
        let personal = "at:space/\(Self.alex)/app.ethogram.personal/self", group = "at:space/\(Self.alex)/app.ethogram.group/3lg"
        let theirs = "at:space/\(Self.blair)/app.ethogram.group/3lh"
        let others = ["at:space/\(Self.alex)/com.example.notes/self", "at:space/\(Self.blair)/app.ethogram.personal/self", "nonsense",
                      "\(group)/\(Self.alex)/app.ethogram.entry/one"]
        let plan = AccountDeletion.SpacePlan(listed: [personal, theirs] + others, known: [group, personal] + others, did: Self.alex)
        #expect(plan.joined == [theirs] && plan.own == [group, personal] && plan.unlisted == [group])
        for uri in [personal, group] { #expect(AccountDeletion.mayDelete(space: uri, did: Self.alex)) }
        for uri in [theirs] + others { #expect(!AccountDeletion.mayDelete(space: uri, did: Self.alex), "\(uri)") }
        #expect(!AccountDeletion.mayDelete(space: personal, did: "") && !AccountDeletion.mayDelete(space: "at:space//app.ethogram.group/x", did: ""))
        #expect(!AccountDeletion.mayDelete(space: "at://\(Self.alex)/space/app.ethogram.group/3lg", did: Self.alex), "the alpha's form names no space")
    }

    @Test func whatWasHeardOfSpaces() {
        let mine = ["at:space/\(Self.alex)/app.ethogram.personal/self"]
        func after(_ hearing: AccountDeletion.SpaceHearing, _ known: [String]) -> AccountDeletion.AfterSpaces {
            AccountDeletion.afterSpaces(hearing, known: known, did: Self.alex)
        }
        #expect(after(.unserved, []) == .done && after(.off, []) == .doneOff && after(.nothing, []) == .ask)
        for hearing in [AccountDeletion.SpaceHearing.unserved, .off, .nothing] { #expect(after(hearing, mine) == .ask) }
        // One of another app's isn't one they have here.
        #expect(after(.unserved, ["at:space/\(Self.alex)/com.example.notes/self"]) == .done)
        #expect(after(.listed([]), mine) == .delete(.init(listed: [], known: mine, did: Self.alex)))
    }

    /// Every space kind the app declares is one its deletion knows what to do with.
    @Test func everyKindOfSpace() {
        #expect(Set(SpaceType.allCases) == [.personal, .group])
        #expect(Set(AccountDeletion.groupCollections) == Set(SpaceType.group.collections.map(\.nsid)))
        #expect(AccountDeletion.groupCollections.first == TrackerCollection.entry.nsid)
    }

    // MARK: The flag (§4.1)

    private let billing = [SupportBill(provider: "stripe", renews: true, until: "2027-03-03T00:00:00Z"), SupportBill(provider: "patreon")]

    private var flag: DeletionFlag {
        DeletionFlag(handle: "b.example", deleted: 640, total: 1316, spaces: ["at:space/\(Self.alex)/app.ethogram.personal/self"], billing: billing)
    }

    @Test func aFlagIsKeptAsTheWebKeepsIt() throws {
        let kv = MemoryKeyValueStore(), flags = DeletionFlags(kv: kv)
        #expect(flags.begin(Self.alex, flag) && flags.read(Self.alex) == .flag(flag) && flags.dids() == [Self.alex])
        #expect(kv.string(forKey: "tracker-deleting-\(Self.alex)") == #"{"v":1,"handle":"b.example","deleted":640,"total":1316,"#
            + #""spaces":["at:space/did:plc:alex/app.ethogram.personal/self"],"billing":[{"provider":"stripe","renews":true,"#
            + #""until":"2027-03-03T00:00:00Z"},{"provider":"patreon","renews":null,"until":null}],"plan":null,"device":null}"#)
        let plan = DeletionPlan(host: "bsky.social", spacesOff: true, left: .init(records: .refused, count: 3, spaces: .known, other: ["habit"]))
        flags.update(Self.alex) { $0.plan = plan }
        #expect(kv.string(forKey: "tracker-deleting-\(Self.alex)")?.hasSuffix(#""plan":{"host":"bsky.social","spacesOff":true,"#
            + #""left":{"records":"refused","count":3,"spaces":"known","other":["habit"]}},"device":null}"#) == true)
        let note = DeletionNote(flag, plan: plan, answer: DeletionAnswer(support: .init(stripe: .pending, billing: [])))
        #expect(note.host == "bsky.social" && note.spacesOff && note.left == plan.left)
        flags.update(Self.alex) { $0.device = note }
        #expect(flags.read(Self.alex).flag?.plan == plan && flags.read(Self.alex).flag?.device == note && flags.setNote(note) && flags.note() == note)
        #expect(!flags.isFlagged(Self.blair) && !flags.isFlagged(nil) && flags.mayWrite(Self.blair) && !flags.mayWrite(Self.alex))
    }

    /// Written down by an earlier build, in the alpha's form: no host would
    /// know it, so it is left out, and the others are looked for.
    @Test func anAddressOfTheAlphas() {
        let kv = MemoryKeyValueStore(), flags = DeletionFlags(kv: kv), space = "at:space/\(Self.alex)/app.ethogram.group/3kcrew"
        kv.setString(#"{"v":1,"deleted":3,"spaces":["at://\#(Self.alex)/space/app.ethogram.personal/self","\#(space)",5]}"#, forKey: DeletionFlags.key(did: Self.alex))
        #expect(flags.read(Self.alex) == .flag(DeletionFlag(deleted: 3, spaces: [space])))
    }

    /// Stop took it away while a batch was still out: it isn't written again.
    @Test func aFlagThatIsGoneStaysGone() {
        let kv = MemoryKeyValueStore(), flags = DeletionFlags(kv: kv)
        #expect(flags.begin(Self.alex, flag) && flags.remove(Self.alex))
        let written = flags.update(Self.alex) { $0.deleted += 200 }
        #expect(written == nil)
        #expect(kv.keys(withPrefix: "tracker-").isEmpty)
    }

    @Test(arguments: ["", "{", "null", "[]", "7", #""yes""#])
    func aFlagThatCantBeReadIsOne(text: String) {
        let kv = MemoryKeyValueStore(), flags = DeletionFlags(kv: kv)
        kv.setString(text, forKey: DeletionFlags.key(did: Self.alex))
        #expect(flags.read(Self.alex) == .unreadable && flags.isFlagged(Self.alex) && flags.dids() == [Self.alex])
        #expect(flags.read(Self.alex).flag == DeletionFlag())
        let written = flags.update(Self.alex) { $0.deleted = 3 }
        #expect(written?.deleted == 3 && flags.read(Self.alex) == .flag(DeletionFlag(deleted: 3)))
    }

    /// Data under the key is a flag too, and an unreadable note says no more
    /// than that something may be left.
    @Test func whatAnotherVersionLeft() {
        let kv = MemoryKeyValueStore(), flags = DeletionFlags(kv: kv)
        kv.setData(Data([1, 2]), forKey: DeletionFlags.key(did: Self.alex))
        #expect(flags.isFlagged(Self.alex))
        kv.setString("{", forKey: DeletionFlags.noteKey)
        #expect(flags.note()?.left.isNothing == false)
        let later = DeletionNote(json: ["left": ["records": "moved", "spaces": "both"]])
        #expect(later?.left.records == .busy && later?.left.spaces == .perhaps)
    }

    @Test func aDeviceThatKeepsNothing() {
        let flags = DeletionFlags(kv: FullKeyValueStore())
        #expect(!flags.begin(Self.alex, flag) && !flags.begin("", flag) && !flags.setNote(DeletionNote(flag, plan: .init(), answer: nil)))
    }

    @Test @MainActor func whatTheScreensWatch() {
        let kv = MemoryKeyValueStore()
        #expect(DeletionFlags(kv: kv).begin(Self.alex, flag))
        let marks = DeletionMarks(kv: kv), note = DeletionNote(flag, plan: .init(host: "bsky.social"), answer: nil)
        #expect(marks.isFlagged(Self.alex) && !marks.isFlagged(Self.blair) && marks.note == nil)
        marks.isStuck(Self.alex)
        #expect(marks.finish(Self.alex, note) && marks.note == note && marks.stuck == nil && !marks.isFlagged(Self.alex))
        marks.removeNote()
        #expect(marks.note == nil && kv.keys(withPrefix: "tracker-").isEmpty)
    }

    // MARK: What the done page is told

    @Test func aNoteFromTheAnswer() {
        let plan = DeletionPlan(host: "bsky.social")
        let answered = DeletionNote(flag, plan: plan, answer: DeletionAnswer(support: .init(stripe: .cancelled, billing: [])))
        #expect(answered.stripe == .cancelled && answered.billing == [] && answered.left.isNothing)
        // Nothing heard of the support: what was known then, and Stripe isn't known to be over.
        for answer in [nil, DeletionAnswer(again: true), DeletionAnswer()] {
            let note = DeletionNote(flag, plan: plan, answer: answer)
            #expect(note.stripe == .pending && note.billing == billing)
        }
        #expect(DeletionNote(DeletionFlag(), plan: .init(), answer: nil).stripe == nil)
        let left = DeletionNote(flag, plan: plan, answer: DeletionAnswer(recordsLeft: ["app.ethogram.entry"]))
        #expect(left.left.records == .busy && !left.left.isNothing)
    }

    @Test func anAnswersShape() {
        let full = DeletionAnswer(json: ["ok": true, "again": false, "recordsLeft": ["app.ethogram.entry"],
                                         "support": ["stripe": "pending", "billing": [["provider": "apple", "renews": false, "until": .null]]]])
        #expect(full == DeletionAnswer(recordsLeft: ["app.ethogram.entry"],
                                       support: .init(stripe: .pending, billing: [SupportBill(provider: "apple", renews: false)])))
        #expect(DeletionAnswer(json: ["ok": true, "again": true, "support": ["stripe": "cancelled", "billing": []]]).support == nil)
        #expect(DeletionAnswer(json: ["ok": true, "support": .null]) == DeletionAnswer())
    }

    // MARK: What the page counts

    @Test func whatIsCounted() {
        func record(_ uri: String) -> RepoRecord {
            let parts = uri.split(separator: "/").map(String.init)
            return RepoRecord(uri: uri, rkey: parts.last ?? "", collection: parts.dropLast().last ?? "", value: [:])
        }
        let space = "at:space/\(Self.alex)/app.ethogram.personal/self/\(Self.alex)/app.ethogram"
        var held = RecordSlices()
        held.trackers = [record("at://\(Self.alex)/app.ethogram.number/a"), record("\(space).number/b")]
        held.entriesByTracker = ["a": [record("at://\(Self.alex)/app.ethogram.entry/1"), record("at://\(Self.alex)/app.ethogram.entry/2")],
                                 "b": [record("\(space).entry/3")]]
        held.follows = [record("at://\(Self.alex)/app.ethogram.follow/x")]
        held.preferences = record("at://\(Self.alex)/app.ethogram.preferences/self")
        #expect(DeletionCounts(held, isClockRunning: true) == DeletionCounts(trackers: 2, entries: 3, total: 6))
        #expect(DeletionCounts(RecordSlices(), isClockRunning: false) == DeletionCounts(trackers: 0, entries: 0, total: 0))
    }

    // MARK: The buttons (§13.3, §13.4)

    @Test func whatCanBePressed() {
        func buttons(_ stage: DeletionStage, _ tries: Int = 1) -> [DeletionButton] { AccountDeletion.buttons(stage, tries: tries) }
        #expect(buttons(.question) == [.goOn, .stop, .accounts])
        for stage in [DeletionStage.records, .spaces, .offline, .limit(until: .now)] { #expect(buttons(stage) == [.stop, .accounts]) }
        #expect(buttons(.server).isEmpty && buttons(.device).isEmpty)
        #expect(buttons(.halted(.hostSilent)) == [.tryAgain, .leaveRest, .stop, .accounts])
        #expect(buttons(.halted(.refused(3))) == [.tryAgain, .leaveRest, .stop, .accounts])
        #expect(buttons(.halted(.busy)) == [.tryAgain, .leaveRest, .stop, .accounts])
        for halt in [DeletionHalt.deactivated, .barred] { #expect(buttons(.halted(halt)) == [.openHost, .tryAgain, .leaveRest, .stop, .accounts]) }
        #expect(buttons(.halted(.scope)) == [.signIn, .stop, .accounts])
        #expect(buttons(.halted(.signedOut(canLeave: true))) == [.signIn, .leaveRest, .stop, .accounts])
        #expect(buttons(.halted(.signedOut(canLeave: false))) == [.signIn, .stop, .accounts])
        #expect(buttons(.halted(.spaces), 2) == [.tryAgain, .stop, .accounts])
        #expect(buttons(.halted(.spaces), 3) == [.tryAgain, .goOnWithoutSpaces, .stop, .accounts])
        #expect(buttons(.halted(.server), 9) == [.tryAgain, .stop, .accounts])
        #expect(buttons(.halted(.device)) == [.tryAgain, .notNow])
    }

    @Test func theScreenStaysOnWhileItSends() {
        for stage in [DeletionStage.records, .spaces, .server, .device] { #expect(stage.keepsAwake && !stage.isWaiting) }
        for stage in [DeletionStage.offline, .limit(until: .now)] { #expect(!stage.keepsAwake && stage.isWaiting) }
        for stage in [DeletionStage.question, .halted(.busy)] { #expect(!stage.keepsAwake && !stage.isWaiting) }
    }

    @Test func howOftenTheFigureIsSaid() {
        var announcer = DeletionAnnouncer()
        func isDue(_ deleted: Int, of total: Int?, at seconds: Int) -> Bool { announcer.isDue(deleted: deleted, total: total, now: .seconds(seconds)) }
        #expect(!isDue(0, of: 1000, at: 5))
        #expect(!isDue(900, of: 1000, at: 34))
        #expect(!isDue(99, of: 1000, at: 35))
        #expect(isDue(100, of: 1000, at: 36))
        #expect(!isDue(400, of: 1000, at: 60))
        #expect(isDue(400, of: 1000, at: 66))
        // With no total, only the seconds count.
        #expect(isDue(401, of: nil, at: 96) && !isDue(401, of: nil, at: 200))
    }

    // MARK: The page (§13.1)

    @Test func thePagesLines() {
        var facts = DeletionPageFacts()
        #expect(AccountDeletionWords.goes(facts, locale: gb) == [
            "Your trackers, entries and photos, check-ins, areas, boards and challenges",
            "Your follows, likes, replies and blocks, your \(Self.app) profile and your settings",
            "What our server keeps under your account: sign-ins, reminders, reports you sent and supporter status",
            "What’s on this device",
        ])
        #expect(AccountDeletionWords.stays(facts) == [
            "Posts you shared to Bluesky", "Copies others already made",
            "What others wrote to you, and reports others sent about you, so they can be looked into", "Server logs and backups, until they run out",
        ])
        // Support that couldn't be read may be theirs: what would end is said.
        facts.isBillingUnread = true
        #expect(AccountDeletionWords.goes(facts, locale: gb).last == "Support through Stripe, if you pay that way, ends. The days left aren’t refunded.")
        #expect(AccountDeletionWords.stays(facts).contains("A record of past payments, without your account, so a late notice from Stripe or Apple can’t bring your support back"))
        facts = DeletionPageFacts(
            counts: DeletionCounts(trackers: 11, entries: 1204, total: 1316),
            ownGroups: [.init(name: "Crew km", people: 4), .init(name: "Alone", people: 1), .init(name: "Sunday swims", people: nil)],
            hasSpaces: true, isInOthersGroup: true, isInAtGroup: true, hasChallenges: true, hasLibraryTracker: true, savedToHealth: true, billing: billing)
        #expect(AccountDeletionWords.goes(facts, locale: gb) == [
            "11 trackers, 1,204 entries, your photos, and your check-ins, areas, boards and challenges",
            "Your follows, likes, replies and blocks, your \(Self.app) profile and your settings",
            "Your private space, and what you added to groups and circles",
            "What our server keeps under your account: sign-ins, reminders, reports you sent and supporter status",
            "What’s on this device",
            "2 circles you made, for everyone in them: Crew km (4 people), Sunday swims (we couldn’t see who’s in it).",
            "Challenges you made end for everyone. The trackers people joined with stay theirs.",
            "You stay on the member list of circles you’re in until their owners remove you.",
            "Your support through Stripe ends. The days left aren’t refunded.",
        ])
        #expect(AccountDeletionWords.stays(facts) == [
            "Posts you shared to Bluesky", "Books in Bookhive and films in Popfeed", "What \(Self.app) saved to Apple Health",
            "Atmosphere Groups you started or joined, and your place in them. Leave or delete a group on its page first.",
            "Copies others already made", "What others wrote to you, and reports others sent about you, so they can be looked into",
            "A record of past payments, without your account, so a late notice from Stripe or Apple can’t bring your support back",
            "Server logs and backups, until they run out",
        ])
        facts.counts = DeletionCounts(trackers: 1, entries: 1, total: 2)
        #expect(AccountDeletionWords.goes(facts, locale: gb)[0] == "1 tracker, 1 entry, your photos, and your check-ins, areas, boards and challenges")
        #expect(AccountDeletionWords.confirmLines(facts, locale: gb)[0]
            == "1 tracker and 1 entry, and everything else \(Self.app) keeps in this account. This can’t be undone.")
    }

    /// Only a group that was read, and is its owner alone, ends for nobody else.
    @Test func groupsThatEndForOthers() {
        #expect(AccountDeletionWords.groups([.init(name: "Alone", people: 1)], locale: gb) == nil && AccountDeletionWords.groups([], locale: gb) == nil)
        #expect(AccountDeletionWords.groups([.init(name: "Crew km", people: 2)], locale: gb) == "1 circle you made, for everyone in it: Crew km (2 people).")
    }

    @Test func howLongAHostsLimitMakesIt() {
        for total in [nil, 0, 4500] { #expect(AccountDeletionWords.howLong(total, host: nil) == nil) }
        func words(_ time: String, _ host: String = "Your host") -> String {
            "\(host) may only let an app delete about 5,000 records an hour, so this can take about \(time). "
                + "It isn’t finished until this page says so: keep \(Self.app) on this device until then."
        }
        #expect(AccountDeletionWords.howLong(4501, host: "bsky.social") == words("2 hours", "bsky.social") && AccountDeletionWords.howLong(13500, host: nil) == words("3 hours"))
        #expect(AccountDeletionWords.howLong(31500, host: nil) == words("7 hours") && AccountDeletionWords.howLong(31501, host: nil) == words("2 days"))
    }

    @Test func theConfirmation() {
        func lines(_ counts: DeletionCounts?) -> [String] { AccountDeletionWords.confirmLines(DeletionPageFacts(counts: counts), locale: gb) }
        #expect(AccountDeletionWords.confirmTitle == "Delete your \(Self.app) data?")
        #expect(lines(nil) == ["Everything \(Self.app) keeps in this account. This can’t be undone."])
        #expect(lines(DeletionCounts(trackers: 0, entries: 0, total: 0))
            == ["This account has nothing in it yet. What our server and this device keep goes too. This can’t be undone."])
        #expect(lines(DeletionCounts(trackers: 11, entries: 1204, total: 1316))
            == ["11 trackers and 1,204 entries, and everything else \(Self.app) keeps in this account. This can’t be undone."])
        // What there is none of isn't counted, and what is only in a space is something.
        #expect(lines(DeletionCounts(trackers: 2, entries: 0, total: 2))
            == ["2 trackers, and everything else \(Self.app) keeps in this account. This can’t be undone."])
        #expect(lines(DeletionCounts(trackers: 0, entries: 0, total: 4)) == lines(nil))
        let spaced = DeletionPageFacts(counts: DeletionCounts(trackers: 0, entries: 0, total: 0), hasSpaces: true)
        #expect(AccountDeletionWords.confirmLines(spaced, locale: gb) == lines(nil))
        #expect(AccountDeletionWords.goes(DeletionPageFacts(counts: DeletionCounts(trackers: 0, entries: 1, total: 1)), locale: gb)[0]
            == "1 entry, your photos, and your check-ins, areas, boards and challenges")
        let grouped = DeletionPageFacts(ownGroups: [.init(name: "Crew km", people: nil)])
        #expect(AccountDeletionWords.confirmLines(grouped, locale: gb).last == "1 circle you made, for everyone in it: Crew km (we couldn’t see who’s in it).")
    }

    @Test func theWholeAccount() {
        #expect(AccountDeletionWords.accountLede(host: "bsky.social", handle: "b")
            == "This deletes the account itself: your Bluesky, and what every other Atmosphere app keeps in it. It’s done on bsky.social’s own page, "
            + "with your password and a code by email. Make sure it says @b there, then choose Delete account. Once it’s gone, we delete what our server keeps.")
        #expect(AccountDeletionWords.accountLede(host: nil, handle: nil).contains("on your host’s own page, with your password and a code by email. Make sure it says your handle there") && AccountDeletionWords.open("bsky.social") == "Open bsky.social")
        #expect(AccountDeletionWords.accountStripe == "Your support through Stripe goes on billing unless you delete your \(Self.app) data first.")
        #expect(AccountDeletionWords.accountStripePerhaps == "If you pay for support through Stripe, it goes on billing unless you delete your \(Self.app) data first.")
        #expect(AccountDeletionWords.noPage("bsky.social") == "No such page? Ask bsky.social." && AccountDeletionWords.noPage(nil) == "No such page? Ask your host.")
        #expect(PDSHosts.accountPage(server: "bsky.social", did: Self.alex)?.absoluteString == "https://bsky.social/account")
        for none in ["", "bsky social", "https://evil.example/x?y", "me@evil.example", "evil.example/x", "evil.example?x"] {
            #expect(PDSHosts.accountPage(server: none, did: Self.alex) == nil, "\(none)")
        }
    }

    // MARK: Billing

    @Test func whatGoesOnBilling() throws {
        let now = try at("2026-12-26T12:00:00Z")
        func lines(_ billing: [SupportBill]?, _ store: AppStoreReading = .none) -> [DeletionBillingLine] {
            AccountDeletionWords.billing(billing, store: store, now: now, locale: gb, cal: cal)
        }
        let goesOn = DeletionBillingLine("Apple goes on billing your support until you cancel it.", manages: true)
        #expect(lines([]).isEmpty && lines([SupportBill(provider: "stripe", renews: true)]).isEmpty)
        #expect(lines([SupportBill(provider: "apple", renews: true)]) == [goesOn] && lines([SupportBill(provider: "apple")]) == [goesOn])
        #expect(lines([SupportBill(provider: "apple", renews: false, until: "2027-03-03T12:00:00Z")])
            == [.init("Your App Store support ends on 3 March 2027. Apple won’t bill it again.")])
        #expect(lines([SupportBill(provider: "apple", renews: false, until: "2026-12-30T12:00:00Z")])
            == [.init("Your App Store support ends on 30 December. Apple won’t bill it again.")])
        for until in [nil, "soon"] {
            #expect(lines([SupportBill(provider: "apple", renews: false, until: until)]) == [.init("Your App Store support is ending. Apple won’t bill it again.")])
        }
        #expect(lines([SupportBill(provider: "patreon", renews: false)]) == [], "it has been cancelled there")
        #expect(lines([SupportBill(provider: "patreon")]) == [.init("Patreon goes on billing until you cancel there.")])
        #expect(lines(nil) == [.init("If you pay for support through the App Store or Patreon, it goes on billing until you cancel it there.", manages: true)])
    }

    // MARK: While it goes on, and when it can't

    @Test func eachStatesLine() throws {
        let now = try at("2026-12-26T14:30:00Z")
        func line(_ stage: DeletionStage, _ tries: Int = 1, host: String? = "bsky.social") -> String? {
            AccountDeletionWords.line(stage, host: host, tries: tries, now: now, locale: gb, cal: cal)
        }
        #expect(line(.question) == nil && line(.records) == nil)
        #expect(line(.spaces) == "Deleting your private spaces.")
        #expect(line(.server) == "Deleting what our server keeps. This takes about half a minute.")
        #expect(line(.device) == "Clearing this device.")
        #expect(line(.offline) == "You’re offline. It goes on when you’re back.")
        let limits = "bsky.social limits how much can be deleted at a time. It goes on"
        #expect(try line(.limit(until: at("2026-12-26T15:40:00Z"))) == "\(limits) at about 15:40 if \(Self.app) is still open.")
        #expect(try line(.limit(until: at("2026-12-26T15:40:00Z")), host: nil)?.hasPrefix("Your host limits how much") == true)
        #expect(try line(.limit(until: at("2026-12-27T09:10:00Z"))) == "\(limits) tomorrow at about 9:10 if \(Self.app) is still open.")
        #expect(try line(.limit(until: at("2026-12-28T09:10:00Z"))) == "\(limits) on Monday at about 9:10 if \(Self.app) is still open.")
        let more = " If it keeps failing, write to contact@atpota.to."
        let rows: [(DeletionHalt, String, Bool)] = [
            (.hostSilent, "bsky.social isn’t answering.", true), (.refused(3), "bsky.social refused to delete 3 records.", true),
            (.refused(1), "bsky.social refused to delete 1 record.", true),
            (.deactivated, "Your account is deactivated at bsky.social, so its records can’t be deleted now. "
                + "Reactivate it and come back, or delete the whole account there.", true),
            (.barred, "bsky.social doesn’t let any app change this account now.", true),
            (.scope, "Sign in again first, so \(Self.app) may delete everything it saved.", false),
            (.signedOut(canLeave: false), "Sign in again to go on.", false), (.signedOut(canLeave: true), "Sign in again to go on.", false),
            (.busy, "Something else is still saving \(Self.app) records in this account, such as another device or an agent. "
                + "Close it there, then try again.", false),
            (.spaces, "Your private spaces didn’t load, so they aren’t deleted yet.", true),
            (.server, "Our server isn’t answering, so what it keeps isn’t deleted yet.", true),
            (.device, "This device wouldn’t let go of everything. Try again.", false),
        ]
        for (halt, words, saysMore) in rows {
            #expect(line(.halted(halt), 2) == words)
            #expect(line(.halted(halt), 3) == words + (saysMore ? more : ""))
        }
        #expect(line(.halted(.hostSilent), host: nil) == "Your host isn’t answering.")
    }

    @Test func theFigureAndTheQuestion() {
        #expect(AccountDeletionWords.figure(deleted: 640, total: 1316, locale: gb) == "640 of 1,316 deleted")
        #expect(AccountDeletionWords.figure(deleted: 1400, total: 1316, locale: gb) == "1,400 deleted")
        #expect(AccountDeletionWords.figure(deleted: 640, total: nil, locale: gb) == "640 deleted")
        let since = "Everything \(Self.app) keeps in this account now goes too, also what you saved since."
        for (deleted, gone) in [(0, ""), (1, " 1 record is gone."), (1640, " 1,640 records are gone.")] {
            #expect(AccountDeletionWords.questionLines(deleted: deleted, locale: gb) == ["You started deleting this account’s \(Self.app) data.\(gone)", since])
        }
        #expect(AccountDeletionWords.stopped(0, locale: gb) == "Stopped. No records were deleted.")
        #expect(AccountDeletionWords.stopped(640, locale: gb) == "Stopped. 640 records were deleted." && AccountDeletionWords.stopped(1, locale: gb) == "Stopped. 1 record was deleted.")
        #expect(DeletionButton.allCases.map { AccountDeletionWords.button($0, host: "bsky.social") } == [
            "Go on deleting", "Sign in", "Open bsky.social", "Try again", "Go on without them", "Delete what our server keeps and leave the rest",
            "Not now", "Stop", "Accounts",
        ])
    }

    // MARK: Done (§13.5)

    private func done(_ note: DeletionNote, store: AppStoreReading = .none, next: AccountEntry? = nil) throws -> DeletionDonePage {
        AccountDeletionWords.donePage(note, store: store, next: next, now: try at("2026-12-26T12:00:00Z"), locale: gb, cal: cal)
    }

    /// "Your data is deleted" is said only with nothing left.
    @Test func neverDoneWithSomethingLeft() throws {
        let whole = try done(DeletionNote(host: "bsky.social", billing: []))
        #expect(whole.title == "Your data is deleted" && whole.left.isEmpty)
        #expect(whole.lede == "Your \(Self.app) records, what our server kept under your account and what was on this device are gone. "
            + "Your Atmosphere account is still yours.")
        #expect(whole.notes == [.init("If bsky.social still lists \(Self.app) as a connected app, you can remove it there.")])
        let again = "Sign in here and choose Delete account again."
        let rows: [(DeletionNote.Left, String)] = [
            (.init(records: .refused, count: 3), "3 records bsky.social refused to delete. They’re still in your account."),
            (.init(records: .refused, count: 1), "1 record bsky.social refused to delete. It’s still in your account."),
            (.init(records: .deactivated), "Your records, because your account is deactivated at bsky.social. Reactivate it, sign in here and choose "
                + "Delete account again, or delete the whole account there."),
            (.init(records: .barred), "Your records, because bsky.social doesn’t let any app change this account now. Only bsky.social can delete them."),
            (.init(records: .silent), "Perhaps your records: bsky.social didn’t answer. When it does, sign in here and choose Delete account again."),
            (.init(records: .signin), "Some records in your account. \(again)"), (.init(records: .busy), "Some records in your account. \(again)"),
            (.init(records: .refused), "Some records bsky.social refused to delete. They’re still in your account."),
            (.init(spaces: .known), "Your private spaces: they couldn’t be reached. Sign in here later and choose Delete account again."),
            (.init(spaces: .perhaps), "Any private spaces you have: they couldn’t be reached. Sign in here later and choose Delete account again."),
            (.init(other: ["habit", "target"]), "Records from an early version, which this app can’t delete: habit, target."),
        ]
        for (left, words) in rows {
            let page = try done(DeletionNote(host: "bsky.social", billing: [], left: left))
            #expect(page.title == "Most of your data is deleted" && page.left == [words])
            #expect(page.lede == "What our server kept under your account and what was on this device are gone. This is left:")
        }
        let both = try done(DeletionNote(host: "bsky.social", left: .init(records: .silent, spaces: .known, other: ["habit"])))
        #expect(both.left.count == 3)
    }

    @Test func theDonePagesNotes() throws {
        let next = AccountEntry(did: Self.blair, handle: "blair.example")
        let page = try done(DeletionNote(host: "bsky.social", billing: [SupportBill(provider: "patreon")], stripe: .cancelled, spacesOff: true), next: next)
        #expect(page.notes.map(\.text) == [
            "Your support through Stripe is cancelled.", "Patreon goes on billing until you cancel there.",
            "Private spaces are switched off here at the moment, so none was looked for.",
            "If bsky.social still lists \(Self.app) as a connected app, you can remove it there.", "You’ll carry on as @blair.example.",
        ])
        #expect(try done(DeletionNote(billing: [], stripe: .pending)).notes.map(\.text) == [
            "Your support through Stripe isn’t cancelled yet. We keep trying until it is. If you’re charged again, write to contact@atpota.to.",
            "If your host still lists \(Self.app) as a connected app, you can remove it there.",
        ])
    }

    // MARK: Elsewhere (§13.6, §8)

    @Test func wordsElsewhere() {
        let gone = "@b.example’s \(Self.app) data was deleted, so it’s signed out and cleared here."
        #expect(AccountDeletionWords.heard(handle: "b.example", unsent: 0, locale: gb) == gone)
        #expect(AccountDeletionWords.heard(handle: "b.example", unsent: 5, locale: gb) == "\(gone) 5 changes that were never sent are gone.")
        #expect(AccountDeletionWords.heard(handle: "b.example", unsent: 1, locale: gb) == "\(gone) 1 change that was never sent is gone.")
        #expect(AccountDeletionWords.heard(handle: nil, unsent: 0, locale: gb).hasPrefix("This account’s \(Self.app) data was deleted"))
        #expect(AccountDeletionWords.emptied(5, locale: gb) == "This account’s \(Self.app) data was deleted, so 5 changes waiting here weren’t sent.")
        #expect(AccountDeletionWords.emptied(1, locale: gb) == "This account’s \(Self.app) data was deleted, so 1 change waiting here wasn’t sent.")
        #expect(AccountDeletionWords.accountsRow == "Deleting isn’t finished" && AccountDeletionWords.welcomeRow == "Deleting isn’t finished. Sign in to go on.")
        #expect(AccountDeletionWords.meanwhile == "You’re deleting this account’s data.")
        let b = AccountEntry(did: Self.blair, handle: "b")
        #expect(AccountDeletionWords.forget(.unsent(3), b, locale: gb) == "@b has 3 changes that were never sent. Forget it again to lose them.")
        #expect(AccountDeletionWords.forget(.unsent(1), b, locale: gb) == "@b has 1 change that was never sent. Forget it again to lose it.")
        #expect(AccountDeletionWords.forget(.deleting, b, locale: gb) == "Deleting @b isn’t finished. Forget it again to leave the rest in the account.")
        #expect(AccountDeletionWords.forget(.stuck, b, locale: gb) == "This device wouldn’t let go of everything. Try again.")
        #expect(AccountDeletionWords.forget(.forgotten, b, locale: gb) == nil && AccountDeletionWords.forget(.refused, b, locale: gb) == nil)
    }
}

/// A device that keeps nothing it is given.
private struct FullKeyValueStore: KeyValueStore {
    func string(forKey _: String) -> String? { nil }
    func data(forKey _: String) -> Data? { nil }
    func setString(_: String?, forKey _: String) {}
    func setData(_: Data?, forKey _: String) {}
    func removeAll(withPrefix _: String) {}
    func keys(withPrefix _: String) -> [String] { [] }
}
