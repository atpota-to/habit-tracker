import SwiftUI
import Testing
import TrackerKit
import UIKit
import WidgetKit

@testable import Tracker

/// Scratch, never committed: the widgets' faces, each as a picture.
@MainActor struct ZZGlanceF72C {
    private static let out = "/private/tmp/claude-501/s/285632413746/scratchpad/shots/f72-c/glance/"

    private func card(_ view: some View, _ size: CGSize, _ ground: Color, margin: CGFloat = 16) -> some View {
        view.padding(margin).frame(width: size.width, height: size.height).background(ground).clipShape(.rect(cornerRadius: 24))
    }

    private func sheet(_ scheme: ColorScheme) -> some View {
        let small = CGSize(width: 170, height: 170), wide = CGSize(width: 364, height: 170), lock = CGSize(width: 172, height: 76)
        let long = NextCheckinSnapshot(id: "a", name: "After lunch and before the school run", line: "Next at 20:30", time: "20:30", toGo: 6, total: 7)
        let none = ChallengeGlance(id: "c", name: "Swim the length of the river", place: nil, figure: "", line: "Starts on Monday 28 December", labelID: .slate)
        let words = "Open the app and sign in first."
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                card(TodayGlanceView(reading: .ready(GlanceSamples.today), family: .systemSmall), small, Palette.surface)
                card(TodayGlanceView(reading: .ready(TodayGlance(done: 5, total: 5, rows: [])), family: .systemSmall), small, Palette.surface)
                card(TodayGlanceView(reading: .ready(GlanceSamples.today), family: .systemMedium), wide, Palette.surface)
            }
            HStack(spacing: 12) {
                card(CheckinGlanceView(reading: .ready(GlanceSamples.nextCheckin), family: .systemSmall), small, Palette.checkin)
                card(CheckinGlanceView(reading: .ready(long), family: .systemSmall), small, Palette.checkin)
                card(CheckinGlanceView(reading: .ready(GlanceSamples.nextCheckin), family: .systemMedium), wide, Palette.checkin)
            }
            HStack(spacing: 12) {
                card(ChallengeGlanceView(reading: .ready(GlanceSamples.challenge), family: .systemSmall), small, TrackerLabel.brick.palette.tint)
                card(ChallengeGlanceView(reading: .ready(none), family: .systemSmall), small, TrackerLabel.slate.palette.tint)
                card(ChallengeGlanceView(reading: .ready(GlanceSamples.challenge), family: .systemMedium), wide, TrackerLabel.brick.palette.tint)
            }
            HStack(spacing: 12) {
                card(GlanceNothing(words: words, family: .systemSmall), small, Palette.surface)
                card(GlanceNothing(words: "The challenge you’re in that ends soonest shows here.", family: .systemSmall), small, Palette.surface)
                card(GlanceNothing(words: "Your check-ins haven’t loaded yet.", family: .systemMedium, ink: Palette.checkinInk), wide, Palette.checkin)
            }
            HStack(spacing: 12) {
                card(CheckinGlanceView(reading: .ready(GlanceSamples.nextCheckin), family: .accessoryRectangular), lock, .gray, margin: 6)
                card(ChallengeGlanceView(reading: .ready(GlanceSamples.challenge), family: .accessoryRectangular), lock, .gray, margin: 6)
                card(CheckinGlanceView(reading: .ready(GlanceSamples.nextCheckin), family: .accessoryCircular), CGSize(width: 76, height: 76), .gray, margin: 2)
                card(CheckinGlanceView(reading: .ready(long), family: .accessoryCircular), CGSize(width: 76, height: 76), .gray, margin: 2)
            }
            .environment(\.widgetRenderingMode, .vibrant).foregroundStyle(.white)
            VStack(spacing: 12) {
                TimerGlanceView(clock: TimerGlance(trackerName: "Deep work", category: "Writing", startedAt: .now - 3725, label: .plum))
                    .background(TrackerLabel.plum.palette.tint).clipShape(.rect(cornerRadius: 24)).frame(width: 370)
                TimerGlanceView(clock: TimerGlance(trackerName: "Deep work on the long report", category: "Writing", startedAt: .now - 372_5, label: .mustard))
                    .background(TrackerLabel.mustard.palette.tint).clipShape(.rect(cornerRadius: 24)).frame(width: 370)
            }
        }
        .padding(16)
        .background(scheme == .dark ? Color(white: 0.25) : Color(white: 0.8))
    }

    @Test(arguments: [("light", false), ("dark", true)], [("large", DynamicTypeSize.large), ("xxxl", .xxxLarge), ("ax5", .accessibility5)])
    func draw(_ theme: (String, Bool), _ text: (String, DynamicTypeSize)) async throws {
        let scheme: ColorScheme = theme.1 ? .dark : .light, size = CGSize(width: 760, height: 1180)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.overrideUserInterfaceStyle = theme.1 ? .dark : .light
        let host = UIHostingController(rootView: sheet(scheme).environment(\.colorScheme, scheme).dynamicTypeSize(text.1))
        host.safeAreaRegions = []
        window.rootViewController = host
        window.isHidden = false
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(400))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let png = UIGraphicsImageRenderer(size: size, format: format).pngData { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        try png.write(to: URL(fileURLWithPath: Self.out + "sheet-\(theme.0)-\(text.0).png"))
        window.isHidden = true
    }
}
