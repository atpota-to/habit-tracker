// SCRATCH, never committed: the web's settingsPatch against ours.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ZZSettingsCompareTests {
    @Test func againstTheWeb() throws {
        let path = "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/rv-trackers/settings-cases.json"
        let cases = try #require(try TrackerJSON.decode(Data(contentsOf: URL(filePath: path))).arrayValue)
        var out: [String] = [], keys: [String: Int] = [:], differ = 0
        for (n, item) in cases.enumerated() {
            let c = try #require(item.objectValue), value = try #require(c["value"]?.objectValue), next = try #require(c["next"]?.objectValue)
            let substrate = try #require(c["substrate"]?.stringValue.flatMap(Substrate.init(rawValue:)))
            let system: UnitSystem = c["system"]?.stringValue == "imperial" ? .imperial : .metric, count = c["count"]?.intValue ?? 0
            let viewer = UnitsViewer(system: system, did: "did:plc:me")
            let a = FormsFixture.tracker(substrate, "r\(n)", value), b = FormsFixture.tracker(substrate, "r\(n)", next)
            let i = FormsFixture.draft(a, viewer), d = FormsFixture.draft(b, viewer)
            let ours = TrackerForm.settingsPatch(i, d, a, TrackerForm.locks(for: a, count: count), system: system, cal: FormsFixture.cal)
            let theirs = c["patch"]?.objectValue ?? [:], gone = Set((c["gone"]?.arrayValue ?? []).compactMap(\.stringValue))
            var bad: [String] = []
            for key in Set(ours.values.keys).union(theirs.keys) where ours.values[key] != theirs[key] {
                bad.append("\(key): ours \(String(describing: ours.values[key]).prefix(300)) | web \(String(describing: theirs[key]).prefix(300))")
                keys[key, default: 0] += 1
            }
            if ours.removed != gone { bad.append("removed: ours \(ours.removed.sorted()) | web \(gone.sorted())"); keys["removed", default: 0] += 1 }
            let stored = Set((value["fields"]?.arrayValue ?? value["roundFields"]?.arrayValue ?? []).compactMap { $0.objectValue?["key"]?.stringValue })
            let blocker = TrackerForm.settingsBlocker(d, storedKeys: stored, cal: FormsFixture.cal)
            if blocker != c["blocker"]?.stringValue { bad.append("blocker: ours \(blocker) | web \(String(describing: c["blocker"]))"); keys["blocker", default: 0] += 1 }
            let removed = TrackerForm.removedParts(a, d, viewer: viewer), web = c["removed"]?.objectValue ?? [:]
            func words(_ k: String) -> [String] { (web[k]?.arrayValue ?? []).compactMap(\.stringValue) }
            if removed.columns != words("columns") || removed.totals != words("totals") || removed.metrics != words("metrics") {
                bad.append("parts: ours \(removed) | web \(web)"); keys["parts", default: 0] += 1
            }
            if !bad.isEmpty { differ += 1; if out.count < 60 { out.append("#\(n) \(substrate) count \(count) \(system)\n  " + bad.joined(separator: "\n  ")) } }
        }
        let report = "cases \(cases.count), differ \(differ), by key \(keys)\n" + out.joined(separator: "\n")
        try report.write(toFile: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/rv-trackers/settings-report.txt", atomically: true, encoding: .utf8)
        #expect(differ == 0, "\(differ)")
    }
}
