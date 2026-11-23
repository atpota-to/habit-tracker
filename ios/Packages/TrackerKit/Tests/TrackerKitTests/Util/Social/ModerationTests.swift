import Foundation
import Testing
import TrackerKit

/// 06 §5.5 (check-moderation's report groups), then every row of
/// `js-social-basics-moderation.json`.
@Suite struct ModerationTests {
    private static let me = "did:plc:alexrivera"
    private static let mira = "did:plc:miraokafor"
    private static let entryUri = "at://\(mira)/to.atpota.tracker.entry/3kabc"
    private static let trackerUri = "at://\(mira)/to.atpota.tracker.number/3ktrk"
    private static let commentUri = "at://\(mira)/to.atpota.tracker.comment/3kcom"
    private static let challengeUri = "at://\(mira)/to.atpota.tracker.challenge/3kchl"
    private static let longReply = "This is a very long reply that keeps on going well past the length a single line can carry"

    private static let account = ReportTarget(type: .account, did: mira, handle: "miraokafor.bsky.social", name: "Mira Okafor")
    private static let tracker = ReportTarget(
        type: .tracker, did: mira, uri: trackerUri, collection: TrackerCollection.number.nsid, handle: "miraokafor.bsky.social",
        name: "Mira Okafor", label: "Morning run")
    private static let entry = ReportTarget(
        type: .entry, did: mira, uri: entryUri, collection: TrackerCollection.entry.nsid, name: "Mira Okafor", label: "Run 8.4 km")
    private static let reply = ReportTarget(
        type: .comment, did: mira, uri: commentUri, collection: TrackerCollection.comment.nsid, name: "Sam Lee",
        label: "Dry at last. Same loop tomorrow?")
    private static let challenge = ReportTarget(
        type: .challenge, did: mira, uri: challengeUri, collection: TrackerCollection.challenge.nsid, label: "Autumn kilometres")
    private static var note: ReportTarget {
        var t = reply
        t.noun = "note"
        return t
    }

    /// A copy of `target` with one change.
    private static func with(_ target: ReportTarget, _ change: (inout ReportTarget) -> Void) -> ReportTarget {
        var t = target
        change(&t)
        return t
    }

    // MARK: 06 §5.5

    @Test func theTypesAreTheBackends() {
        #expect(ReportType.allCases.map(\.rawValue) == ["account", "tracker", "entry", "comment", "challenge"])
        #expect(Self.tracker.type == "tracker")
        #expect(ReportTarget(type: "entry", did: "d") == ReportTarget(type: .entry, did: "d"))
    }

    @Test func whoIsTheHandleElseTheNameElseThisAccount() {
        #expect(Moderation.whoWords(PersonRef(handle: "@miraokafor.bsky.social")) == "@miraokafor.bsky.social")
        #expect(Moderation.whoWords(PersonRef(handle: "miraokafor.bsky.social", name: "Mira Okafor")) == "@miraokafor.bsky.social")
        #expect(Moderation.whoWords(PersonRef(name: "Mira Okafor")) == "Mira Okafor")
        #expect(Moderation.whoWords(PersonRef()) == "this account")
        #expect(Moderation.whoWords(nil) == "this account")
    }

    @Test func aPersonIsNamedOneWay() {
        #expect(Moderation.personWords(PersonRef(handle: "miraokafor.bsky.social", name: "Mira Okafor")) == "Mira Okafor")
        #expect(Moderation.personWords(PersonRef(handle: "@miraokafor.bsky.social")) == "@miraokafor.bsky.social")
        // A placeholder is not a name, and neither is a handle passed as one.
        #expect(Moderation.personWords(PersonRef(handle: "sam.bsky.social", name: "Someone")) == "@sam.bsky.social")
        #expect(Moderation.personWords(PersonRef(name: "@sam.bsky.social")) == "this account")
        #expect(Moderation.personWords(PersonRef()) == "this account")
        #expect(Moderation.personWords(nil) == "this account")
        // The DID and the avatar are carried, never said.
        #expect(Moderation.personWords(PersonRef(did: Self.mira, avatar: "https://x/a.jpg")) == "this account")
    }

