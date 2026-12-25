import SwiftUI
import Testing
import TrackerIntents
import TrackerKit
import UIKit
import WidgetKit
@testable import Tracker

@MainActor struct ScratchGlanceShots {
    static let out = "/private/tmp/claude-501/s/285632413746/scratchpad/shots/n61-widgets"

    struct Card<V: View>: View {
        let size: CGSize
        let margin: CGFloat
        let mode: WidgetRenderingMode
        let back: Color
        @ViewBuilder let content: V
        var body: some View {
            content.padding(margin).frame(width: size.width, height: size.height)
                .foregroundStyle(mode == .fullColor ? AnyShapeStyle(Palette.ink) : AnyShapeStyle(.white))
                .background(mode == .fullColor ? back : Color(white: 0.35))
                .clipShape(.rect(cornerRadius: margin == 0 ? 8 : 24))
                .environment(\.widgetRenderingMode, mode)
        }
    }

    static func size(_ f: WidgetFamily, tight: Bool) -> CGSize {
        switch f {
        case .systemSmall: tight ? CGSize(width: 148, height: 148) : CGSize(width: 162, height: 162)
        case .systemMedium: tight ? CGSize(width: 321, height: 148) : CGSize(width: 346, height: 162)
        case .accessoryCircular: CGSize(width: 72, height: 72)
        case .accessoryRectangular: CGSize(width: 160, height: 72)
        default: CGSize(width: 234, height: 26)
        }
    }

    static func rows(_ n: Int, done: Int, area: String? = nil) -> TodayGlance {
        let all: [(String, TrackerLabel, GlyphName, String)] = [("Stretch", .moss, .stretch, "toggle"), ("Meds with breakfast and a full glass", .slate, .yesNo, "toggle"), ("Water", .slate, .water, "counter"), ("Read", .plum, .book, "toggle"), ("Mood", .kraft, .mood, "rating"), ("Walk", .mustard, .run, "toggle"), ("Sleep", .brick, .sleep, "value")]
        let rows = all.prefix(n).enumerated().map { i, a in TodayGlance.Row(tracker: TrackerSnapshot(id: "at://did:plc:x/to.atpota.tracker.number/\(i)", name: a.0, substrate: .number, inputMethod: a.3, labelID: a.1, glyph: a.2), isDone: i < done) }
        return TodayGlance(area: area.map { FolderSnapshot(id: "at://did:plc:x/to.atpota.tracker.folder/a", name: $0, memberIDs: [], reading: "") }, done: done, total: n, rows: rows)
    }

