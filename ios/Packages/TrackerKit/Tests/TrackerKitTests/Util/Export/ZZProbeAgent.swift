import Foundation
import Testing
@testable import TrackerKit

@Suite struct ZZProbeAgent {
    @Test func says() throws {
        let file = try TrackerJSON.decode(Fixtures.data("preview-london-2026-10-18T2020.json"))
        var out: JSONObject = [:]
        for variant in file.objectValue!["variants"]!.objectValue!.keys {
            let a = try PreviewAccount(variant)
            for (system, host) in [(UnitSystem.metric, String?.some("https://pds.example")), (.metric, nil), (.imperial, "https://pds.example")] {
                let ctx = AgentContext(handle: a.handle, did: a.did, pdsEndpoint: host, trackers: a.trackers, viewer: UnitsViewer(system: system, did: a.did))
                out["\(variant)|\(system.rawValue)\(host ?? "")|a"] = .string(AgentInstructions.build(ctx))
                out["\(variant)|\(system.rawValue)\(host ?? "")|s"] = .string(AgentInstructions.skillFile(ctx))
            }
        }
        try TrackerJSON.encode(.object(out)).write(to: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/rv-groups/agent-swift.json"))
    }
}
