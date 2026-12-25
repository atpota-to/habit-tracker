import SwiftUI
import Testing
import TrackerKit
import UIKit

@testable import Tracker

/// Scratch, never committed: how a pair of dates is laid out at first, and then.
@MainActor struct ZZDatesF72C {
    private struct Page: View {
        @State var start = "2026-10-18"
        @State var end = "2026-11-16"
        var body: some View {
            FormPair {
                OptionalDateField(label: "Starts", day: $start, start: .now).formShare(least: 150)
                OptionalDateField(label: "Ends", day: $end, start: .now).formShare(least: 150)
            }
            .padding(.horizontal, 20).frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private static func pickers(_ view: UIView) -> [UIDatePicker] {
        (view as? UIDatePicker).map { [$0] } ?? view.subviews.flatMap(pickers)
    }

    @Test func dates() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        var said: [String] = ["\(ProcessInfo.processInfo.operatingSystemVersionString) \(Locale.current.identifier)"]
        for round in 1 ... 2 {
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            let host = UIHostingController(rootView: Page())
            window.rootViewController = host
            window.isHidden = false
            for step in 0 ..< 12 {
                host.view.layoutIfNeeded()
                let all = Self.pickers(host.view)
                said.append("\(round).\(step) " + all.map {
                    let at = $0.convert($0.bounds, to: host.view)
                    let fits = $0.systemLayoutSizeFitting(CGSize(width: 0, height: 0)), own = $0.intrinsicContentSize
                    return String(format: "at %.0f,%.0f w%.0f fits %.0f own %.0f", at.minX, at.minY, at.width, fits.width, own.width)
                }.joined(separator: " | "))
                try await Task.sleep(for: .milliseconds(step < 6 ? 8 : 120))
            }
            window.isHidden = true
        }
        try said.joined(separator: "\n").write(toFile: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/f72-c/dates.txt", atomically: true, encoding: .utf8)
    }
}
