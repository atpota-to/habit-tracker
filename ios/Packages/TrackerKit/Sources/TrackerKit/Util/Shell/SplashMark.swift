// The app's mark in motion, while the app loads for nobody known
// (docs/ios/port/11-screens-home-checkin.md §2.1a; the web's
// `ui/brandMark.js`, `ui/splash.js` and `ui/splash.css`): the drawing on its
// 1024 grid, and how each part of it stands at a moment. The app's
// `BootSplash` draws it.
//
// The order it runs in, from `SplashMotion.at`: the whole fades in as the tile
// settles up to size; the sheets, one on another, turn out from the foot; the
// E's days are ticked in reading order; then, for as long as the wait lasts, a
// wave runs through the days as the sheets give a little and settle.

import Foundation

/// The mark's drawing (web D-42): a sheet of cells set down at a tilt, the
/// filled ones an E, on two sheets of paper.
public enum SplashMark {
    /// A `--brand-*` token.
    public enum Paint: String, Sendable, CaseIterable {
        case sheet, paper, paperFar, cell, brick, mustard, moss, slate, plum
    }

    /// One sheet: its paint, and how far it is turned (degrees, clockwise).
    public struct Sheet: Sendable, Hashable {
        public let paint: Paint
        public let turn: Double
    }

    public struct Cell: Sendable, Hashable {
        public let x: Double
        public let y: Double
        public let paint: Paint
        /// Its place in the E in reading order; nil for an empty one.
        public let day: Int?
    }

    public struct Box: Sendable, Hashable {
        public let x: Double
        public let y: Double
        public let width: Double
        public let height: Double
        public let radius: Double

        /// The app makes one for each cell (`BootSplash`), from outside the
        /// package, where a struct's own initializer can't be reached.
        public init(x: Double, y: Double, width: Double, height: Double, radius: Double) {
            self.x = x
            self.y = y
            self.width = width
            self.height = height
            self.radius = radius
        }
    }

    public static let size = 1024.0
    /// The tile's corner, as a share of its side.
    public static let cornerShare = 229.0 / 1024
    /// A sheet, before it is turned.
    public static let sheet = Box(x: 244, y: 112, width: 536, height: 800, radius: 100)
    /// Every sheet turns about one point under the stack.
    public static let pivot = (x: 512.0, y: 940.0)
    /// Back to front. The last carries the cells.
    public static let sheets = [Sheet(paint: .paperFar, turn: 12), Sheet(paint: .paper, turn: 2), Sheet(paint: .sheet, turn: -8)]
    public static let cellSize = 108.0
    public static let cellRadius = 30.0
    /// Under each sheet, in black at half strength.
    public static let shadow = (dx: 6.0, dy: 16.0, blur: 16.0, opacity: 0.5)

    /// Five rows of three, a row a colour.
    public static let cells: [Cell] = {
        let rows: [(Paint, [Bool])] = [
            (.brick, [true, true, true]), (.mustard, [true, false, false]), (.moss, [true, true, false]),
            (.slate, [true, false, false]), (.plum, [true, true, true]),
        ]
        var day = 0
        return rows.enumerated().flatMap { row, line in
            line.1.enumerated().map { column, isOn in
                defer { if isOn { day += 1 } }
                return Cell(x: 326 + Double(column) * 132, y: 194 + Double(row) * 132, paint: isOn ? line.0 : .cell, day: isOn ? day : nil)
            }
        }
    }()
    /// How many days the E has.
    public static let days = cells.count { $0.day != nil }

    /// How the stack is set on the tile: scaled by `fit` about `middle`, which
    /// goes to the tile's own. The fan leans, so its middle is that of the box
    /// round its sheets as turned (`stackMiddle`).
    public static let fit = 0.99
    public static let middle: (x: Double, y: Double) = {
        let (left, right) = (sheet.x + sheet.radius, sheet.x + sheet.width - sheet.radius)
        let (top, bottom) = (sheet.y + sheet.radius, sheet.y + sheet.height - sheet.radius)
        var (xs, ys): ([Double], [Double]) = ([], [])
        for sheet in sheets {
            let t = sheet.turn * .pi / 180
            for (x, y) in [(left, top), (right, top), (left, bottom), (right, bottom)] {
                let (dx, dy) = (x - pivot.x, y - pivot.y)
                xs.append(pivot.x + dx * cos(t) - dy * sin(t))
                ys.append(pivot.y + dx * sin(t) + dy * cos(t))
            }
        }
        // The corners' circles reach as far out on every side.
        func middle(_ all: [Double]) -> Double { ((all.min() ?? 0) + (all.max() ?? 0)) / 2 }
        return (jsRound(middle(xs) * 100) / 100, jsRound(middle(ys) * 100) / 100)
    }()
}

