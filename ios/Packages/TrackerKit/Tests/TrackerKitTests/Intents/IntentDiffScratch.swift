// SCRATCH: never committed.
import Foundation
import Testing
@testable import TrackerKit

@Suite struct IntentDiffScratch {
    @Test func same() throws {
        let text = try String(contentsOfFile: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/n62-intents/cases.jsonl", encoding: .utf8)
        var wrong = 0, ran = 0
        for line in text.split(separator: "\n") {
            guard case .object(let c) = try TrackerJSON.decode(Data(line.utf8)) else { continue }
            ran += 1
            let viewer = UnitsViewer(system: c["system"]?.stringValue == "imperial" ? .imperial : .metric, did: "did:plc:me")
            let value = c["value"]!.objectValue!
            var got = "", want = ""
            if c["kind"]?.stringValue == "number" {
                let row = StoreVectors.row("number", "a", value)
                let t = TrackerSnapshot(row, device: nil, isMood: false, viewer: viewer)
                switch IntentLogging.resolveNumber(t, value: c["n"]!.doubleValue!, unit: c["unit"]?.stringValue, locale: Locale(identifier: "en_GB")) {
                case .success(let l): got = "\(l.stored)" + (c["text"] == nil ? "" : " \(l.text)")
                case .failure(let why): got = why.message
                }
                want = c["no"]?.stringValue ?? "\(Int(c["stored"]!.doubleValue!))" + (c["text"].flatMap(\.stringValue).map { " \($0)" } ?? "")
            } else {
                let holder = FigureHolder(uri: "at://did:plc:me/to.atpota.tracker.dataset/a", value: value)
                switch IntentLogging.resolveWorkout(holder, distance: c["d"]?.doubleValue, distanceUnit: c["du"]?.stringValue, moving: c["m"]?.stringValue,
                                                    elevation: c["e"]?.doubleValue, elevationUnit: c["eu"]?.stringValue, locks: .empty, viewer: viewer) {
                case .success(let l): got = l.fields.map { "\($0.raw["key"]!.stringValue!)=\(Int($0.raw["value"]!.doubleValue!))" }.joined(separator: ",") + " \(l.row.noun) \(l.row.line)"
                case .failure(let why): got = why.message
                }
                if let no = c["no"]?.stringValue { want = no } else {
                    want = c["row"]!.arrayValue!.map { "\($0.arrayValue![0].stringValue!)=\(Int($0.arrayValue![1].doubleValue!))" }.joined(separator: ",") + " \(c["noun"]!.stringValue!) \(c["line"]!.stringValue!)"
                }
            }
            if got != want {
                wrong += 1
                if wrong < 15 { print("DIFF got <\(got)> want <\(want)> \(line)") }
            }
        }
        print("DIFFRUN ran \(ran) wrong \(wrong)")
        #expect(wrong == 0)
    }
}
