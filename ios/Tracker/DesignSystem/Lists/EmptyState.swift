// Nothing here yet, or it didn't load (docs/ios/port/10-design-system.md §9.6;
// the web's `Empty.jsx`). The title says what is missing, one line what to do,
// and there is at most one action. An error is ink with the alert icon, never
// red.

import SwiftUI
import TrackerKit

nonisolated enum EmptyStateTone: Sendable, CaseIterable {
    /// On a sunken card.
    case card
    /// On the page.
    case plain
}

struct EmptyState<Actions: View>: View {
    private let title: String
    private let message: String?
    private let icon: ConceptIcon?
    private let tone: EmptyStateTone
    private let headingLevel: Int
    private let live: Bool
    private let actions: Actions
    @ScaledMetric(relativeTo: .subheadline) private var measure: CGFloat = 281

    /// - Parameter live: It took the place of what was there (a search that
    ///   found nothing), so VoiceOver says it.
    init(
        title: String, message: String? = nil, icon: ConceptIcon? = nil, tone: EmptyStateTone = .card,
        headingLevel: Int = 2, live: Bool = false, @ViewBuilder actions: () -> Actions = { EmptyView() }
    ) {
        self.title = title
        self.message = message
        self.icon = icon
        self.tone = tone
        self.headingLevel = headingLevel
        self.live = live
        self.actions = actions()
    }

    var body: some View {
        VStack(spacing: 6) {
            if let icon {
                ConceptIconView(icon, size: 22, scales: false)
                    .foregroundStyle(Palette.ink3)
                    .frame(width: 48, height: 48)
                    .background(tone == .card ? Palette.fill3 : Palette.fill, in: .circle)
                    .padding(.bottom, Space.s2)
            }
            Text(verbatim: title).type(.section).foregroundStyle(Palette.ink).heading(headingLevel)
            if let message {
                // 34 of the font’s own zeros, the web’s `34ch`: a line you read without turning back.
                Text(verbatim: message).type(.secondary, weight: .medium).foregroundStyle(Palette.dim)
                    .frame(maxWidth: measure)
            }
            // None may be offered just now (Try again, offline): no gap either.
            Group(subviews: actions) { actions in
                if !actions.isEmpty {
                    FlowLayout(lines: .center) { actions }
                        .padding(.top, Space.s3)
                        .environment(\.secondaryFill, tone == .card ? Palette.fill3 : Palette.fill)
                }
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, tone == .card ? Space.s8 : Space.s10)
        .padding(.horizontal, tone == .card ? Space.s6 : Space.s4)
        .frame(maxWidth: .infinity)
        .background(tone == .card ? Palette.sunken : .clear, in: .rounded(Radius.card))
        .saysOnAppear(live ? A11yText.emptyAnnouncement(title: title, message: message) : nil)
    }
}

extension View {
    /// Has VoiceOver say `words` once, a moment after this appears, and again
    /// when they change: something took another thing's place without a touch on
    /// it. `nil` says nothing.
    func saysOnAppear(_ words: String?) -> some View {
        task(id: words) {
            // Said at once, it would be cut off by the screen's own change.
            guard let words, (try? await Task.sleep(for: .milliseconds(100))) != nil else { return }
            AccessibilityNotification.Announcement(words).post()
        }
    }
}

#Preview("EmptyState") {
    VStack(spacing: Space.s6) {
        EmptyState(
            title: "No trackers yet", message: "Add something you want to keep an eye on.", icon: .plus
        ) {
            Button("New tracker") {}.buttonStyle(.concept(.primary, size: .sm))
            Button("See ideas") {}.buttonStyle(.concept(.secondary, size: .sm))
        }
        EmptyState(title: "Nothing called “guitarr”", message: "Check the spelling.", icon: .search, tone: .plain)
    }
    .padding(Space.gutter)
    .background(Palette.page)
}

#Preview("EmptyState, dark, large text") {
    EmptyState(title: "This didn’t load", message: "You may be offline.", icon: .alert) {
        Button("Try again") {}.buttonStyle(.concept(.secondary, size: .sm))
    }
    .padding(Space.gutter)
    .background(Palette.page)
    .dynamicTypeSize(.accessibility1)
    .preferredColorScheme(.dark)
}
