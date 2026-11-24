import Foundation
import Testing
@testable import TrackerKit

/// `OccurrenceMerge` against utils/checkinFlowMerge.js: 04 §5.5's vectors,
/// which are check-checkin-flow's merge group, then every row of
/// `js-checkin-merge.json`.
@Suite struct CheckinFlowMergeTests {
    static let cal = CheckinBench.london
    static let today = CheckinBench.today

    static func T(_ k: String) -> String { "at://did:example/to.atpota.tracker.number/\(k)" }
    static func E(_ k: String) -> String { "at://did:example/to.atpota.tracker.entry/\(k)" }

    static let desktop: JSONObject = [
        "checkin": "evening", "date": .string(today), "n": 1,
        "answered": [.string(T("water")), .string(T("run")), .string(T("strength"))], "skipped": [.string(T("mood"))],
        "entries": [.string(E("s1")), .string(E("s2"))],
        "startedAt": "2026-10-18T19:30:00.000Z", "finishedAt": "2026-10-18T19:34:00.000Z", "createdAt": "2026-10-18T19:30:00.000Z",
    ]
    static let phone: JSONObject = {
        var p = desktop
        p["answered"] = []
        p["skipped"] = []
        p["startedAt"] = "2026-10-18T20:20:00.000Z"
        p["createdAt"] = "2026-10-18T20:20:00.000Z"
        p["entries"] = nil
        p["finishedAt"] = nil
        return p
    }()

    func merge(_ local: JSONObject?, _ server: JSONObject?, _ base: JSONObject?) -> JSONObject? {
        OccurrenceMerge.merge(local: local, server: server, base: base, cal: Self.cal)
    }

    func list(_ value: JSONValue?) -> [String]? {
        value?.arrayValue?.compactMap(\.stringValue)
    }

    @Test func twoDevicesCopiesMerge() throws {
        let desktop = Self.desktop
        let phone = Self.phone
        let a = try #require(merge(phone, desktop, nil))
        #expect(a["answered"] == desktop["answered"] && a["skipped"] == desktop["skipped"] && a["entries"] == desktop["entries"])
        #expect(a["startedAt"] == desktop["startedAt"] && a["finishedAt"] == desktop["finishedAt"])
        #expect(a["createdAt"] == desktop["createdAt"])

        var phoneGarden = phone
        phoneGarden["answered"] = [.string(Self.T("garden"))]
        phoneGarden["entries"] = [.string(Self.E("g1"))]
        let b = try #require(merge(phoneGarden, desktop, nil))
        #expect(list(b["answered"]) == [Self.T("garden"), Self.T("water"), Self.T("run"), Self.T("strength")])
        #expect(list(b["entries"]) == [Self.E("g1"), Self.E("s1"), Self.E("s2")])

        var undone = desktop
        undone["answered"] = [.string(Self.T("water")), .string(Self.T("run"))]
        undone["entries"] = []
        let c = try #require(merge(undone, desktop, desktop))
        #expect(list(c["answered"]) == [Self.T("water"), Self.T("run")] && c["entries"] == nil)
        #expect(OccurrenceMerge.same(merge(undone, desktop, desktop), undone))

        var gardenToo = desktop
        gardenToo["answered"] = [.string(Self.T("water")), .string(Self.T("run")), .string(Self.T("strength")), .string(Self.T("garden"))]
        var remote = desktop
        remote["answered"] = [.string(Self.T("water")), .string(Self.T("run"))]
        remote["entries"] = [.string(Self.E("s1"))]
        let d = try #require(merge(gardenToo, remote, desktop))
        #expect(list(d["answered"]) == [Self.T("water"), Self.T("run"), Self.T("garden")] && list(d["entries"]) == [Self.E("s1")])

        var skippedRun = phone
        skippedRun["skipped"] = [.string(Self.T("run"))]
        let e = try #require(merge(skippedRun, desktop, nil))
        #expect(list(e["skipped"])?.contains(Self.T("run")) == true && list(e["answered"])?.contains(Self.T("run")) == false)

        var reopened = desktop
        reopened["finishedAt"] = nil
        #expect(merge(reopened, desktop, desktop)?["finishedAt"] == nil)
        #expect(merge(desktop, nil, nil) == desktop)
        #expect(merge(nil, desktop, nil) == desktop && merge(nil, nil, nil) == nil)

        var forty = phone
        forty["entries"] = .array((0..<40).map { .string(Self.E("e\($0)")) })
        var later = desktop
        later["entries"] = .array((30..<70).map { .string(Self.E("e\($0)")) })
        #expect(list(merge(forty, later, nil)?["entries"])?.count == OccurrenceMerge.maxList)
        #expect(OccurrenceMerge.maxList == 64)

        // A tie is this device's, in its own spelling.
        let tieLocal: JSONObject = ["startedAt": "2026-10-18T20:30:00+01:00", "createdAt": "2026-10-18T20:30:00+01:00", "answered": []]
        let tieServer: JSONObject = ["startedAt": "2026-10-18T19:30:00.000Z", "createdAt": "2026-10-18T19:30:00.000Z", "answered": []]
        #expect(merge(tieLocal, tieServer, nil) == ["startedAt": "2026-10-18T20:30:00+01:00", "createdAt": "2026-10-18T20:30:00+01:00", "answered": [], "skipped": []])

        // Every other key of this device's copy survives.
        var extra = phone
        extra["$type"] = "to.atpota.tracker.checkin"
        extra["updatedAt"] = "2026-10-18T20:21:00.000Z"
        extra["somethingNew"] = ["kept": true]
        let f = try #require(merge(extra, desktop, nil))
        #expect(f["$type"] == extra["$type"] && f["updatedAt"] == extra["updatedAt"] && f["somethingNew"] == extra["somethingNew"])
    }

    @Test func sameSaysWhatTheyHold() {
        var reordered = Self.desktop
        reordered["answered"] = [.string(Self.T("strength")), .string(Self.T("water")), .string(Self.T("run")), .string(Self.T("run"))]
        #expect(OccurrenceMerge.same(Self.desktop, reordered))
        var other = Self.desktop
        other["finishedAt"] = nil
        #expect(!OccurrenceMerge.same(Self.desktop, other))
        #expect(OccurrenceMerge.same(nil, nil) && !OccurrenceMerge.same(Self.desktop, nil))
        // By code unit: the two spellings of é are two URIs.
        var composed = Self.desktop
        composed["answered"] = ["é"]
        var decomposed = Self.desktop
        decomposed["answered"] = ["e\u{301}"]
        #expect(!OccurrenceMerge.same(composed, decomposed))
    }

    // MARK: js-checkin-merge.json

    @Test func mergesAreTheWebs() throws {
        let f: JSCheckinMergeFixture = try JSCheckinFixture.load("js-checkin-merge")
        var merges = Mismatches()
        for row in f.merges {
            let got = merge(row.local, row.server, row.base)
            merges.check(JSCheckinFixture.same(got.map(JSONValue.object), row.r.map(JSONValue.object)), true,
                         "merge(\(String(describing: row.local)), \(String(describing: row.server)), \(String(describing: row.base))): got \(String(describing: got)), JS \(String(describing: row.r))")
        }
        merges.report("mergeOccurrenceValues")
        var sames = Mismatches()
        for row in f.sames {
            sames.check(OccurrenceMerge.same(row.a, row.b), row.r, "same(\(String(describing: row.a)), \(String(describing: row.b)))")
        }
        sames.report("sameOccurrence")
    }
}
