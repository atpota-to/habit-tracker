// SCRATCH: never committed.
import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct RvNextScratch {
    private static func row(_ v: JSONValue) -> RepoRecord {
        let o = v.objectValue!
        let uri = o["uri"]!.stringValue!, parts = uri.split(separator: "/").map(String.init)
        return RepoRecord(uri: uri, rkey: parts[parts.count - 1], collection: parts[parts.count - 2], value: o["value"]!.objectValue!)
    }
    private static func text(_ v: JSONValue) -> String { String(decoding: try! JSONEncoder().encode(v), as: UTF8.self) }

    @Test func same() async throws {
        let file = try String(contentsOfFile: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/rv-intents/next.jsonl", encoding: .utf8)
        var wrong = 0, ran = 0, setups = 0, badSetups = 0
        for line in file.split(separator: "\n") {
            guard case .object(let c) = try TrackerJSON.decode(Data(line.utf8)) else { continue }
            let now = JSEpoch.date(ms: Int(c["now"]!.doubleValue!)), device = StoreWorld.Device(), did = "did:plc:me"
            device.kv.setString(Self.text(c["settings"]!), forKey: "tracker-checkin-device-" + did)
            device.kv.setString(Self.text(c["later"]!), forKey: "tracker-checkin-later-" + did)
            device.kv.setString(Self.text(c["letGo"]!), forKey: "tracker-home-letgo-" + did)
            let world = StoreWorld(on: device, now: ISOTime.string(now), timeZone: c["zone"]!.stringValue!)
            world.store.initialize(did: did, handle: "me.test")
            world.network.isOnline = false
            world.store.trackers = c["trackers"]!.arrayValue!.map(Self.row)
            world.store.entriesByTracker = c["entriesByTracker"]!.objectValue!.mapValues { $0.arrayValue!.map(Self.row) }
            world.store.checkinRecords = c["records"]!.arrayValue!.map(Self.row)
            world.store.checkins = Self.row(["uri": .string("at://\(did)/to.atpota.tracker.checkins/self"), "value": c["value"]!])
            let made = world.store.widgetSnapshot(now: now)
            let snapshot = try JSONDecoder().decode(WidgetSnapshot.self, from: made.encoded())
            setups += 1
            if let day = c["today"]?.objectValue {
                let want = "\(Int(day["done"]!.doubleValue!)) \(Int(day["total"]!.doubleValue!)) \(day["todo"]!.arrayValue!.map { $0.stringValue! })"
                let got = "\(snapshot.today.done) \(snapshot.today.total) \(snapshot.today.remaining.map(\.id))"
                if got != want { wrong += 1; print("DIFF today got \(got) want \(want) \(line.prefix(1500))") }
            }
            var bad = false
            for pair in c["at"]!.arrayValue! {
                let at = JSEpoch.date(ms: Int(pair.arrayValue![0].doubleValue!)), said = snapshot.nextCheckin(at: at)
                let got = said.map { "\($0.id) \($0.name) \($0.line) \($0.toGo) \($0.total)" } ?? "nil"
                let w = pair.arrayValue![1].objectValue
                let want = w.map { "\($0["id"]!.stringValue!) \($0["name"]!.stringValue!) \($0["line"]!.stringValue!) \(Int($0["toGo"]!.doubleValue!)) \(Int($0["total"]!.doubleValue!))" } ?? "nil"
                ran += 1
                guard got != want else { continue }
                wrong += 1
                if !bad, badSetups < 12 { print("DIFF \(c["zone"]!.stringValue!) now \(ISOTime.string(now)) at \(ISOTime.string(at)) got <\(got)> want <\(want)> \(Self.text(c["value"]!)) \(Self.text(c["settings"]!)) letGo \(Self.text(c["letGo"]!))") }
                bad = true
            }
            if bad { badSetups += 1 }
        }
        print("DIFFRUN setups \(setups) ran \(ran) wrong \(wrong) in \(badSetups) setups")
        #expect(wrong == 0)
    }
}
