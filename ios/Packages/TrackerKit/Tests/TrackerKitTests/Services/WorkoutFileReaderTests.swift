// WorkoutFileReader: `src/services/routeFiles.js#sniffFormat` and
// `readWorkoutFiles`, with the worker's `previewFile`
// (docs/ios/port/09-utils-workouts-routes.md §2.3, §2.4, vectors §5.3 and
// §5.4's shapes). The seven-file run is S0.8's `workout-import.json`
// "reader", what check-workout-import's group read on the web. There is
// no worker, fallback or size cap here (C-177): a 7 MiB GPX reads.

import Foundation
import Testing
@testable import TrackerKit

@MainActor final class HeardFiles {
    var indices: [Int] = []
    var names: [String] = []
}

@Suite struct WorkoutFileReaderTests {
    typealias J = WorkoutFileJSON
    let cal = WorkoutFileJSON.london

    func sniff(_ head: [UInt8], _ name: String) -> WorkoutFileFormat? { WorkoutFileReader.sniffFormat(head, name: name) }

    // MARK: 5.3 sniffFormat

    @Test func sniffRows() throws {
        let fitHead = [UInt8](try J.bytes("encoded/spec-plain.fit").prefix(64))
        #expect(sniff(fitHead, "a.gpx") == .fit)
        #expect(sniff(Array(fitHead.prefix(11)), "a.bin") == nil)
        #expect(sniff(Array(fitHead.prefix(12)), "a.bin") == .fit)
        let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
        let rows: [([UInt8], String, WorkoutFileFormat?)] = [
            (Array("<?xml version=\"1.0\"?>".utf8), "a", .gpx),
            (Array("<?XML".utf8), "a", .gpx),
            (bom + Array(" \n\t\r<gpx>".utf8), "a", .gpx),
            (Array("<GPX".utf8), "a", .gpx),
            (Array("<gpx:gpx".utf8), "a", .gpx),
            (Array("<g:gpx>".utf8), "x.GPX", .gpx),
            (Array("<g:gpx>".utf8), "x.txt", nil),
            (Array("<!-- c --><gpx>".utf8), "x.txt", nil),
            (Array("<!-- c --><gpx>".utf8), "Run.GPX", .gpx),
            (Array("\u{00A0}<gpx".utf8), "a", nil),
            (Array("<?xm".utf8), "a", nil),
            (Array("abc".utf8), "ride.FIT", .fit),
            (Array("abc".utf8), "ride.fit.gz", nil),
            (Array("abc".utf8), "ride", nil),
            (Array("abc".utf8), "a.", nil),
            (Array("abc".utf8), "a.g px", nil),
            (Array("abc".utf8), "a.gpx\u{00E9}", nil),
            ([], "a.gpx", .gpx),
            ([], "a.fit", .fit),
            (bom, "a", nil),
            (Array("  <gpx".utf8), "a", .gpx),
        ]
        for (head, name, want) in rows {
            #expect(sniff(head, name) == want, "\(String(decoding: head, as: UTF8.self)) \(name)")
        }
        #expect(WorkoutFileReader.headBytes == 64)
    }

    // MARK: 5.3 readWorkoutFiles, the seven files

    func readerFiles() throws -> (files: [WorkoutFileBytes], want: [JSONValue], sport: SportID?, routes: RouteVisibility?) {
        let top = try TrackerJSON.decode(Fixtures.data("workout-import.json")).objectValue ?? [:]
        let reader = try #require(top["reader"]?.objectValue)
        let files = try (reader["files"]?.arrayValue ?? []).map { item in
            let o = item.objectValue ?? [:]
            let name = o["name"]?.stringValue ?? ""
            if let from = o["from"]?.stringValue { return WorkoutFileBytes(name: name, bytes: try J.bytes(from)) }
            return WorkoutFileBytes(name: name, bytes: Data((o["text"]?.stringValue ?? "").utf8))
        }
        return (files, reader["result"]?.arrayValue ?? [],
                reader["sport"]?.stringValue.flatMap(SportID.init(rawValue:)),
                reader["routes"]?.stringValue.flatMap(RouteVisibility.init(rawValue:)))
    }