/// How the splash stands at a moment.
public struct SplashFrame: Sendable, Hashable {
    public struct Day: Sendable, Hashable {
        public var opacity = 1.0
        public var scale = 1.0
    }

    /// The whole of it.
    public var opacity = 1.0
    public var tileScale = 1.0
    /// How far each sheet is turned, degrees, back to front.
    public var turns = SplashMark.sheets.map(\.turn)
    /// The E's days, in reading order.
    public var days = Array(repeating: Day(), count: SplashMark.days)
}

/// `ui/splash.css`. Seconds from when the wait began.
public enum SplashMotion {
    /// Nothing for this long, so a wait that is over at once draws no splash.
    public static let at = 0.6
    public static let fadeIn = 0.24
    public static let settle = 0.6
    public static let fan = 0.72
    public static let fanGap = 0.07
    public static let day = 0.32
    public static let dayGap = 0.05
    public static let daysAt = 0.38
    public static let wave = 3.0
    public static let waveAt = 2.1
    public static let waveGap = 0.06
    public static let spring = DesignMetrics.Curve(0.34, 1.5, 0.64, 1)
    /// What it has to have faded in by before what follows dissolves out of it
    /// rather than taking its place.
    public static let showing = 0.5

    /// - Parameter still: Reduce Motion: the mark is still and only fades in.
    public static func frame(after seconds: Double, still: Bool = false) -> SplashFrame {
        let t = seconds - at
        var frame = SplashFrame()
        if still {
            frame.opacity = share(t, DesignMetrics.Duration.fade)
            return frame
        }
        frame.opacity = DesignMetrics.Curve.easeOut.value(at: share(t, fadeIn))
        frame.tileScale = 0.88 + 0.12 * DesignMetrics.Curve.settle.value(at: share(t, settle))
        let give = t < waveAt ? 1 : along(gives, turn(t - waveAt))
        for (k, sheet) in SplashMark.sheets.enumerated() {
            frame.turns[k] = sheet.turn * spring.value(at: share(t - Double(k) * fanGap, fan)) * give
        }
        for n in frame.days.indices {
            let since = t - waveAt - Double(n) * waveGap
            if since >= 0 {
                frame.days[n] = .init(opacity: along(dims, turn(since)), scale: along(shrinks, turn(since)))
            } else {
                let p = spring.value(at: share(t - daysAt - Double(n) * dayGap, day))
                frame.days[n] = .init(opacity: min(1, p), scale: 0.4 + 0.6 * p)
            }
        }
        return frame
    }

    /// On the page and past its fade in.
    public static func isShowing(after seconds: Double, still: Bool = false) -> Bool {
        frame(after: seconds, still: still).opacity >= showing
    }

    // MARK: The keyframes

    private typealias Key = (at: Double, value: Double)
    /// The sheets give a quarter further as the wave sets off.
    private static let gives: [Key] = [(0, 1), (0.12, 1.25), (0.34, 1), (1, 1)]
    private static let dims: [Key] = [(0, 1), (0.07, 0), (0.17, 1), (0.26, 1), (1, 1)]
    private static let shrinks: [Key] = [(0, 1), (0.07, 0.5), (0.17, 1.1), (0.26, 1), (1, 1)]

    /// How far through a part that lasts `length` is, 0 to 1.
    private static func share(_ t: Double, _ length: Double) -> Double { min(1, max(0, t / length)) }
    private static func turn(_ t: Double) -> Double { (t / wave).truncatingRemainder(dividingBy: 1) }

    /// Between two keys, on the web's ease in and out.
    private static func along(_ keys: [Key], _ p: Double) -> Double {
        guard let next = keys.firstIndex(where: { $0.at > p }), next > 0 else { return keys.last?.value ?? 1 }
        let (from, to) = (keys[next - 1], keys[next])
        return from.value + (to.value - from.value) * DesignMetrics.Curve.easeInOut.value(at: (p - from.at) / (to.at - from.at))
    }
}

extension DesignMetrics.Curve {
    /// Where the curve is when `x` of the time has gone, as `cubic-bezier`
    /// works it out; past 1 for one that overshoots.
    public func value(at x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        func point(_ a: Double, _ b: Double, _ t: Double) -> Double {
            let u = 1 - t
            return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
        }
        // `x` only ever grows with `t`.
        var (low, high) = (0.0, 1.0)
        for _ in 0..<40 {
            let t = (low + high) / 2
            if point(x1, x2, t) < x { low = t } else { high = t }
        }
        return point(y1, y2, (low + high) / 2)
    }
}
