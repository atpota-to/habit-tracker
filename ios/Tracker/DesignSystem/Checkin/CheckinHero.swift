// The next check-in on Home, the one dark thing on the page (docs/ios/port/
// 10-design-system.md §9.11; the web's `CheckinHero.jsx`; D1, D1b, DD1).

import SwiftUI
import TrackerKit

/// One of the trackers a check-in will ask about.
struct QueueChip: Identifiable, Sendable, Hashable {
    var id: String
    var name: String
    var color: TrackerLabel

    init(id: String, name: String, color: TrackerLabel) {
        self.id = id
        self.name = name
        self.color = color
    }
}

struct CheckinHero: View {
    private let name: String
    private let state: A11yText.HeroState
    private let headline: String
    private let hasOwnHeadline: Bool
    private let line: String?
    private let streak: String?
    private let streakTarget: ActionTarget?
    private let queue: [QueueChip]
    private let queueLabel: String
    private let startLabel: String
    private let start: ActionTarget
    private let startKey: String?
    private let startFocus: AccessibilityFocusState<Bool>.Binding?
    private let layout: LayoutMode?
    private let headingLevel: Int

    @Environment(\.layoutMode) private var screenLayout
    @Environment(\.verticalSizeClass) private var height
    /// Narrower than an iPad's main column: the phone's sizes. The room inside
    /// the padding, which is what the web's container query measures.
    @State private var isNarrow = false

    /// - Parameters:
    ///   - headline: Replaces the state's own ("6 to go", "2 of 3 today").
    ///   - line: Under it: "About 2 minutes".
    ///   - streak: "23-day streak"; `streakTarget` makes it a link.
    ///   - startKey: The key that starts it, on iPad with a keyboard: "Space".
    ///   - startFocus: Puts VoiceOver on Start, when the card over it has gone.
    init(
        name: String, state: A11yText.HeroState = .due, remaining: Int = 0, done: Int = 0, total: Int = 0,
        nextTime: String? = nil, headline: String? = nil, line: String? = nil, streak: String? = nil,
        streakTarget: ActionTarget? = nil, queue: [QueueChip] = [], queueLabel: String = DesignStrings.heroQueue,
        startLabel: String? = nil, start: ActionTarget, startKey: String? = nil,
        startFocus: AccessibilityFocusState<Bool>.Binding? = nil, layout: LayoutMode? = nil, headingLevel: Int = 2
    ) {
        self.name = name
        self.state = state
        self.headline = headline
            ?? A11yText.heroHeadline(state: state, remaining: remaining, done: done, total: total, nextTime: nextTime)
        hasOwnHeadline = headline != nil
        self.line = line
        self.streak = streak
        self.streakTarget = streakTarget
        self.queue = queue
        self.queueLabel = queueLabel
        self.startLabel = startLabel ?? A11yText.heroStartLabel(state: state)
        self.start = start
        self.startKey = startKey
        self.startFocus = startFocus
        self.layout = layout
        self.headingLevel = headingLevel
    }

    private var isPad: Bool { (layout ?? screenLayout) == .desktop }
    /// Start beside the words: on an iPad, and on a phone on its side, where
    /// under the chips it would be behind the tab bar.
    private var isBeside: Bool { isPad || height == .compact }

    var body: some View {
        VStack(alignment: .leading, spacing: isPad ? 18 : 14) {
            head
            if isBeside {
                wideMiddle
                chips
            } else {
                words
                chips
                startButton.padding(.top, 2)
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width <= 520 } action: { isNarrow = $0 }
        .padding(isPad ? EdgeInsets(top: 26, leading: 32, bottom: 28, trailing: 32) : EdgeInsets(top: 20, leading: 22, bottom: 20, trailing: 22))
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Palette.checkinInk)
        .background(Palette.checkin, in: .rounded(isPad ? Radius.heroDesk : Radius.hero))
        .surfaceTone(.checkin)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: name))
    }

    private var head: some View {
        FlowLayout(spacing: Space.s3, lineSpacing: Space.s1, lines: .spread) {
            Text(verbatim: name)
                .type(isPad ? .rowSm : .secondary, weight: .bold)
                .foregroundStyle(Palette.checkinDim)
                .heading(headingLevel)
                // Before the streak, whose target begins above it.
                .accessibilitySortPriority(1)
            if let streak {
                if let streakTarget {
                    ActionLink(target: streakTarget) { streakWords(streak).streakTarget() }
                        .buttonStyle(StreakStyle())
                        .streakTarget(undoing: true)
                } else {
                    streakWords(streak)
                }
            }
        }
        .frame(minHeight: 24)
    }

    private func streakWords(_ streak: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(Palette.checkinInk).frame(width: Size.streakDot, height: Size.streakDot)
            Text(verbatim: streak).type(isPad ? .secondary : .caption, weight: .bold)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: The words

    private var words: some View {
        VStack(alignment: .leading, spacing: isPad ? 4 : 2) {
            BalancedLines {
                Text(verbatim: headline).type(headlineRole)
                Text(verbatim: BalancedLines.stacked(headline)).type(headlineRole).hidden()
            }
            .fixedSize(horizontal: false, vertical: true)
            if let line {
                Text(verbatim: line).type(isPad ? .row : .body, weight: .medium).foregroundStyle(Palette.checkinDim)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// "6 to go" is a figure and stays on its line. "One left from last night"
    /// is long, so it steps down; so does "One is waiting" beside Start on iPad.
    private var headlineRole: TypeRole {
        switch state {
        case .catchup, .upcoming: isPad && !isNarrow ? .hero : .question
        case .waiting: .hero
        case .due, .partial: isPad && !isNarrow ? .heroNumberPad : hasOwnHeadline ? .hero : .heroNumber
        }
    }

    /// Start stands beside the words, or takes the row under them when the two
    /// don't fit.
    private var wideMiddle: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: Space.s5) {
                words.frame(minWidth: 320, idealWidth: 320, maxWidth: .infinity)
                go.fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: Space.s5) {
                words
                go
            }
        }
    }

    private var go: some View {
        VStack(spacing: Space.s2) {
            startButton
            if isPad, let startKey { PressHint(key: startKey) }
        }
    }

    @ViewBuilder private var chips: some View {
        if !queue.isEmpty {
            FlowLayout(spacing: isPad ? 8 : 6) {
                ForEach(queue) { chip in
                    HStack(spacing: isPad ? 8 : 7) {
                        TrackerDot()
                        Text(verbatim: chip.name).type(.secondary, weight: .bold).lineLimit(1)
                    }
                    .padding(.leading, isPad ? 11 : 9)
                    .padding(.trailing, isPad ? 14 : 12)
                    .frame(minHeight: isPad ? 36 : Size.chipH)
                    .background(Palette.checkinChip, in: .capsule)
                    .trackerLabel(chip.color)
                    .accessibilityElement(children: .combine)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: queueLabel))
        }
    }

    private var startButton: some View {
        ActionLink(target: start) {
            HStack(spacing: 10) {
                Text(verbatim: startLabel).type(.button).multilineTextAlignment(.center)
                ConceptIconView(.arrowRight, size: 20, relativeTo: .title3)
            }
            .padding(.horizontal, isBeside && !isNarrow ? 34 : Space.s4)
            .padding(.vertical, Space.s2)
            .frame(maxWidth: .infinity, minHeight: Size.startButton)
        }
        .buttonStyle(StartStyle())
        .modifier(StartKey(key: startKey))
        .voiceOverFocused(startFocus)
    }
}