    struct Sheet: View {
        let mode: WidgetRenderingMode, tight: Bool
        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                ForEach([WidgetFamily.systemSmall, .systemMedium], id: \.self) { f in
                    HStack(spacing: 10) {
                        ForEach(Array([rows(7, done: 2), rows(4, done: 4, area: "Morning and mobility"), rows(1, done: 0)].enumerated()), id: \.offset) { _, g in
                            Card(size: size(f, tight: tight), margin: 16, mode: mode, back: Palette.surface) { TodayGlanceView(reading: .ready(g), family: f) }
                        }
                        Card(size: size(f, tight: tight), margin: 16, mode: mode, back: Palette.surface) { TodayGlanceView(reading: .nothing("Open the app and sign in first.", path: "/"), family: f) }
                    }
                }
                ForEach([WidgetFamily.systemSmall, .systemMedium], id: \.self) { f in
                    HStack(spacing: 10) {
                        ForEach([NextCheckinSnapshot(id: "e", name: "Evening check-in", line: "6 to go", toGo: 6, total: 7), NextCheckinSnapshot(id: "e", name: "Evening check-in", line: "Next at 20:30", time: "20:30", toGo: 7, total: 7), NextCheckinSnapshot(id: "e", name: "A long name for a check-in after lunch", line: "Ready when you are", toGo: 7, total: 7)], id: \.self) { n in
                            Card(size: size(f, tight: tight), margin: 16, mode: mode, back: Palette.checkin) { CheckinGlanceView(reading: .ready(n), family: f) }
                        }
                        Card(size: size(f, tight: tight), margin: 16, mode: mode, back: Palette.checkin) { CheckinGlanceView(reading: .nothing("Check-ins are paused.", path: "/"), family: f) }
                    }
                }
                ForEach([WidgetFamily.systemSmall, .systemMedium], id: \.self) { f in
                    HStack(spacing: 10) {
                        ForEach([ChallengeGlance(id: "", name: "Autumn kilometres", place: "3rd of 6", figure: "47.6 km", line: "4.4 km to 2nd", labelID: .brick), ChallengeGlance(id: "", name: "Read together this winter", place: nil, figure: "12", line: "Your own count. The standings aren’t here yet.", labelID: .plum), ChallengeGlance(id: "", name: "Autumn kilometres", place: nil, figure: "47.6 km", line: "Most km between 7 December and 6 January", labelID: .slate)], id: \.self) { c in
                            Card(size: size(f, tight: tight), margin: 16, mode: mode, back: c.labelID.palette.tint) { ChallengeGlanceView(reading: .ready(c), family: f) }
                        }
                        Card(size: size(f, tight: tight), margin: 16, mode: mode, back: Palette.surface) { ChallengeGlanceView(reading: .nothing("The challenge you’re in that ends soonest shows here.", path: "/"), family: f) }
                    }
                }
            }
            .padding(12).background(Color(white: 0.6))
        }
    }

    struct Lock: View {
        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                ForEach([WidgetFamily.accessoryCircular, .accessoryRectangular, .accessoryInline], id: \.self) { f in
                    HStack(spacing: 10) {
                        ForEach([NextCheckinSnapshot(id: "e", name: "Evening check-in", line: "6 to go", toGo: 6, total: 7), NextCheckinSnapshot(id: "e", name: "Evening check-in", line: "Next at 20:30", time: "20:30", toGo: 7, total: 7)], id: \.self) { n in
                            Card(size: size(f, tight: false), margin: 0, mode: .vibrant, back: .black) { CheckinGlanceView(reading: .ready(n), family: f) }
                        }
                        Card(size: size(f, tight: false), margin: 0, mode: .vibrant, back: .black) { CheckinGlanceView(reading: .nothing("Check-ins are paused.", path: "/"), family: f) }
                    }
                }
                HStack(spacing: 10) {
                    ForEach([ChallengeGlance(id: "", name: "Autumn kilometres", place: "3rd of 6", figure: "47.6 km", line: "4.4 km to 2nd", labelID: .brick), ChallengeGlance(id: "", name: "Autumn kilometres", place: nil, figure: "47.6 km", line: "Most km between 7 December and 6 January", labelID: .slate)], id: \.self) { c in
                        Card(size: size(.accessoryRectangular, tight: false), margin: 0, mode: .vibrant, back: .black) { ChallengeGlanceView(reading: .ready(c), family: .accessoryRectangular) }
                    }
                    Card(size: size(.accessoryRectangular, tight: false), margin: 0, mode: .vibrant, back: .black) { ChallengeGlanceView(reading: .nothing("The challenge you’re in that ends soonest shows here.", path: "/"), family: .accessoryRectangular) }
                }
            }
            .padding(12).background(Color(white: 0.35))
        }
    }

    struct Clocks: View {
        var body: some View {
            let clocks = [TimerGlance(trackerName: "Guitar", category: "Scales", startedAt: .now - 1475, label: .plum), TimerGlance(trackerName: "Deep work on the long report", category: nil, startedAt: .now - 37445, label: .moss)]
            VStack(spacing: 10) {
                ForEach(clocks, id: \.self) { c in
                    TimerGlanceView(clock: c).frame(width: 370).background(c.label.palette.tint, in: .rect(cornerRadius: 24))
                    TimerGlanceView(clock: c, isSmall: true).frame(width: 170).background(c.label.palette.tint, in: .rect(cornerRadius: 18))
                    HStack { TimerGlanceName(clock: c, onBlack: true); Spacer(); TimerGlanceElapsed(clock: c) }.dynamicTypeSize(...DynamicTypeSize.largestInWidget).foregroundStyle(.white).padding().frame(width: 370).background(.black)
                    TimerGlanceStop(clock: c, isWide: true).dynamicTypeSize(...DynamicTypeSize.largestInWidget).padding().frame(width: 370).background(.black)
                }
            }
            .padding(12).background(Color(white: 0.6))
        }
    }

    func shoot(_ name: String, _ size: CGSize, _ view: some View, dark: Bool = false, text: DynamicTypeSize = .large) throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: view.dynamicTypeSize(text).fixedSize())
        host.safeAreaRegions = []
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        window.rootViewController = host
        window.frame = CGRect(origin: .zero, size: size)
        window.isHidden = false
        defer { window.isHidden = true }
        RunLoop.main.run(until: .now + 0.4)
        let format = UIGraphicsImageRendererFormat(); format.scale = 2
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true) }
        try #require(image.pngData()).write(to: URL(filePath: "\(Self.out)/\(name).png"))
    }

    @Test func all() throws {
        let big = CGSize(width: 1450, height: 1070)
        try shoot("home-light", big, Sheet(mode: .fullColor, tight: false))
        try shoot("home-dark", big, Sheet(mode: .fullColor, tight: false), dark: true)
        try shoot("home-tinted", big, Sheet(mode: .accented, tight: false), dark: true)
        try shoot("home-ax5", CGSize(width: 1350, height: 980), Sheet(mode: .fullColor, tight: true), text: .accessibility5)
        try shoot("home-tight", CGSize(width: 1350, height: 980), Sheet(mode: .fullColor, tight: true))
        try shoot("lock", CGSize(width: 740, height: 320), Lock(), dark: true)
        try shoot("lock-ax5", CGSize(width: 740, height: 320), Lock(), dark: true, text: .accessibility5)
        try shoot("clock-light", CGSize(width: 400, height: 660), Clocks())
        try shoot("clock-dark", CGSize(width: 400, height: 660), Clocks(), dark: true)
        try shoot("clock-ax5", CGSize(width: 400, height: 960), Clocks(), text: .accessibility5)
    }
}