    @Test func aNameAndAHandleAreCleanedFirst() {
        #expect(Moderation.personWords(PersonRef(name: "  Mira \n  Okafor ")) == "Mira Okafor")
        #expect(Moderation.whoWords(PersonRef(handle: " @mira.test ")) == "@mira.test")
        // One "@" comes off, not two.
        #expect(Moderation.whoWords(PersonRef(handle: "@@x")) == "@@x")
        #expect(Moderation.whoWords(PersonRef(handle: "@")) == "this account")
        #expect(Moderation.whoWords(PersonRef(handle: "  ", name: " ")) == "this account")
        // "Someone" is the placeholder only when that is the whole name, as written.
        #expect(Moderation.personWords(PersonRef(handle: "sam.test", name: " Someone ")) == "@sam.test")
        #expect(Moderation.personWords(PersonRef(handle: "sam.test", name: "someone")) == "someone")
        #expect(Moderation.personWords(PersonRef(handle: "sam.test", name: "Someone else")) == "Someone else")
        // An accent typed after the "@" does not hide it.
        #expect(Moderation.personWords(PersonRef(handle: "sam.test", name: "@\u{301}x")) == "@sam.test")
        #expect(Moderation.whoWords(PersonRef(handle: "@\u{301}x")).unicodeScalars.elementsEqual("@\u{301}x".unicodeScalars))
    }

    @Test func theWordsBesideABlock() {
        let on = Moderation.blockWords(following: true)
        let off = Moderation.blockWords(following: false)
        #expect(on == "You won’t see each other’s check-ins, likes or replies here, and you’ll stop following them. They aren’t told, but blocks are public records, as on Bluesky.")
        #expect(off == "You won’t see each other’s check-ins, likes or replies here. They aren’t told, but blocks are public records, as on Bluesky.")
        #expect(Moderation.blockWords() == off)
        #expect(on.contains("stop following them"))
        #expect(!off.contains("following"))
        for words in [on, off] {
            #expect(words.contains("public record"))
            #expect(words.contains("aren’t told"))
        }
    }

    @Test func neverYourOwnAndNothingWithoutARecord() {
        for target in [Self.account, Self.tracker, Self.entry, Self.reply, Self.challenge] {
            #expect(Moderation.canReportTarget(target, viewerDid: Self.me), "\(target.type) by someone else")
            #expect(!Moderation.canReportTarget(Self.with(target) { $0.did = Self.me }, viewerDid: Self.me), "your own \(target.type)")
        }
        #expect(!Moderation.canReportTarget(Self.with(Self.entry) { $0.uri = nil }, viewerDid: Self.me))
        #expect(!Moderation.canReportTarget(Self.with(Self.entry) { $0.uri = "https://example.com" }, viewerDid: Self.me))
        #expect(!Moderation.canReportTarget(ReportTarget(type: "post", did: Self.mira, uri: Self.entryUri), viewerDid: Self.me))
        #expect(!Moderation.canReportTarget(ReportTarget(type: .account), viewerDid: Self.me))
        #expect(!Moderation.canReportTarget(ReportTarget(type: .account, did: ""), viewerDid: Self.me))
        #expect(!Moderation.canReportTarget(nil, viewerDid: Self.me))
        // Signed-out callers still get a decision.
        #expect(Moderation.canReportTarget(Self.account, viewerDid: nil))
        #expect(Moderation.canReportTarget(Self.account, viewerDid: ""))
    }