/// The dot of a tracker's colour on the check-in's ink.
struct TrackerDot: View {
    @Environment(\.trackerLabel) private var label

    var body: some View {
        Circle().fill(label.palette.dot).frame(width: Size.queueDot, height: Size.queueDot).accessibilityHidden(true)
    }
}

/// "or press Space", for eyes only: the button says it is pressed by one.
private struct PressHint: View {
    let key: String
    @Environment(\.keyboardHintsVisible) private var isVisible

    var body: some View {
        if isVisible {
            HStack(spacing: 6) {
                Text(verbatim: DesignStrings.orPress).type(.caption, weight: .semibold).foregroundStyle(Palette.checkinDim)
                KbdHint(key)
            }
            .accessibilityHidden(true)
        }
    }
}

/// The key itself, a character key, so only while the account's shortcuts are
/// on and there is a keyboard.
private struct StartKey: ViewModifier {
    let key: String?
    @Environment(\.keyboardHintsVisible) private var isOn

    func body(content: Content) -> some View {
        content.keyboardShortcut(isOn && key == DesignStrings.spaceKey ? KeyboardShortcut(.space, modifiers: []) : nil)
    }
}

private struct StartStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.button)
        configuration.label
            .background(Palette.checkinOn, in: shape)
            .contentShape(shape)
            .pressState(configuration.isPressed, in: shape)
            .foregroundStyle(Palette.checkinOnInk)
    }
}

private struct StreakStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .underline(isHovered)
            .contentShape(.rounded(Radius.chip))
            .pressState(configuration.isPressed, in: .rounded(Radius.chip), hover: .own)
            .onHover { isHovered = $0 }
    }
}

extension View {
    /// `accessibilityFocused`, for a caller that keeps where VoiceOver is.
    @ViewBuilder func voiceOverFocused(_ state: AccessibilityFocusState<Bool>.Binding?) -> some View {
        if let state { accessibilityFocused(state) } else { self }
    }

    /// 44 points to touch round a line of 18, which moves nothing beside it.
    fileprivate func streakTarget(undoing: Bool = false) -> some View {
        padding(.vertical, undoing ? -13 : 13).padding(.horizontal, undoing ? -6 : 6)
    }
}

#Preview("CheckinHero") {
    let queue = [
        QueueChip(id: "w", name: "Water", color: .slate), QueueChip(id: "s", name: "Stretch", color: .moss),
        QueueChip(id: "m", name: "Mood", color: .plum), QueueChip(id: "r", name: "Run", color: .brick),
        QueueChip(id: "t", name: "Strength", color: .kraft), QueueChip(id: "g", name: "Garden log", color: .mustard),
    ]
    ScrollView {
        VStack(spacing: Space.s4) {
            CheckinHero(
                name: "Evening check-in", remaining: 6, line: "About 2 minutes", streak: "23-day streak",
                streakTarget: .perform {}, queue: queue, start: .perform {})
            CheckinHero(name: "Evening check-in", state: .upcoming, nextTime: "20:30", start: .perform {})
            CheckinHero(
                name: "Evening check-in", remaining: 6, line: "About 2 minutes. It asks at 20:30, or start now.",
                streak: "23-day streak", queue: queue, start: .perform {}, startKey: "Space", layout: .desktop
            )
            .environment(\.keyboardHintsVisible, true)
        }
        .padding()
    }
    .background(Palette.page)
}

#Preview("CheckinHero, dark, large text") {
    ScrollView {
        CheckinHero(
            name: "Evening check-in", state: .partial, done: 2, total: 3, line: "About 2 minutes", streak: "23-day streak",
            queue: [QueueChip(id: "g", name: "Garden log", color: .mustard)], start: .perform {}
        )
        .padding()
    }
    .background(Palette.page)
    .preferredColorScheme(.dark)
    .dynamicTypeSize(.accessibility3)
}
