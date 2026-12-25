// A time tracker's clock (docs/ios/port/10-design-system.md §9.11; the web's
// `ClockFace.jsx`): the time gone by, Start or Stop, and what it is spent on.
// The screen owns the clock and ticks it:
//
//     TimelineView(.periodic(from: startedAt, by: 1)) { tick in
//         ClockFace(running: true, elapsed: Int(tick.date.timeIntervalSince(startedAt)), …)
//     }

import SwiftUI
import TrackerKit

struct ClockFace: View {
    private let running: Bool
    private let elapsed: Int
    private let line: String?
    private let startLabel: String
    private let stopLabel: String
    private let categories: [PickOption<String>]
    private let category: String?
    private let categoriesLabel: String
    private let timerLabel: String
    private let surface: InputSurface
    private let onCategory: (String) -> Void
    private let onStart: () -> Void
    private let onStop: () -> Void
    @Environment(\.trackerLabel) private var label
    @Environment(\.cardRoom) private var room
    @State private var presses = 0

    /// - Parameters:
    ///   - elapsed: Seconds since it started; stopped, the day's own, with
    ///     `line` saying so.
    ///   - line: "Since 19:24", "1h 06m today".
    ///   - categories: Locked, but for the chosen one, while the clock runs.
    ///   - timerLabel: What the time is of, for VoiceOver: "Reading".
    init(
        running: Bool, elapsed: Int, line: String? = nil, startLabel: String = DesignStrings.start,
        stopLabel: String = DesignStrings.stop, categories: [PickOption<String>] = [], category: String? = nil,
        categoriesLabel: String = DesignStrings.category, timerLabel: String = DesignStrings.timer,
        surface: InputSurface = .card, onCategory: @escaping (String) -> Void = { _ in }, onStart: @escaping () -> Void,
        onStop: @escaping () -> Void
    ) {
        self.running = running
        self.elapsed = elapsed
        self.line = line
        self.startLabel = startLabel
        self.stopLabel = stopLabel
        self.categories = categories
        self.category = category
        self.categoriesLabel = categoriesLabel
        self.timerLabel = timerLabel
        self.surface = surface
        self.onCategory = onCategory
        self.onStart = onStart
        self.onStop = onStop
    }

    var body: some View {
        VStack(spacing: 10) {
            VStack(spacing: 2) {
                Text(verbatim: A11yText.formatElapsed(seconds: Double(elapsed)))
                    .type(surface == .page ? .clockPage : room == .whole ? .clockCard : .solidHeroValue)
                    .foregroundStyle(surface.ink(label))
                    .accessibilityLabel(Text(verbatim: A11yText.timerText(label: timerLabel, seconds: Double(elapsed))))
                    .accessibilityAddTraits(running ? .updatesFrequently : [])
                if let line {
                    Text(verbatim: line).type(.row).foregroundStyle(surface.dim(label)).multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, room == .whole ? Space.s2 : 0)
            .padding(.bottom, room == .whole ? 14 : 0)
            if !categories.isEmpty {
                PickGroup(
                    label: categoriesLabel, options: categories.map(locked), selection: category,
                    onChange: { if !running { onCategory($0) } }, onCard: surface == .card, columns: min(3, categories.count))
            }
            if running {
                AnswerButton(stopLabel, icon: .stop, look: .quiet, surface: surface) { press(onStop) }
            } else {
                AnswerButton(startLabel, icon: .play, surface: surface) { press(onStart) }
            }
        }
        .haptic(.heavy, trigger: presses)
    }

    private func press(_ run: () -> Void) {
        presses += 1
        run()
    }

    private func locked(_ option: PickOption<String>) -> PickOption<String> {
        var option = option
        option.disabled = option.disabled || running && option.value != category
        return option
    }
}

#Preview("ClockFace") {
    let categories = ["Fiction", "Work", "News"].map { PickOption(value: $0, title: $0) }
    VStack(spacing: 0) {
        ClockFace(
            running: true, elapsed: 3972, line: "Since 19:24", categories: categories, category: "Fiction",
            timerLabel: "Reading", onStart: {}, onStop: {}
        )
        .padding()
        .background(TrackerLabel.plum.palette.solid)
        ClockFace(running: false, elapsed: 42, line: "Today", timerLabel: "Reading", surface: .page, onStart: {}, onStop: {}).padding()
    }
    .trackerLabel(.plum)
}

#Preview("ClockFace, dark, large text") {
    ClockFace(running: false, elapsed: 3972, line: "1h 06m today", timerLabel: "Reading", onStart: {}, onStop: {})
        .padding()
        .background(TrackerLabel.plum.palette.solid)
        .trackerLabel(.plum)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