    @Test func theViewersOwnIsComparedAsWritten() {
        // JS `===`: the Kelvin sign is not "K", and two spellings of one accent are two DIDs.
        let kelvin = ReportTarget(type: .account, did: "did:plc:Kelvin")
        #expect(!Moderation.canReportTarget(kelvin, viewerDid: "did:plc:Kelvin"))
        #expect(Moderation.canReportTarget(kelvin, viewerDid: "did:plc:\u{212A}elvin"))
        #expect(Moderation.canReportTarget(ReportTarget(type: .account, did: "did:plc:e\u{301}"), viewerDid: "did:plc:\u{E9}"))
        // A type is one of the five, spelled exactly, and an at-uri starts with those five bytes:
        // an accent typed after them does not hide them, as it would from `hasPrefix`.
        #expect(!Moderation.canReportTarget(Self.with(Self.entry) { $0.type = "trac\u{212A}er" }, viewerDid: Self.me))
        #expect(Moderation.reportTitle(Self.with(Self.tracker) { $0.type = "trac\u{212A}er" }) == "Report")
        #expect(Moderation.canReportTarget(Self.with(Self.entry) { $0.uri = "at://\u{301}x" }, viewerDid: Self.me))
        #expect(!Moderation.canReportTarget(Self.with(Self.entry) { $0.uri = " at://x" }, viewerDid: Self.me))
        #expect(!Moderation.canReportTarget(Self.with(Self.entry) { $0.uri = "AT://x" }, viewerDid: Self.me))
    }

