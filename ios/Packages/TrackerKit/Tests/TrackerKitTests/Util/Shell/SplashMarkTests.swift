// The splash (docs/ios/port/11-screens-home-checkin.md §2.1a): `SplashMark`
// against `src/ui/brandMark.js` and `SplashMotion` against `src/ui/splash.css`
// as `splash.json` holds them (ios/Tools/export-trackerkit-data.mjs), and how
// the whole stands at the moments its order turns on.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SplashMarkTests {
    private typealias Motion = SplashMotion
    private static let fixture: JSONObject = (try? TrackerJSON.decode(Fixtures.data("splash.json")).objectValue) ?? [:]
    private static let mark = fixture["mark"]?.objectValue ?? [:]

    private static func box(_ o: JSONObject?) -> [Double] { ["x", "y", "width", "height", "rx"].compactMap { o?[$0]?.doubleValue } }

    @Test func theDrawingIsTheWebs() {
        let mark = Self.mark, sheet = SplashMark.sheet
        #expect(mark["size"]?.doubleValue == SplashMark.size && mark["cornerShare"]?.doubleValue == SplashMark.cornerShare)
        #expect(Self.box(mark["sheet"]?.objectValue) == [sheet.x, sheet.y, sheet.width, sheet.height, sheet.radius])
        #expect(mark["pivot"]?.arrayValue?.compactMap(\.doubleValue) == [SplashMark.pivot.x, SplashMark.pivot.y])
        let sheets = (mark["sheets"]?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(sheets.compactMap { $0["paint"]?.stringValue } == SplashMark.sheets.map(\.paint.rawValue))
        #expect(sheets.compactMap { $0["turn"]?.doubleValue } == SplashMark.sheets.map(\.turn))
        let cell = mark["cell"]?.objectValue
        #expect(cell?["size"]?.doubleValue == SplashMark.cellSize && cell?["rx"]?.doubleValue == SplashMark.cellRadius)
        let cells = (mark["cells"]?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(cells.compactMap { $0["paint"]?.stringValue } == SplashMark.cells.map(\.paint.rawValue))
        #expect(cells.compactMap { $0["x"]?.doubleValue } == SplashMark.cells.map(\.x) && cells.compactMap { $0["y"]?.doubleValue } == SplashMark.cells.map(\.y))
        let shadow = mark["shadow"]?.objectValue
        #expect(["dx", "dy", "blur", "opacity"].compactMap { shadow?[$0]?.doubleValue }
            == [SplashMark.shadow.dx, SplashMark.shadow.dy, SplashMark.shadow.blur, SplashMark.shadow.opacity])
        func words(_ n: Double) -> String { jsNumberString(n) }
        #expect(mark["stack"]?.stringValue == "translate(512 512) scale(\(words(SplashMark.fit))) "
            + "translate(\(words(-SplashMark.middle.x)) \(words(-SplashMark.middle.y)))")
    }

    /// The E in reading order: ten days, and the empty cells none of them.
    @Test func theDays() {
        #expect(SplashMark.days == 10 && SplashMark.cells.count == 15)
        #expect(SplashMark.cells.compactMap(\.day) == Array(0..<10))
        #expect(SplashMark.cells.allSatisfy { ($0.day == nil) == ($0.paint == .cell) })
    }

    @Test func theTimesAreTheWebs() {
        let times = Self.fixture["times"]?.objectValue ?? [:]
        let mine: [String: Double] = [
            "at": Motion.at, "fan": Motion.fan, "fan-gap": Motion.fanGap, "day": Motion.day, "day-gap": Motion.dayGap,
            "days-at": Motion.daysAt, "wave": Motion.wave, "wave-at": Motion.waveAt, "wave-gap": Motion.waveGap,
        ]
        #expect(times.compactMapValues(\.doubleValue) == mine.mapValues { jsRound($0 * 1000) })
        #expect(Self.fixture["in"]?.stringValue == "240" && Motion.fadeIn == 0.24)
        #expect(Self.fixture["tile"]?.stringValue == "600" && Motion.settle == 0.6)
        #expect(Self.fixture["spring"]?.arrayValue?.compactMap(\.doubleValue) == [Motion.spring.x1, Motion.spring.y1, Motion.spring.x2, Motion.spring.y2])
    }

    /// Each animation's keyframes, met at the moments they name.
    @Test func theKeyframesAreTheWebs() {
        let frames = Self.fixture["keyframes"]?.objectValue ?? [:]
        func rows(_ name: String) -> [(at: [Double], row: JSONObject)] {
            (frames[name]?.arrayValue ?? []).compactMap(\.objectValue).map { row in
                let at = (row["at"]?.arrayValue ?? []).compactMap(\.stringValue)
                return (at.map { $0 == "from" ? 0 : (Double($0.dropLast()) ?? -1) / 100 }, row)
            }
        }
        func number(_ row: JSONObject, _ key: String) -> Double? { row[key]?.stringValue.flatMap { Double($0.hasPrefix(".") ? "0\($0)" : $0) } }
        let start = Motion.at + Motion.waveAt
        #expect(rows("splash-wave").flatMap(\.at).sorted() == [0, 0.07, 0.17, 0.26, 1])
        for (at, row) in rows("splash-wave") {
            for share in at {
                for day in [0, 9] {
                    let stands = Motion.frame(after: start + Double(day) * Motion.waveGap + share * Motion.wave).days[day]
                    #expect(abs(stands.opacity - (number(row, "opacity") ?? -1)) < 1e-6, "day \(day) at \(share)")
                    #expect(abs(stands.scale - (number(row, "scale") ?? -1)) < 1e-6, "day \(day) at \(share)")
                }
            }
        }
        #expect(rows("splash-give").flatMap(\.at).sorted() == [0, 0.12, 0.34, 1])
        for (at, row) in rows("splash-give") {
            for share in at {
                let turns = Motion.frame(after: start + share * Motion.wave).turns
                for (turn, sheet) in zip(turns, SplashMark.sheets) {
                    #expect(abs(turn - sheet.turn * (number(row, "turn") ?? 1)) < 1e-4, "\(sheet.paint) at \(share)")
                }
            }
        }
        let first = Motion.frame(after: Motion.at)
        #expect(rows("splash-in").compactMap { number($0.row, "opacity") } == [first.opacity])
        #expect(rows("splash-tile").compactMap { number($0.row, "scale") } == [first.tileScale])
        #expect(rows("splash-day").compactMap { number($0.row, "scale") } == [first.days[0].scale])
        #expect(rows("splash-day").compactMap { number($0.row, "opacity") } == [first.days[0].opacity])
        #expect(first.turns == [0, 0, 0], "the sheets start one on another")
    }

    /// Nothing for 600 ms, then the whole, the sheets, the days, the wave.
    @Test func theOrderItRunsIn() {
        for t in [0, 0.3, 0.6] { #expect(Motion.frame(after: t).opacity == 0 && !Motion.isShowing(after: t)) }
        #expect(Motion.isShowing(after: 0.75) && Motion.frame(after: 0.85).opacity == 1)
        // The far sheet sets off first and each runs a little past its place.
        let early = Motion.frame(after: 0.66).turns
        #expect(early[0] > 0 && early[1] == 0 && early[2] == 0)
        let peaks = stride(from: 0.6, through: 1.6, by: 0.01).map { Motion.frame(after: $0).turns }
        #expect((peaks.map { $0[0] }.max() ?? 0) > 12.5 && (peaks.map { $0[2] }.min() ?? 0) < -8.3)
        // The days are ticked in reading order.
        let ticking = Motion.frame(after: Motion.at + Motion.daysAt + 0.2).days
        #expect(ticking[0].opacity > ticking[2].opacity && ticking[2].opacity > ticking[3].opacity && ticking[4].opacity == 0)
        // At rest between the two, as the mark is drawn.
        #expect(Motion.frame(after: Motion.at + 2) == SplashFrame())
        #expect(SplashFrame().turns == [12, 2, -8])
        // It goes on for as long as the wait does.
        let turn = Motion.at + Motion.waveAt + 0.07 * Motion.wave
        #expect(abs(Motion.frame(after: turn + 20 * Motion.wave).days[0].opacity) < 1e-6)
    }

    @Test func stillUnderReduceMotion() {
        for t in [0.61, 0.9, 3, 30] {
            var frame = Motion.frame(after: t, still: true)
            frame.opacity = 1
            #expect(frame == SplashFrame(), "\(t)")
        }
        #expect(Motion.frame(after: 0.6, still: true).opacity == 0 && Motion.frame(after: 0.73, still: true).opacity == 1)
    }

    @Test func aCurve() {
        let linear = DesignMetrics.Curve(0.25, 0.25, 0.75, 0.75)
        for x in [-1, 0, 0.1, 0.5, 0.9, 1, 2] { #expect(abs(linear.value(at: x) - min(1, max(0, x))) < 1e-9) }
        // `cubic-bezier(.42, 0, .58, 1)` is symmetric.
        let ease = DesignMetrics.Curve(0.42, 0, 0.58, 1)
        #expect(abs(ease.value(at: 0.5) - 0.5) < 1e-9 && abs(ease.value(at: 0.2) + ease.value(at: 0.8) - 1) < 1e-9)
        #expect(stride(from: 0, through: 1, by: 0.01).map(Motion.spring.value).contains { $0 > 1.05 }, "it runs past its place")
    }
}
