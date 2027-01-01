// `DesignMetrics` against `src/ui/tokens.css` (docs/ios/port/
// 10-design-system.md §5, §13): every `--r-*`, `--s-*`, size, `--fade-*`,
// `--dur-*` and `--ease-*` the web declares, read from the file, has its
// number here and nothing in the file is left out unnamed; then the literal
// sizes §5.1, §5.3 and §5.5 name. 00 §4.6 lists no suite for the file; this
// one is K2.9's.

import Foundation
import Testing
@testable import TrackerKit

@Suite(.enabled(if: LexiconSet.insideRepo(), "outside a repo checkout: no src/ to read"))
struct DesignMetricsTests {
    private typealias M = DesignMetrics

    /// The declarations of the first block of tokens.css (`:root`), by name.
    private static func tokens() throws -> [String: String] {
        let css = try #require(UnitsParityTests.read("src/ui/tokens.css"))
        var out: [String: String] = [:]
        for match in css.matches(of: /(--[a-z0-9-]+):\s*([^;]+);/) where out[String(match.1)] == nil {
            out[String(match.1)] = String(match.2)
        }
        return out
    }

    /// Every token this file's groups hold.
    private static let lengths: [String: Double] = [
        "--r-checkin-card": M.Radius.checkinCard, "--r-sheet": M.Radius.sheet, "--r-hero": M.Radius.hero,
        "--r-hero-desk": M.Radius.heroDesk, "--r-card": M.Radius.card, "--r-card-lg": M.Radius.cardLarge,
        "--r-choice": M.Radius.choice, "--r-button": M.Radius.button, "--r-field": M.Radius.field,
        "--r-pick": M.Radius.pick, "--r-segment": M.Radius.segment, "--r-nav": M.Radius.nav,
        "--r-chip": M.Radius.chip, "--r-cell": M.Radius.cell, "--r-kbd": M.Radius.kbd,
        "--s-1": M.Space.s1, "--s-2": M.Space.s2, "--s-3": M.Space.s3, "--s-4": M.Space.s4,
        "--s-5": M.Space.s5, "--s-6": M.Space.s6, "--s-7": M.Space.s7, "--s-8": M.Space.s8,
        "--s-10": M.Space.s10, "--s-12": M.Space.s12, "--s-14": M.Space.s14, "--s-16": M.Space.s16,
        "--gutter": M.Space.gutter, "--gutter-title": M.Space.gutterTitle, "--content-max": M.Space.contentMax,
        "--sub-max": M.Space.subMax, "--hint-w": M.hintW, "--hint-h": M.hintH,
        "--target": M.Size.target, "--button-h": M.Size.buttonH, "--button-h-panel": M.Size.buttonHPanel,
        "--button-h-sm": M.Size.buttonHSmall, "--field-h": M.Size.fieldH, "--row-h-min": M.Size.rowHMin,
        "--row-h": M.Size.rowH, "--chip-h": M.Size.chipH, "--cell": M.Size.cell, "--swatch": M.Size.swatch,
        "--checkbox": M.Size.checkbox, "--avatar-size": M.Size.avatar, "--icon": M.Size.icon,
        "--sidebar-w": M.Size.sidebarW, "--rail-w": M.Size.railW,
        "--inspector-w": M.Size.inspectorW, "--focus-col-w": M.Size.focusColW, "--dialog-max": M.Size.dialogMax,
        "--fade-edge": M.fadeEdge, "--fade-foot": M.fadeFoot,
    ]

    private static let durations: [String: Double] = [
        "--dur-card": M.Duration.card, "--dur-sheet": M.Duration.sheet, "--dur-rise": M.Duration.rise,
        "--dur-sink": M.Duration.sink, "--dur-push": M.Duration.push, "--dur-step": M.Duration.step,
        "--dur-tab": M.Duration.tab, "--dur-reveal": M.Duration.reveal, "--dur-fade": M.Duration.fade, "--dur-quick": M.Duration.quick,
    ]

    private static let curves: [String: DesignMetrics.Curve] = [
        "--ease-out": .easeOut, "--ease-in-out": .easeInOut, "--ease-settle": .settle,
    ]

    @Test func everyLengthIsTheWebs() throws {
        let css = try Self.tokens()
        for (name, value) in Self.lengths {
            let text = try #require(css[name], "\(name) is not in tokens.css")
            #expect(text == "\(jsNumberString(value))px", "\(name)")
        }
        // The tab bar's height is a sum since the web's 616b1224: its row and
        // what is under it, the home indicator's inset or 8.
        #expect(css["--tabbar-inset"] == "max(8px, var(--safe-bottom))")
        #expect(css["--tabbar-h"] == "calc(\(jsNumberString(M.Size.tabbarRow))px + var(--tabbar-inset))")
        #expect(M.Size.tabbarInset(safeBottom: 0) == 8 && M.Size.tabbarInset(safeBottom: 34) == 34)
        #expect(M.Size.tabbarH(safeBottom: 0) == 68 && M.Size.tabbarH(safeBottom: 24) == 84 && M.Size.tabbarH(safeBottom: 34) == 94)
        #expect(css["--r-full"] == "999px")
        #expect(DesignMetrics.Radius.full == .infinity)
        #expect(css["--main-pad"] == "clamp(16px, 4vw, 48px)")
    }