    @Test func theSubjectAReportSends() {
        #expect(Moderation.reportSubject(Self.account) == ReportSubject(type: .account, did: Self.mira))
        #expect(Moderation.reportSubject(Self.reply)
            == ReportSubject(type: .comment, did: Self.mira, uri: Self.commentUri, collection: "to.atpota.tracker.comment"))
        #expect(Moderation.reportSubject(Self.with(Self.entry) { $0.collection = nil })
            == ReportSubject(type: .entry, did: Self.mira, uri: Self.entryUri, collection: nil))
        #expect(Moderation.reportSubject(Self.with(Self.entry) { $0.collection = "" })?.collection == nil)
        #expect(Moderation.reportSubject(Self.with(Self.entry) { $0.uri = nil }) == nil)
        #expect(Moderation.reportSubject(nil) == nil)
        // It does not ask whose it is: your own thing still has a subject.
        #expect(Moderation.reportSubject(Self.with(Self.entry) { $0.did = Self.me })?.did == Self.me)
        // An account is its DID alone, whatever record the target also names.
        #expect(Moderation.reportSubject(Self.with(Self.account) { $0.uri = Self.entryUri; $0.collection = "x" })
            == ReportSubject(type: .account, did: Self.mira))
    }

    @Test func theTitleNamesWhatIsReported() {
        #expect(Moderation.reportTitle(Self.account) == "Report Mira Okafor")
        #expect(Moderation.reportTitle(ReportTarget(type: .account, did: Self.mira, handle: "miraokafor.bsky.social")) == "Report @miraokafor.bsky.social")
        #expect(Moderation.reportTitle(ReportTarget(type: .account, did: Self.mira)) == "Report this account")
        #expect(Moderation.reportTitle(Self.tracker) == "Report “Morning run”")
        #expect(Moderation.reportTitle(Self.with(Self.tracker) { $0.label = nil; $0.trackerName = "Garden log" }) == "Report “Garden log”")
        #expect(Moderation.reportTitle(Self.with(Self.tracker) { $0.label = nil }) == "Report this tracker")
        #expect(Moderation.reportTitle(Self.entry) == "Report this check-in")
        #expect(Moderation.reportTitle(Self.reply) == "Report this reply")
        #expect(Moderation.reportTitle(Self.note) == "Report this note")
        #expect(Moderation.reportTitle(Self.challenge) == "Report this challenge")
        #expect(Moderation.reportTitle(nil) == "Report")
        #expect(Moderation.reportTitle(ReportTarget(type: "post", did: Self.mira)) == "Report")
        // A label of nothing but spaces is still the label: the older name is not asked.
        #expect(Moderation.reportTitle(Self.with(Self.tracker) { $0.label = "   "; $0.trackerName = "Garden log" }) == "Report this tracker")
        #expect(Moderation.reportTitle(Self.with(Self.reply) { $0.noun = "Note" }) == "Report this reply")
    }

    @Test func theDetailLineSaysWhichOneAndWhose() {
        #expect(Moderation.reportDetail(Self.account) == "@miraokafor.bsky.social")
        #expect(Moderation.reportDetail(ReportTarget(type: .account, did: Self.mira, name: "Mira Okafor")) == "")
        #expect(Moderation.reportDetail(ReportTarget(type: .account, did: Self.mira, handle: "miraokafor.bsky.social")) == "")
        #expect(Moderation.reportDetail(Self.tracker) == "By Mira Okafor")
        #expect(Moderation.reportDetail(Self.entry) == "Run 8.4 km · Mira Okafor")
        #expect(Moderation.reportDetail(Self.with(Self.entry) { $0.name = nil; $0.handle = "miraokafor.bsky.social" })
            == "Run 8.4 km · @miraokafor.bsky.social")
        #expect(Moderation.reportDetail(Self.reply) == "“Dry at last. Same loop tomorrow?” · Sam Lee")
        #expect(Moderation.reportDetail(Self.challenge) == "Autumn kilometres")
        #expect(Moderation.reportDetail(Self.with(Self.challenge) { $0.name = "Ana Ruiz" }) == "Autumn kilometres · made by Ana Ruiz")
        let long = Moderation.reportDetail(Self.with(Self.reply) { $0.label = Self.longReply })
        #expect(long == "“This is a very long reply that keeps on going well past…” · Sam Lee")
        #expect(JSText.utf16Count(long) < 90)
        #expect(Moderation.reportDetail(nil) == "")
        #expect(Moderation.reportDetail(ReportTarget(type: "post", did: Self.mira, name: "Mira Okafor", label: "x")) == "")
        // Only a tracker reads the older name, and an entry with neither part says nothing.
        #expect(Moderation.reportDetail(Self.with(Self.entry) { $0.label = nil; $0.trackerName = "Garden log" }) == "Mira Okafor")
        #expect(Moderation.reportDetail(ReportTarget(type: .entry, did: Self.mira, uri: Self.entryUri)) == "")
        #expect(Moderation.reportDetail(ReportTarget(type: .tracker, did: Self.mira, uri: Self.trackerUri)) == "")
    }

    @Test func ownerWords() {
        #expect(Moderation.ownerWords(Self.account) == "Mira Okafor")
        #expect(Moderation.ownerWords(ReportTarget(type: .entry, handle: "@mira.test")) == "@mira.test")
        // Unlike personWords, the name is taken as it is.
        #expect(Moderation.ownerWords(ReportTarget(type: .entry, handle: "sam.test", name: "Someone")) == "Someone")
        #expect(Moderation.ownerWords(ReportTarget(type: .entry)) == "")
        #expect(Moderation.ownerWords(nil) == "")
    }

    @Test func aSnippetIsCutOnAWord() {
        #expect(Moderation.snippet("short one") == "short one")
        #expect(Moderation.snippet("one two three, four five six seven eight nine ten eleven twelve", max: 30) == "one two three, four five six…")
        #expect(Moderation.snippet(String(repeating: "a", count: 68)) == String(repeating: "a", count: 59) + "…")
        #expect(Moderation.snippet("  a   b  ") == "a b")
        #expect(Moderation.snippet(nil) == "")
        // check-moderation's row: it ends with the ellipsis, fits, and holds no doubled space.
        let cut = Moderation.snippet("one two three four five six seven eight nine ten eleven twelve thirteen", max: 30)
        #expect(cut == "one two three four five six…")
        #expect(cut.hasSuffix("…") && JSText.utf16Count(cut) <= 30 && !cut.contains("  "))
    }

    @Test func aSnippetCountsUTF16Units() {
        // 60 units fit; 61 are cut to 59 and the ellipsis.
        #expect(Moderation.snippet(String(repeating: "x", count: 60)) == String(repeating: "x", count: 60))
        #expect(Moderation.snippet(String(repeating: "x", count: 61)) == String(repeating: "x", count: 59) + "…")
        #expect(Moderation.snippet(String(repeating: "😀", count: 30)) == String(repeating: "😀", count: 30))
        // 31 faces are 62 units. The cut at 59 falls inside the thirtieth, whose first half is left out.
        #expect(Moderation.snippet(String(repeating: "😀", count: 31)) == String(repeating: "😀", count: 29) + "…")
        // The space counts only when it is past the half of max.
        #expect(Moderation.snippet("aaaa bbbbbbbb", max: 10) == "aaaa bbbb…")
        #expect(Moderation.snippet("aaaaa bbbbbbb", max: 10) == "aaaaa bbb…")
        #expect(Moderation.snippet("aaaaaa bbbbbb", max: 10) == "aaaaaa…")
        // What the tail drops.
        #expect(Moderation.snippet("aaaaaaaa,.;:!?-b", max: 10) == "aaaaaaaa…")
        #expect(Moderation.snippet("aaaaaaaa…bbbbbbb", max: 10) == "aaaaaaaa……")
    }

    @Test func aCutInsideAPairLeavesItsFirstHalfOut() {
        // JS keeps the half, which stops the trailing drop: the comma and the space stay.
        #expect(Moderation.snippet("a, 😀bbbbbbb", max: 5) == "a, …")
        // With no pair in the way they go.
        #expect(Moderation.snippet("a, -bbbbbbb", max: 5) == "a…")
        // Past the half of max the cut steps back to the space, before the pair.
        #expect(Moderation.snippet("aaaaaaa, 😀bb", max: 11) == "aaaaaaa…")
    }

    @Test func aLimitNoCallerPasses() {
        // The JS answers these too; the port follows it and never traps.
        #expect(Moderation.snippet("abc def", max: 0) == "abc…")
        #expect(Moderation.snippet("abc def", max: 1) == "…")
        #expect(Moderation.snippet("abc def", max: -1) == "abc…")
        #expect(Moderation.snippet("", max: -1) == "…")
        #expect(Moderation.snippet("abc def", max: .min) == "…")
        #expect(Moderation.snippet("abc def", max: .max) == "abc def")
    }

    @Test func whatAFailedSendMeans() {
        #expect(Moderation.reportFailure(status: nil, code: nil, online: false) == .offline)
        #expect(Moderation.reportFailure(status: 503, code: "not_configured") == .unavailable)
        #expect(Moderation.reportFailure(status: nil, code: "not-configured") == .unavailable)
        #expect(Moderation.reportFailure(status: 401, code: nil) == .signedOut)
        #expect(Moderation.reportFailure(status: 500, code: nil) == .error)
        #expect(Moderation.reportFailure(status: 429, code: "rate_limited") == .rateLimited)
        #expect(Moderation.reportFailure(status: 429, code: nil) == .rateLimited)
        #expect(Moderation.reportFailure(status: nil, code: "rate_limited") == .rateLimited)
        // A fetch that threw has neither.
        #expect(Moderation.reportFailure(status: nil, code: nil) == .error)
        // Offline is asked first, then nowhere to keep it, then the lapsed session.
        #expect(Moderation.reportFailure(status: 401, code: "not_configured", online: false) == .offline)
        #expect(Moderation.reportFailure(status: 401, code: "not_configured") == .unavailable)
        #expect(Moderation.reportFailure(status: 401, code: "rate_limited") == .signedOut)
        #expect(ReportFailure.allCases.map(\.rawValue) == ["offline", "unavailable", "signed-out", "rate-limited", "error"])
        for failure in ReportFailure.allCases {
            #expect(!failure.words.isEmpty)
        }
        #expect(!ReportFailure.unavailable.words.lowercased().contains("server"))
        #expect(ReportFailure.signedOut.words.contains("kept"))
    }

    @Test func theFailureWords() {
        #expect(ReportFailure.offline.words == "Reporting needs a connection. Send it once you’re back online.")
        #expect(ReportFailure.unavailable.words == "Reporting isn’t available in this app yet, so it can’t be sent.")
        #expect(ReportFailure.signedOut.words == "Your sign-in has lapsed. Sign in again, then send it: what you chose here is kept.")
        #expect(ReportFailure.rateLimited.words == "You’ve sent a lot of reports in a short time. Try again in a while.")
        #expect(ReportFailure.error.words == "Couldn’t send the report. Try again.")
    }

    @Test func anUnsentReportWaitsUnderOneKeyPerThing() {
        #expect(Moderation.reportDraftKey(Self.account) == "report-draft:account:did:plc:miraokafor")
        #expect(Moderation.reportDraftKey(Self.entry) == "report-draft:entry:at://did:plc:miraokafor/to.atpota.tracker.entry/3kabc")
        #expect(Moderation.reportDraftKey(Self.entry) != Moderation.reportDraftKey(Self.reply))
        #expect(Moderation.reportDraftKey(ReportTarget(type: .tracker, did: "d")) == "report-draft:tracker:d")
        #expect(Moderation.reportDraftKey(nil) == "")
        #expect(Moderation.reportDraftKey(ReportTarget(type: "", did: "d")) == "")
        #expect(Moderation.reportDraftKey(ReportTarget(type: .entry, uri: Self.entryUri)) == "")
        // An account is kept by its DID even when the target names a record, and any type is a key.
        #expect(Moderation.reportDraftKey(Self.with(Self.account) { $0.uri = Self.entryUri }) == "report-draft:account:did:plc:miraokafor")
        #expect(Moderation.reportDraftKey(ReportTarget(type: "post", did: "d", uri: "")) == "report-draft:post:d")
    }

    @Test func reportCopyIsSentenceCaseWithNoDashAndNoExclamation() {
        let targets = [Self.account, Self.tracker, Self.entry, Self.reply, Self.note, Self.challenge]
        let words = targets.flatMap { [Moderation.reportTitle($0), Moderation.reportDetail($0)] }
            + ReportFailure.allCases.map(\.words)
            + [Moderation.blockWords(following: true), Moderation.blockWords(following: false)]
        for line in words where !line.isEmpty {
            #expect(!line.contains("\u{2014}"), "em dash in \(line)")
            #expect(!line.contains("!"), "exclamation in \(line)")
            let first = line.unicodeScalars.first
            let opens = first.map { ("A"..."Z").contains($0) || $0 == "\u{201C}" || $0 == "@" } ?? false
            #expect(opens, "sentence case: \(line)")
        }
    }

    @Test func aTargetAndASubjectRoundTripAsJSON() throws {
        let data = try JSONEncoder().encode(Self.note)
        #expect(try JSONDecoder().decode(ReportTarget.self, from: data) == Self.note)
        let subject = try #require(Moderation.reportSubject(Self.reply))
        let object = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(subject))
        #expect(object == ["type": "comment", "did": .string(Self.mira), "uri": .string(Self.commentUri), "collection": "to.atpota.tracker.comment"])
        // An account's subject holds no uri and no collection key.
        let account = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(ReportSubject(type: .account, did: Self.mira)))
        #expect(account == ["type": "account", "did": .string(Self.mira)])
    }

    // MARK: js-social-basics-moderation.json

    @Test func theConstantsAreTheWebs() throws {
        let fixture: JSModerationFixture = try JSSocialBasicsFixture.load("js-social-basics-moderation")
        #expect(fixture.types == ReportType.allCases.map(\.rawValue))
        #expect(fixture.failureWords == Dictionary(uniqueKeysWithValues: ReportFailure.allCases.map { ($0.rawValue, $0.words) }))
        var mismatches = Mismatches()
        for row in fixture.block {
            let words = row.following.map { Moderation.blockWords(following: $0) } ?? Moderation.blockWords()
            mismatches.checkText(words, row.words, "blockWords(following: \(row.following.map(String.init) ?? "none"))")
        }
        mismatches.report("blockWords")
    }

    @Test func everyPersonRowMatchesJS() throws {
        let fixture: JSModerationFixture = try JSSocialBasicsFixture.load("js-social-basics-moderation")
        var mismatches = Mismatches()
        for row in fixture.person {
            let person = row.p.map { PersonRef(handle: $0.handle, name: $0.name) }
            let target = row.p.map { ReportTarget(type: "", handle: $0.handle, name: $0.name) }
            let what = "handle \(Self.show(row.p?.handle)), name \(Self.show(row.p?.name))"
            mismatches.checkText(Moderation.whoWords(person), row.who, "whoWords(\(what))")
            mismatches.checkText(Moderation.personWords(person), row.person, "personWords(\(what))")
            mismatches.checkText(Moderation.ownerWords(target), row.owner, "ownerWords(\(what))")
        }
        mismatches.report("whoWords, personWords and ownerWords")
    }

    @Test func everySnippetRowMatchesJS() throws {
        let fixture: JSModerationFixture = try JSSocialBasicsFixture.load("js-social-basics-moderation")
        var mismatches = Mismatches()
        var lone = 0
        for row in fixture.snippet {
            // A row marked `lone` is the JS's text without the half pair it kept: what the port answers.
            if row.lone == true { lone += 1 }
            let got = row.max.map { Moderation.snippet(row.text, max: $0) } ?? Moderation.snippet(row.text)
            mismatches.checkText(got, row.r, "snippet(\(Self.show(row.text)), max: \(row.max.map(String.init) ?? "none"))")
        }
        mismatches.report("snippet")
        #expect(lone > 0, "no row cuts inside a surrogate pair")
    }

    @Test func everyTargetRowMatchesJS() throws {
        let fixture: JSModerationFixture = try JSSocialBasicsFixture.load("js-social-basics-moderation")
        var mismatches = Mismatches()
        var reportable = 0
        for (index, row) in fixture.target.enumerated() {
            let target = row.t?.target
            let what = "row \(index) (\(Self.show(row.t?.type)), viewer \(Self.show(row.viewer)))"
            mismatches.check(Moderation.canReportTarget(target, viewerDid: row.viewer), row.can, "canReportTarget \(what)")
            mismatches.checkText(Self.spelled(Moderation.reportSubject(target)), Self.spelled(row.subject), "reportSubject \(what)")
            mismatches.checkText(Moderation.reportTitle(target), row.title, "reportTitle \(what)")
            mismatches.checkText(Moderation.reportDetail(target), row.detail, "reportDetail \(what)")
            mismatches.checkText(Moderation.reportDraftKey(target), row.key, "reportDraftKey \(what)")
            if row.can { reportable += 1 }
        }
        mismatches.report("canReportTarget, reportSubject, reportTitle, reportDetail and reportDraftKey")
        #expect(reportable > 0 && reportable < fixture.target.count, "the rows hold both answers")
    }

    @Test func everyFailureRowMatchesJS() throws {
        let fixture: JSModerationFixture = try JSSocialBasicsFixture.load("js-social-basics-moderation")
        var mismatches = Mismatches()
        for row in fixture.failure {
            let got = row.online.map { Moderation.reportFailure(status: row.status, code: row.code, online: $0) }
                ?? Moderation.reportFailure(status: row.status, code: row.code)
            mismatches.check(got.rawValue, row.r,
                             "reportFailure(status: \(row.status.map(String.init) ?? "none"), code: \(Self.show(row.code)), online: \(row.online.map(String.init) ?? "none"))")
        }
        mismatches.report("reportFailure")
    }

    // MARK: Helpers

    private static func show(_ s: String?) -> String {
        s.map { "\"\($0)\"" } ?? "nil"
    }

    /// A subject as one line, so two can be compared by code unit.
    private static func spelled(_ subject: ReportSubject?) -> String? {
        subject.map { "\($0.type.rawValue) | \($0.did) | \(show($0.uri)) | \(show($0.collection))" }
    }
}
