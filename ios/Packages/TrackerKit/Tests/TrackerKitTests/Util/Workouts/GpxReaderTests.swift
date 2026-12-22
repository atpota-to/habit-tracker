// GpxReader: `src/utils/routeParse.js#parseGpx` (docs/ios/port/
// 09-utils-workouts-routes.md §2.2.1 to §2.2.3, vectors §5.2.1). G1 is
// built as the spec describes it and was checked against Node 22 from the
// web module (`TZ=Europe/London`), which gives the spec's JSON exactly;
// so was every row of the table. Rows marked Node are K2.1c's
// differential run.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GpxReaderTests {
    let cal = WorkoutFileJSON.london

    func read(_ text: String) -> Result<ParsedWorkoutFile, FileProblem> {
        do throws(FileProblem) {
            return .success(try GpxReader.parse(text, cal: cal))
        } catch {
            return .failure(error)
        }
    }

    func workouts(_ text: String) throws -> [ParsedWorkout] { try read(text).get().workouts }

    func problem(_ text: String) -> FileProblem? {
        if case .failure(let p) = read(text) { p } else { nil }
    }

    /// One trk of one trkseg holding `body`, after `head` in the trk.
    func trk(_ body: String, head: String = "") -> String { "<gpx><trk>\(head)<trkseg>\(body)</trkseg></trk></gpx>" }

    func pt(_ lat: Double, _ lon: Double, _ inner: String = "") -> String {
        "<trkpt lat=\"\(lat)\" lon=\"\(lon)\">\(inner)</trkpt>"
    }

    /// 2026-10-20T07:00:00Z.
    static let t0 = 1_792_479_600_000.0

    static let g1 = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.1" creator="test" xmlns="http://www.topografix.com/GPX/1/1" \
        xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1">
         <metadata><name>Morning &amp; run</name><time>2026-10-20T06:59:00Z</time></metadata>
         <trk>
          <name><![CDATA[Run <1>]]></name>
          <type>running</type>
          <trkseg>
           <trkpt lat="51.5" lon="-0.1"><ele>12.5</ele><time>2026-10-20T07:00:00Z</time><extensions>\
        <gpxtpx:TrackPointExtension><gpxtpx:hr>140</gpxtpx:hr><gpxtpx:cad>85</gpxtpx:cad></gpxtpx:TrackPointExtension>\
        </extensions></trkpt>
           <trkpt lat="51.501" lon="-0.1"><ele>1<!-- c -->3</ele><time>2026-10-20T07:00:10Z</time><extensions>\
        <gpxtpx:TrackPointExtension><gpxtpx:hr>150</gpxtpx:hr><gpxtpx:cad>86</gpxtpx:cad></gpxtpx:TrackPointExtension>\
        </extensions></trkpt>
           <trkpt lat="0" lon="0"><ele>1</ele><time>2026-10-20T07:00:20Z</time></trkpt>
          </trkseg>
          <trkseg>
           <trkpt lat="51.502" lon="-0.1"/>
           <trkpt lat="51.503" lon="-0.1"><time>2026-10-20T07:00:05Z</time></trkpt>
          </trkseg>
         </trk>
        </gpx>
        """

    @Test func g1() throws {
        let file = try read(Self.g1).get()
        let want = ParsedWorkoutFile(format: .gpx, name: "Morning & run", time: "2026-10-20T06:59:00.000Z", workouts: [
            ParsedWorkout(sport: .run, sourceSport: .text("running"), name: "Run <1>",
                          startedAt: "2026-10-20T07:00:00.000Z", endedAt: "2026-10-20T07:00:10.000Z", points: [
                              TrackPoint(lat: 51.5, lon: -0.1, ele: 12.5, t: Self.t0, hr: 140, cad: 85, seg: 0),
                              TrackPoint(lat: 51.501, lon: -0.1, ele: 13, t: Self.t0 + 10_000, hr: 150, cad: 86, seg: 0),
                              TrackPoint(lat: 51.502, lon: -0.1, seg: 1),
                              TrackPoint(lat: 51.503, lon: -0.1, t: Self.t0 + 5000, seg: 1),
                          ], totals: nil, laps: []),
        ])
        #expect(file == want)
        // The same as the spec's JSON, key for key.
        let json = try TrackerJSON.decode(Data("""
            {"format":"gpx","name":"Morning & run","time":"2026-10-20T06:59:00.000Z","workouts":[{"sport":"run",\
            "sourceSport":"running","name":"Run <1>","startedAt":"2026-10-20T07:00:00.000Z",\
            "endedAt":"2026-10-20T07:00:10.000Z","pointCount":4,"firstPoints":[
             {"lat":51.5,"lon":-0.1,"ele":12.5,"t":1792479600000,"hr":140,"cad":85,"dist":null,"seg":0},
             {"lat":51.501,"lon":-0.1,"ele":13,"t":1792479610000,"hr":150,"cad":86,"dist":null,"seg":0},
             {"lat":51.502,"lon":-0.1,"ele":null,"t":null,"hr":null,"cad":null,"dist":null,"seg":1}],"lastPoints":[
             {"lat":51.501,"lon":-0.1,"ele":13,"t":1792479610000,"hr":150,"cad":86,"dist":null,"seg":0},
             {"lat":51.502,"lon":-0.1,"ele":null,"t":null,"hr":null,"cad":null,"dist":null,"seg":1},
             {"lat":51.503,"lon":-0.1,"ele":null,"t":1792479605000,"hr":null,"cad":null,"dist":null,"seg":1}],\
            "totals":null,"laps":[]}]}
            """.utf8))
        #expect(WorkoutFileJSON.differences(WorkoutFileJSON.head(file), json).isEmpty)
    }

    // MARK: 5.2.1's table

    @Test func timeOrderAndRoutes() throws {
        // Two trksegs, the second's point earlier: time order.
        let order = try workouts(
            "<gpx><trk><trkseg>\(pt(51.5, -0.1, "<time>2026-10-20T07:10:00Z</time>"))</trkseg>"
                + "<trkseg>\(pt(51.6, -0.1, "<time>2026-10-20T07:00:00Z</time>"))</trkseg></trk></gpx>")
        #expect(order.count == 1)
        #expect(order[0].points.map(\.seg) == [1, 0])
        #expect(order[0].startedAt == "2026-10-20T07:00:00.000Z" && order[0].endedAt == "2026-10-20T07:10:00.000Z")

        let rte = try workouts("<gpx><rte><name>Loop</name><rtept lat=\"51.5\" lon=\"-0.1\"/>"
            + "<rtept lat=\"51.6\" lon=\"-0.1\"/></rte></gpx>")
        #expect(rte.count == 1 && rte[0].name == "Loop" && rte[0].points.count == 2)
        #expect(rte[0].points.allSatisfy { $0.t == nil } && rte[0].startedAt == nil && rte[0].endedAt == nil)

        let fallback = try workouts("<gpx><trk><name>T</name><trkseg></trkseg></trk>"
            + "<rte><name>R</name><rtept lat=\"51.5\" lon=\"-0.1\"/></rte></gpx>")
        #expect(fallback.map(\.name) == ["R"])
    }

    @Test func types() throws {
        let rows: [(String, SportID?, String?)] = [
            ("9", nil, "9"), (" 9 ", nil, "9"), ("TrailRun", .run, "TrailRun"), ("EBikeRide", .ride, "EBikeRide"),
            ("E-Bike Ride", .ride, "E-Bike Ride"), ("Mountain Bike Ride", .ride, "Mountain Bike Ride"),
            ("cycling", .ride, "cycling"), ("Hiking", .hike, "Hiking"), ("yoga", nil, "yoga"), ("", nil, nil),
        ]
        for (type, sport, source) in rows {
            let w = try workouts(trk(pt(51.5, -0.1), head: "<type>\(type)</type>"))
            #expect(w.count == 1)
            #expect(w.first?.sport == sport, "\(type)")
            #expect(w.first?.sourceSport == source.map(SourceValue.text), "\(type)")
        }
        // The first type is replaced by the second, empty one.
        #expect(try workouts(trk(pt(1, 1), head: "<type>run</type><type></type>"))[0].sourceSport == nil)
    }

    @Test func fileHead() throws {
        let gpx10 = try read("<gpx version=\"1.0\"><time>2026-10-20T06:00:00Z</time><trk><trkseg>"
            + "\(pt(51.5, -0.1))</trkseg></trk></gpx>").get()
        #expect(gpx10.time == "2026-10-20T06:00:00.000Z")
        let meta = try read("<gpx><metadata><name>A</name><name> </name></metadata>\(trk(pt(1, 1)).dropFirst(5))").get()
        #expect(meta.name == "A")
    }

    @Test func detection() throws {
        #expect(problem("<kml><trk/></kml>") == .unknown)
        #expect(problem("<GPX><trk><trkseg>\(pt(1, 1))</trkseg></trk></GPX>") == .unknown)
        #expect(problem("") == .unknown)
        let prefixed = try workouts("<g:gpx xmlns:g=\"x\"><g:trk><g:trkseg><g:trkpt lat=\"51.5\" lon=\"-0.1\"/>"
            + "</g:trkseg></g:trk></g:gpx>")
        #expect(prefixed.count == 1 && prefixed[0].points.count == 1)
        #expect(try workouts("<gpx ").isEmpty)
        #expect(try workouts("<a:gpx><trk><trkseg>\(pt(1, 1))</trkseg></trk></b:gpx>").count == 1)
        // A BOM first; U+00A0 after `<gpx` (JS `\s`).
        #expect(try workouts("\u{FEFF}" + trk(pt(1, 1))).count == 1)
        #expect(try workouts("<gpx\u{00A0}version=\"1\"><trk><trkseg>\(pt(1, 1))</trkseg></trk></gpx>").count == 1)
    }

    @Test func damaged() {
        #expect(problem("<gpx><trk><trkseg>\(pt(1, 1))</trkseg></gpx>") == .damaged)
        #expect(problem("<gpx><trk><trkseg>\(pt(1, 1))</trk></gpx>") == .damaged)
        #expect(problem("<gpx><trk><trkseg><trkpt lat=\"5") == .damaged)
        #expect(problem("<gpx><trk>") == .damaged)
    }

    @Test func entities() throws {
        let named = try workouts("<gpx><trk><name>&#65;&#x42;&#X43;&lt;&GT;&nbsp;&#0;&#x110000;&amp;lt;</name>"
            + "<trkseg>\(pt(1, 1))</trkseg></trk></gpx>")
        #expect(named[0].name == "ABC<>&nbsp;&#0;&#x110000;&lt;")
        #expect(try workouts(trk(pt(1, 1, "<ele>&#160;12 </ele>")))[0].points[0].ele == 12)
        #expect(try workouts("<gpx><trk><name>a < b</name><trkseg>\(pt(1, 1))</trkseg></trk></gpx>")[0].name == "a < b")
        // Node: a high surrogate's entity then a low one's join (`😀`); a lone one is U+FFFD here (the JS keeps
        // the lone UTF-16 unit, which a Swift String can't hold).
        let pairs = try workouts("<gpx><trk><name>&#xD83D;&#xDE00;|&#55357;|&#xDE00;x</name>"
            + "<trkseg>\(pt(1, 1))</trkseg></trk></gpx>")
        #expect(pairs[0].name == "\u{1F600}|\u{FFFD}|\u{FFFD}x")
        let split = try workouts("<gpx><trk><name>&#xD83D;<![CDATA[]]>&#xDE00;</name>"
            + "<trkseg>\(pt(1, 1))</trkseg></trk></gpx>")
        #expect(split[0].name == "\u{1F600}")
    }

    @Test func attributes() throws {
        func lat(_ attrs: String) throws -> [Double?] {
            try workouts("<gpx><trk><trkseg><trkpt \(attrs)/></trkseg></trk></gpx>").first?.points.map(\.lat) ?? []
        }
        #expect(try lat("name=' lat=\"9\"' lat=\"51.5\" lon=\"-0.1\"") == [9])
        #expect(try lat("xlat=\"9\" lat = \"51.5\"  lon=\"-0.1\"") == [51.5])
        #expect(try lat("desc=\"a>b\" lat=\"51.5\" lon=\"-0.1\"") == [51.5])
        // Entities aren't decoded in attributes: not a number, so the point is left out.
        #expect(try workouts("<gpx><trk><trkseg><trkpt lat=\"51&#46;5\" lon=\"-0.1\"/><trkpt lat=\"51.6\" lon=\"-0.1\"/>"
            + "</trkseg></trk></gpx>")[0].points.map(\.lat) == [51.6])
    }

    @Test func numbers() throws {
        func lats(_ value: String) throws -> [Double?] {
            try workouts("<gpx><trk><trkseg><trkpt lat=\"\(value)\" lon=\"1\"/><trkpt lat=\"1\" lon=\"2\"/>"
                + "</trkseg></trk></gpx>")[0].points.map(\.lat)
        }
        let read: [(String, Double)] = [("0x10", 16), ("1e1", 10), ("+5", 5), (".5", 0.5), ("5.", 5), ("0b11", 3),
                                        ("0o7", 7), (" 5 ", 5), ("-90", -90)]
        for (value, want) in read { #expect(try lats(value) == [want, 1], "\(value)") }
        for value in ["Infinity", "1_0", "\u{2212}5", "", "91"] { #expect(try lats(value) == [1], "\(value)") }
    }

    @Test func structure() throws {
        // A self-closing trk inside the open trk: the open one is forgotten.
        #expect(try workouts("<gpx><trk><trk/><trkseg>\(pt(1, 1))</trkseg></trk></gpx>").isEmpty)
        // A trk nested in a trk: the inner one, its point; the outer's point is lost.
        let nested = try workouts("<gpx><trk><name>outer</name><trkseg>\(pt(1, 1))</trkseg>"
            + "<trk><name>inner</name><trkseg>\(pt(2, 2))</trkseg></trk></trk></gpx>")
        #expect(nested.count == 1 && nested[0].name == "inner")
        #expect(nested[0].points.map(\.lat) == [2])
        #expect(try workouts("<!DOCTYPE gpx><?xml-stylesheet x?>\(trk(pt(1, 1)))").count == 1)
        // `<!-- open >` never closed is a declaration up to its `>`.
        #expect(try workouts("<gpx><!-- open ><trk><trkseg>\(pt(1, 1))</trkseg></trk></gpx>").count == 1)
        #expect(try workouts("<gpx><trk>\(pt(1, 1))</trk></gpx>").isEmpty)
        // `/ >` is not self-closing: the ele inside is read.
        let slash = try workouts("<gpx><trk><trkseg><trkpt lat=\"1\" lon=\"1\" / ><ele>3</ele></trkpt></trkseg></trk></gpx>")
        #expect(slash[0].points.map(\.ele) == [3])
    }

    @Test func pointFields() throws {
        let later = try workouts(trk(pt(1, 1, "<time>2026-10-20T07:00:00Z</time><extensions><x>"
                + "<time>2026-10-20T08:00:00Z</time></x></extensions>")))
        #expect(later[0].points[0].t == Self.t0 + 3_600_000)
        let zero = try workouts(trk(pt(1, 1, "<hr>0</hr><cad>-3</cad>")))[0].points[0]
        #expect(zero.hr == 0 && zero.cad == -3)
        let plain = try workouts(trk(pt(1, 1, "<heartrate>120</heartrate><cadence>80</cadence>")))[0].points[0]
        #expect(plain.hr == 120 && plain.cad == 80)
    }

    @Test func times() throws {
        let rows: [(String, String?)] = [
            ("2026-10-20T07:00:00", "2026-10-20T06:00:00.000Z"),
            ("2026-10-20T07:00:00+02:00", "2026-10-20T05:00:00.000Z"),
            ("2026-10-20 07:00:00", "2026-10-20T06:00:00.000Z"),
            ("2026-10-20T07:00:00.123456Z", "2026-10-20T07:00:00.123Z"),
            ("2026-10-20", "2026-10-20T00:00:00.000Z"),
            ("Tue, 20 Oct 2026 07:00:00 GMT", "2026-10-20T07:00:00.000Z"),
            ("20/10/2026", nil),
            ("nope", nil),
        ]
        for (text, want) in rows {
            let t = try workouts(trk(pt(1, 1, "<time>\(text)</time>")))[0].points[0].t
            #expect(t.flatMap { ISOTime.string(ms: $0) } == want, "\(text)")
        }
    }

    /// K2.1c's verification (Node 22, `TZ=Europe/London`, against the web
    /// module): forms both read the same, and V8 leniencies iOS reads as no
    /// time (C-180, 01 §4.13's grammar), each found by the differential run.
    @Test func timesAgainstNode() throws {
        let same: [(String, String?)] = [
            ("2026-03-29T01:30:00", "2026-03-29T01:30:00.000Z"),  // a wall time the clocks skip
            ("2026-10-25T01:30:00", "2026-10-25T00:30:00.000Z"),  // twice: the first
            ("2026-10-20t07:00:00z", "2026-10-20T07:00:00.000Z"),
            ("2026-10-20 07:00:00Z", "2026-10-20T07:00:00.000Z"),
            ("2026-10-20T07:00:00+23:59", "2026-10-19T07:01:00.000Z"),
            ("2026-10-20T07:00:00+24:00", nil),
            ("19 Oct 2026 13:29:22 +0100", "2026-10-19T12:29:22.000Z"),
            ("Tue, 20 Oct 2026 07:00 GMT", "2026-10-20T07:00:00.000Z"),
            ("tue, 20 oct 2026 07:00:00 gmt", "2026-10-20T07:00:00.000Z"),
            ("2<!--x-->026-10-20T07:00:00Z", "2026-10-20T07:00:00.000Z"),  // the text either side of a comment
            ("<![CDATA[ 2026-10-20T07:00:05Z ]]>", "2026-10-20T07:00:05.000Z"),
        ]
        // V8 reads each (its value after the arrow); iOS reads none.
        let v8Only = [
            "2026-10T06:17:05+02:00",  // → 2026-10-01T04:17:05.000Z
            "2026T07:00Z",  // → 2026-01-01T07:00:00.000Z
            "2026-10-20T07:00:00+0200",  // → 2026-10-20T05:00:00.000Z
            "2026-10-1:18:59Z",  // → 2026-10-01T01:18:59.000Z
            "/2026",  // → 2026-01-01T00:00:00.000Z
            "Mxx, 19 Oct 2026 13:29:14 GMT",  // → 2026-10-19T13:29:14.000Z (any word before the day)
            "Tue, 20 Oct 2026 07:00:00",  // → 2026-10-20T06:00:00.000Z (local)
        ]
        for (text, want) in same + v8Only.map({ ($0, nil) }) {
            let t = try workouts(trk(pt(1, 1, "<time>\(text)</time>")))[0].points[0].t
            #expect(t.flatMap { ISOTime.string(ms: $0) } == want, "\(text)")
        }
        // What that does to a track: with every time read the web sorts by
        // time (lats [2, 3, 1], from 2026-10-01T00:00:00.000Z); with one
        // missing, iOS keeps the file's order, and the span is that of the
        // times it read.
        let points = pt(1, 1, "<time>2026-10-20T07:00:10Z</time>") + pt(2, 1, "<time>2026-10</time>")
            + pt(3, 1, "<time>2026-10-20T07:00:00Z</time>")
        let w = try workouts(trk(points))[0]
        #expect(w.points.map(\.lat) == [1, 2, 3])
        #expect(w.startedAt == "2026-10-20T07:00:00.000Z" && w.endedAt == "2026-10-20T07:00:10.000Z")
    }

    /// 09 §5.2.1's row as written: a `</trkseg>` closing a `trk` (Node: damaged).
    @Test func trksegClosingATrk() {
        #expect(problem("<gpx><trk></trkseg></trk></gpx>") == .damaged)
    }

    /// Text where every `<` fails to match: the expression the reader's
    /// matches follow retries each against the rest (Node 22 takes 20 s on
    /// 300 KB of the last row, and hours on a few MiB; the web reads it with
    /// a linear scanner since #179); the reader remembers what its searches found, so
    /// a MiB of each reads in milliseconds, with the same answer (damaged:
    /// Node, at 1,200 bytes a row). K2.1c's verification.
    @Test func unmatchedTextIsLinear() throws {
        let rows = ["<!--", "<![CDATA[", "<?", "<!", "<a b", "</a ", "<a /", "<a \"", "<a '", "<a '\"<a \"'", "<a b=\"<a b='<a "]
        let clock = ContinuousClock()
        let took = clock.measure {
            for row in rows {
                let text = "<gpx>" + String(repeating: row, count: (1 << 20) / row.utf8.count)
                #expect(problem(text) == .damaged, "\(row)")
            }
        }
        #expect(took < .seconds(20))
        // A point after a MiB of failed `<`s is still read.
        let after = "<gpx><trk><name>" + String(repeating: "a < b ", count: 175_000) + "</name><trkseg>\(pt(1, 1))</trkseg></trk></gpx>"
        let w = try workouts(after)
        #expect(w.count == 1 && w[0].points.count == 1 && w[0].name?.hasPrefix("a < b a < b") == true)
    }

    /// The rest of `check-routes`' unmatched texts (09 §2.2.2): an opening
    /// once, then what repeats after it, 256 KiB of each (minutes for a reader
    /// that looks again at every `<`).
    @Test func unmatchedTextAfterAnOpeningIsLinear() {
        let rows = [("", "<a/ "), ("", "<a b='x'"), ("", "<a \"<a '"), ("<!--", "<a"), ("<![CDATA[", "<a"), ("<?", "<a"),
                    ("<a b=\"", "<a "), ("<", "a")]
        let took = ContinuousClock().measure {
            for (open, row) in rows {
                let text = "<gpx>" + open + String(repeating: row, count: (1 << 18) / row.utf8.count)
                #expect(problem(text) == .damaged, "\(open), then \(row)")
            }
        }
        #expect(took < .seconds(20))
    }

    /// 09 §2.2's porting note: one pass, allocating per point.
    @Test func fiftyThousandPoints() throws {
        var text = "<?xml version=\"1.0\"?><gpx><trk><type>running</type><trkseg>\n"
        text.reserveCapacity(50_000 * 120)
        for i in 0..<50_000 {
            let s = i % 60, m = (i / 60) % 60, h = 7 + i / 3600
            text += "<trkpt lat=\"\(51.5 + Double(i) * 1e-5)\" lon=\"-0.1\"><ele>12</ele><time>2026-10-20T"
                + "\(h < 10 ? "0" : "")\(h):\(m < 10 ? "0" : "")\(m):\(s < 10 ? "0" : "")\(s)Z</time></trkpt>\n"
        }
        text += "</trkseg></trk></gpx>"
        let w = try workouts(text)
        #expect(w.count == 1 && w[0].points.count == 50_000)
        #expect(w[0].startedAt == "2026-10-20T07:00:00.000Z" && w[0].endedAt == "2026-10-20T20:53:19.000Z")
    }
}