    @Test func everyTimeAndCurveIsTheWebs() throws {
        let css = try Self.tokens()
        for (name, seconds) in Self.durations {
            let text = try #require(css[name], "\(name) is not in tokens.css")
            #expect(text == "\(jsNumberString(jsRound(seconds * 1000)))ms", "\(name)")
        }
        for (name, c) in Self.curves {
            let text = try #require(css[name], "\(name) is not in tokens.css")
            let points = [c.x1, c.y1, c.x2, c.y2].map(jsNumberString).joined(separator: ", ")
            #expect(text == "cubic-bezier(\(points))", "\(name)")
        }
    }

    /// A length, time or curve the web adds must be ported, or named here.
    @Test func nothingInTheFileIsLeftOut() throws {
        // `--tabbar-h` and `--tabbar-inset` are functions of the safe area
        // (`everyLengthIsTheWebs`). `--dur-chart` and `--chart-stagger` time
        // the web's charts as they draw in (web D-51): the app has neither
        // Trends nor Insights (00's I-149; 10 §5.5).
        let notPorted: Set<String> = [
            "--r-full", "--main-pad", "--safe-top", "--safe-bottom", "--tabbar-h", "--tabbar-inset",
            "--dur-chart", "--chart-stagger",
        ]
        let css = try #require(UnitsParityTests.read("src/ui/tokens.css"))
        var seen = 0
        for group in ["Radius", "Space", "Sizes", "Motion"] {
            let start = try #require(css.range(of: "/* @group \(group) */"), "no \(group) group")
            let rest = css[start.upperBound...]
            let end = rest.range(of: "/* @group ")?.lowerBound ?? rest.endIndex
            for match in rest[..<end].matches(of: /(--[a-z0-9-]+):/) {
                let name = String(match.1)
                seen += 1
                let known = Self.lengths[name] != nil || Self.durations[name] != nil || Self.curves[name] != nil
                    || notPorted.contains(name) || name == "--motion-slide"
                #expect(known, "\(name) has no number in DesignMetrics")
            }
        }
        #expect(seen >= Self.lengths.count + Self.durations.count + Self.curves.count)
    }

    /// `clamp(16px, 4vw, 48px)` of the column's width.
    @Test func mainPad() {
        #expect(DesignMetrics.Space.mainPad(width: 0) == 16)
        #expect(DesignMetrics.Space.mainPad(width: 400) == 16)
        #expect(DesignMetrics.Space.mainPad(width: 1000) == 40)
        #expect(DesignMetrics.Space.mainPad(width: 1200) == 48)
        #expect(DesignMetrics.Space.mainPad(width: 2000) == 48)
    }

    /// The literals 10 §5.1, §5.3 and §5.5 name, against the modules that
    /// hold them, so a change on the web is seen here.
    @Test(arguments: [
        ("TrackerRow", ".icon", "border-radius", "11px", DesignMetrics.Radius.trackerRowIcon),
        ("TrackerRow", ".action", "border-radius", "22px", DesignMetrics.Radius.trackerRowAction),
        ("charts/MiniBars", ".bar", "border-radius", "6px", DesignMetrics.Radius.miniBar),
        ("charts/MiniBars", ".empty", "border-radius", "2px", DesignMetrics.Radius.miniBarStub),
        ("charts/MiniBars", ".empty", "height", "4px", MiniBarsGeometry.stub),
        ("charts/DayBoxes", ".box", "border-radius", "5px", DesignMetrics.Radius.dayBox),
        ("charts/MonthGrid", ".day", "border-radius", "9px", DesignMetrics.Radius.monthDay),
        ("Progress", ".seg", "border-radius", "3px", DesignMetrics.Radius.progressSegment),
        ("charts/HBar", ".stack", "border-radius", "6px", DesignMetrics.Radius.hBarStacked),
        ("charts/HBar", ".stack", "gap", "2px", HBarModel.gap),
        ("charts/HBar", ".seg", "min-width", "4px", HBarModel.minimumWidth),
        ("charts/HBar", ".track", "border-radius", "5px", DesignMetrics.Radius.hBarRow),
    ])
    func literalsMatchTheirModules(_ row: (file: String, rule: String, property: String, css: String, value: Double)) throws {
        let css = try #require(UnitsParityTests.read("src/ui/\(row.file).module.css"))
        let rule = try #require(css.range(of: "\n\(row.rule) {"), "\(row.file) has no \(row.rule)")
        let body = css[rule.upperBound...].prefix { $0 != "}" }
        #expect(body.contains("\(row.property): \(row.css);"), "\(row.file) \(row.rule) \(row.property)")
        #expect("\(jsNumberString(row.value))px" == row.css)
    }

    @Test func motionLiterals() {
        #expect(DesignMetrics.donePopScale == 1.08)
        #expect(DesignMetrics.donePopPeak == 0.4)
        #expect(DesignMetrics.stripRise == 4)
        #expect(DesignMetrics.toastSink == 8)
        #expect(DesignMetrics.fadeEdge == 24)
        #expect(DesignMetrics.fadeFoot == 32)
    }
}