    @Test func sevenFiles() async throws {
        let (files, want, sport, routes) = try readerFiles()
        #expect(files.map(\.name) == ["run.gpx", "rides.fit", "renamed.gpx", "notes.txt", "empty.gpx", "broken.gpx",
                                      "plan.gpx"])
        #expect(sport == .run && routes == .public)
        let got = await WorkoutFileReader.read(files, sport: sport, routes: routes, cal: cal)
        #expect(got.count == 7)
        let diffs = J.differences(.array(got.map(J.result)), .array(want))
        #expect(diffs.isEmpty, "\(diffs.prefix(5))")

        // One answer per file, in order: the outcomes by name.
        #expect(got.map { r in
            switch r.outcome {
            case .workouts(let ps): "\(r.name) \(ps.count)"
            case .problem(let p): "\(r.name) \(p.rawValue)"
            }
        } == ["run.gpx 1", "rides.fit 2", "renamed.gpx 2", "notes.txt unknown", "empty.gpx empty", "broken.gpx damaged",
              "plan.gpx 1"])
        // The renamed FIT reads as FIT: the same rkeys.
        if case .workouts(let a) = got[1].outcome, case .workouts(let b) = got[2].outcome {
            #expect(a.map(\.rkey) == b.map(\.rkey))
        }
        if case .workouts(let plan) = got[6].outcome {
            #expect(plan.map(\.problem) == [.noStart] && plan.map(\.rkey) == [nil])
        }
    }

    /// The bench's leak checks: only previews come back, with no point, no
    /// time but `startedAt` and `endedAt`, and no name from the file.
    @Test func nothingLeaks() async throws {
        let (files, _, sport, routes) = try readerFiles()
        let got = await WorkoutFileReader.read(files, sport: sport, routes: routes, cal: cal)
        let previewKeys: Set<String> = ["index", "summary", "sourceId", "rkey", "problem", "route"]
        let summaryKeys: Set<String> = ["sport", "sportNamed", "startedAt", "endedAt", "distance", "moving", "elevation",
                                        "hr", "hrMax", "cadence", "cadenceUnit", "calories", "points"]
        for r in got {
            guard case .workouts(let ps) = r.outcome else { continue }
            for p in ps {
                let o = J.preview(p).objectValue ?? [:]
                #expect(Set(o.keys) == previewKeys)
                #expect(Set((o["summary"]?.objectValue ?? [:]).keys) == summaryKeys)
                if let route = p.route { #expect(Set(route.raw.keys).isSubset(of: ["polyline", "trimmed"])) }
                let text = "\(p)"
                #expect(!text.contains("TrackPoint") && !text.contains("Morning"))
            }
        }
        // Mirror: a result holds a name, an outcome and nothing else.
        #expect(Mirror(reflecting: got[0]).children.compactMap(\.label) == ["name", "outcome"])
        #expect(Mirror(reflecting: WorkoutPreview(index: 0, summary: WorkoutSummary(), sourceId: nil, rkey: nil,
                                                  problem: nil, route: nil)).children.compactMap(\.label)
            == ["index", "summary", "sourceId", "rkey", "problem", "route"])
    }

    @Test func onFileHearsEachInOrder() async throws {
        let (files, _, sport, routes) = try readerFiles()
        let heard = HeardFiles()
        let got = await WorkoutFileReader.read(files, sport: sport, routes: routes, cal: cal) { i, result in
            heard.indices.append(i)
            heard.names.append(result.name)
        }
        #expect(await heard.indices == Array(0..<7))
        #expect(await heard.names == got.map(\.name))
    }

    @Test func cancelled() async throws {
        let (files, _, sport, routes) = try readerFiles()
        // Cancelled before it starts: nothing is read.
        let none = Task { () async -> [WorkoutFileResult] in
            withUnsafeCurrentTask { $0?.cancel() }
            return await WorkoutFileReader.read(files, sport: sport, routes: routes, cal: cal)
        }
        #expect(await none.value.isEmpty)
        // Cancelled after the second file: those two come back.
        let two = Task { () async -> [WorkoutFileResult] in
            await WorkoutFileReader.read(files, sport: sport, routes: routes, cal: cal) { i, _ in
                if i == 1 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        #expect(await two.value.map(\.name) == ["run.gpx", "rides.fit"])
    }

    @Test func perFile() async throws {
        let fit = try J.bytes("encoded/spec-plain.fit")
        // A Data slice keeps its parent's indices: the sniff and the decoder read from its start.
        let slice = (Data([0, 0, 0]) + fit).dropFirst(3)
        #expect(slice.startIndex == 3)
        let got = await WorkoutFileReader.read([WorkoutFileBytes(name: "gone.fit", bytes: nil),
                                                WorkoutFileBytes(name: "zero.fit", bytes: Data()),
                                                WorkoutFileBytes(name: "notes", bytes: Data("hello".utf8)),
                                                WorkoutFileBytes(name: "x.gpx", bytes: Data("hello".utf8)),
                                                WorkoutFileBytes(name: "slice", bytes: slice)],
                                               sport: nil, routes: nil, cal: cal)
        #expect(got.map(\.outcome).prefix(4) == [.problem(.damaged), .problem(.empty), .problem(.unknown),
                                                 .problem(.unknown)])
        guard case .workouts(let ps)? = got.last?.outcome else {
            Issue.record("slice: \(String(describing: got.last?.outcome))")
            return
        }
        #expect(ps.map(\.rkey) == ["3myc2qxaj22ia", "3myc3cth2k2ia"])
    }

    /// A sheet holds what it was given until it closes, packed.
    @Test func bytesComeBackAsTheyWere() {
        var noise = SystemRandomNumberGenerator()
        for bytes in [Data(), Data("<gpx>".utf8), Data(repeating: 0x61, count: 1 << 20), Data((0 ..< 5_000).map { _ in UInt8.random(in: .min ... .max, using: &noise) })] {
            #expect(WorkoutFileBytes(name: "a", bytes: bytes).bytes == bytes)
        }
        #expect(WorkoutFileBytes(name: "a", bytes: nil).bytes == nil)
    }

    /// The web refuses GPX over 6 MiB on the page (`MAIN_THREAD_MAX_BYTES`);
    /// iOS has no cap (C-177), so `tooBig` is never an answer.
    @Test func sevenMebibyteGpxReads() async throws {
        var text = "<?xml version=\"1.0\"?>\n<gpx version=\"1.1\"><trk><type>running</type><trkseg>\n"
        let target = 7 * 1024 * 1024
        text.reserveCapacity(target + 200)
        var i = 0
        while text.utf8.count < target {
            let s = i % 60, m = (i / 60) % 60, h = i / 3600
            text += "<trkpt lat=\"\(51.5 + Double(i % 2000) * 1e-5)\" lon=\"\(-0.1 + Double(i / 2000) * 1e-4)\">"
                + "<ele>12.5</ele><time>2026-10-20T\(h < 10 ? "0" : "")\(h):\(m < 10 ? "0" : "")\(m):"
                + "\(s < 10 ? "0" : "")\(s)Z</time></trkpt>\n"
            i += 1
        }
        text += "</trkseg></trk></gpx>\n"
        let bytes = Data(text.utf8)
        #expect(bytes.count > 7 * 1024 * 1024)
        let got = await WorkoutFileReader.read([WorkoutFileBytes(name: "big.gpx", bytes: bytes)], sport: .run,
                                               routes: .private, cal: cal)
        guard case .workouts(let ps)? = got.first?.outcome else {
            Issue.record("big.gpx: \(String(describing: got.first?.outcome))")
            return
        }
        #expect(ps.count == 1)
        #expect(ps[0].summary.points == i)
        #expect(ps[0].summary.startedAt == "2026-10-20T00:00:00.000Z")
        #expect(ps[0].route?.polyline != nil)
    }
}
