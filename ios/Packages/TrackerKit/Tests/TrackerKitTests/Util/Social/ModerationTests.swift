// The words and subject of a report (docs/ios/port/06-utils-social.md §5.5;
// scripts/check-moderation.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ModerationTests {
    private static let mira = "did:plc:miraokafor", me = "did:plc:alexrivera"
    private static let handle = "miraokafor.bsky.social"
    private static func uri(_ kind: String, _ rkey: String) -> String { "at://\(mira)/app.ethogram.\(kind)/\(rkey)" }
    private static func target(_ type: String, _ kind: String, _ rkey: String, handle: String? = nil, name: String? = nil,
                               label: String? = nil, noun: String? = nil) -> ReportTarget {
        ReportTarget(type: type, did: mira, uri: uri(kind, rkey), collection: "app.ethogram.\(kind)", handle: handle,
                     name: name, label: label, noun: noun)
    }

    private static let account = ReportTarget(type: "account", did: mira, handle: handle, name: "Mira Okafor")
    private static let tracker = target("tracker", "number", "3ktrk", handle: handle, name: "Mira Okafor", label: "Morning run")
    private static let entry = target("entry", "entry", "3kabc", name: "Mira Okafor", label: "Run 8.4 km")
    private static let reply = target("comment", "comment", "3kcom", name: "Sam Lee", label: "Dry at last. Same loop tomorrow?")
    private static let note = target("comment", "comment", "3kcom", name: "Sam Lee", label: "Dry at last. Same loop tomorrow?", noun: "note")
    private static let challenge = target("challenge", "challenge", "3kchl", label: "Autumn kilometres")
    private static let all = [account, tracker, entry, reply, note, challenge]

    // MARK: People

    @Test func whoAndPersonWords() {
        #expect(Moderation.whoWords(PersonRef(handle: "@miraokafor.bsky.social")) == "@miraokafor.bsky.social")
        #expect(Moderation.whoWords(PersonRef(name: "Mira Okafor")) == "Mira Okafor")
        #expect(Moderation.whoWords(PersonRef()) == "this account")
        #expect(Moderation.whoWords(nil) == "this account")
        #expect(Moderation.personWords(PersonRef(handle: Self.handle, name: "Mira Okafor")) == "Mira Okafor")
        #expect(Moderation.personWords(PersonRef(handle: "@miraokafor.bsky.social")) == "@miraokafor.bsky.social")
        #expect(Moderation.personWords(PersonRef(handle: "sam.bsky.social", name: "Someone")) == "@sam.bsky.social")
        #expect(Moderation.personWords(PersonRef(name: "@sam.bsky.social")) == "this account")
        #expect(Moderation.personWords(PersonRef()) == "this account")
        #expect(Moderation.personWords(PersonRef(name: "  Mira \n Okafor ")) == "Mira Okafor")
    }

    @Test func blockLine() {
        #expect(Moderation.blockWords(following: true)
            == "You won’t see each other’s check-ins, likes or replies here, and you’ll stop following them. They aren’t told, but blocks are public records, as on Bluesky.")
        let line = "You won’t see each other’s check-ins, likes or replies here. They aren’t told, but blocks are public records, as on Bluesky."
        #expect(Moderation.blockWords(following: false) == line)
        #expect(Moderation.blockWords() == line)
    }

    // MARK: What can be reported

    @Test func reportable() {
        for t in [Self.account, Self.tracker, Self.entry, Self.reply, Self.challenge] {
            #expect(Moderation.canReportTarget(t, viewerDid: Self.me), "\(t.type)")
            var own = t
            own.did = Self.me
            #expect(!Moderation.canReportTarget(own, viewerDid: Self.me), "\(t.type)")
        }
        var bad = Self.entry
        bad.uri = nil
        #expect(!Moderation.canReportTarget(bad, viewerDid: Self.me))
        bad.uri = "https://example.com"
        #expect(!Moderation.canReportTarget(bad, viewerDid: Self.me))
        var inSpace = Self.entry
        inSpace.uri = "at:space/did:plc:me/app.ethogram.group/3kgrp/did:plc:mira/app.ethogram.entry/3kabc"
        #expect(Moderation.canReportTarget(inSpace, viewerDid: Self.me), "a member's row in a group's space")
        bad = Self.entry
        bad.type = "post"
        #expect(!Moderation.canReportTarget(bad, viewerDid: Self.me))
        #expect(!Moderation.canReportTarget(ReportTarget(type: "account", did: nil), viewerDid: Self.me))
        #expect(!Moderation.canReportTarget(nil, viewerDid: Self.me))
        #expect(Moderation.canReportTarget(Self.account, viewerDid: nil))
        #expect(ReportType.allCases.map(\.rawValue) == ["account", "tracker", "entry", "comment", "challenge"])
    }

    @Test func subjects() {
        #expect(Moderation.reportSubject(Self.account) == ReportSubject(type: .account, did: Self.mira))
        #expect(Moderation.reportSubject(Self.reply)
            == ReportSubject(type: .comment, did: Self.mira, uri: Self.uri("comment", "3kcom"), collection: "app.ethogram.comment"))
        var bare = Self.entry
        bare.collection = nil
        #expect(Moderation.reportSubject(bare) == ReportSubject(type: .entry, did: Self.mira, uri: Self.uri("entry", "3kabc")))
        bare.uri = nil
        #expect(Moderation.reportSubject(bare) == nil)
        #expect(Moderation.reportSubject(nil) == nil)
    }

    // MARK: The sheet's words

    @Test func titles() {
        #expect(Moderation.reportTitle(Self.account) == "Report Mira Okafor")
        #expect(Moderation.reportTitle(ReportTarget(type: "account", did: Self.mira, handle: Self.handle)) == "Report @miraokafor.bsky.social")
        #expect(Moderation.reportTitle(ReportTarget(type: "account", did: Self.mira)) == "Report this account")
        #expect(Moderation.reportTitle(Self.tracker) == "Report “Morning run”")
        #expect(Moderation.reportTitle(ReportTarget(type: "tracker", did: Self.mira, trackerName: "Garden log")) == "Report “Garden log”")
        #expect(Moderation.reportTitle(ReportTarget(type: "tracker", did: Self.mira)) == "Report this tracker")
        #expect(Moderation.reportTitle(Self.entry) == "Report this check-in")
        #expect(Moderation.reportTitle(Self.reply) == "Report this reply")
        #expect(Moderation.reportTitle(Self.note) == "Report this note")
        #expect(Moderation.reportTitle(Self.challenge) == "Report this challenge")
        #expect(Moderation.reportTitle(nil) == "Report")
        #expect(Moderation.reportTitle(ReportTarget(type: "post", did: Self.mira)) == "Report")
    }

    @Test func details() {
        #expect(Moderation.reportDetail(Self.account) == "@miraokafor.bsky.social")
        #expect(Moderation.reportDetail(ReportTarget(type: "account", did: Self.mira, name: "Mira Okafor")) == "")
        #expect(Moderation.reportDetail(ReportTarget(type: "account", did: Self.mira, handle: Self.handle)) == "")
        #expect(Moderation.reportDetail(Self.tracker) == "By Mira Okafor")
        #expect(Moderation.reportDetail(Self.entry) == "Run 8.4 km · Mira Okafor")
        var other = Self.entry
        other.name = nil
        other.handle = Self.handle
        #expect(Moderation.reportDetail(other) == "Run 8.4 km · @miraokafor.bsky.social")
        #expect(Moderation.reportDetail(Self.reply) == "“Dry at last. Same loop tomorrow?” · Sam Lee")
        #expect(Moderation.reportDetail(Self.challenge) == "Autumn kilometres")
        other = Self.challenge
        other.name = "Ana Ruiz"
        #expect(Moderation.reportDetail(other) == "Autumn kilometres · made by Ana Ruiz")
        other = Self.reply
        other.label = "This is a very long reply that keeps on going well past the length a single line can carry"
        #expect(Moderation.reportDetail(other) == "“This is a very long reply that keeps on going well past…” · Sam Lee")
        #expect(Moderation.reportDetail(nil) == "")
    }

    @Test func snippets() {
        #expect(Moderation.snippet("short one") == "short one")
        #expect(Moderation.snippet("one two three, four five six seven eight nine ten eleven twelve", max: 30) == "one two three, four five six…")
        #expect(Moderation.snippet(String(repeating: "a", count: 68)) == String(repeating: "a", count: 59) + "…")
        #expect(Moderation.snippet("  a   b  ") == "a b")
        #expect(Moderation.snippet(nil) == "")
        // The cut drops what trails it: "sixteen, " and half an emoji.
        #expect(Moderation.snippet("abcdefghij klmno, pqrstuvwxyz", max: 20) == "abcdefghij klmno…")
        #expect(Moderation.snippet("abcdefgh😀z", max: 10) == "abcdefgh…")
    }

    // MARK: Failures and the draft

    @Test func failures() {
        #expect(Moderation.reportFailure(status: nil, code: nil, online: false) == .offline)
        #expect(Moderation.reportFailure(status: 503, code: "not_configured") == .unavailable)
        #expect(Moderation.reportFailure(status: nil, code: "not-configured") == .unavailable)
        #expect(Moderation.reportFailure(status: 401, code: nil) == .signedOut)
        #expect(Moderation.reportFailure(status: 500, code: nil) == .error)
        #expect(Moderation.reportFailure(status: 429, code: "rate_limited") == .rateLimited)
        #expect(Moderation.reportFailure(status: nil, code: nil) == .error)
        #expect(!ReportFailure.unavailable.words.contains("server"))
        #expect(ReportFailure.signedOut.words.contains("kept"))
    }

    @Test func draftKeys() {
        #expect(Moderation.reportDraftKey(Self.account) == "report-draft:account:did:plc:miraokafor")
        #expect(Moderation.reportDraftKey(Self.entry) == "report-draft:entry:at://did:plc:miraokafor/app.ethogram.entry/3kabc")
        #expect(Moderation.reportDraftKey(ReportTarget(type: "tracker", did: "d")) == "report-draft:tracker:d")
        #expect(Moderation.reportDraftKey(nil) == "")
    }

    @Test func plainCopy() {
        let words = Self.all.flatMap { [Moderation.reportTitle($0), Moderation.reportDetail($0)] }
            + ReportFailure.allCases.map(\.words) + [Moderation.blockWords(), Moderation.blockWords(following: true)]
        for line in words where !line.isEmpty {
            #expect(!line.contains("\u{2014}") && !line.contains("!"), "\(line)")
            #expect(line.first.map { ("A" ... "Z").contains($0) || $0 == "“" || $0 == "@" } == true, "\(line)")
        }
    }
}
