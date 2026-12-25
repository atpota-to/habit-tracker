// A check-in with no card up: opening, or the words for why there is nothing to
// ask and what can be done (docs/ios/port/11-screens-home-checkin.md §4.2;
// `Checkin.jsx#NotAsking`). It keeps the check-in's dark page throughout.

import SwiftUI
import TrackerKit

struct CheckinNotAskingView: View {
    let session: CheckinSessionViewModel
    /// Where VoiceOver goes when Try again brings a card.
    let isAtQuestion: AccessibilityFocusState<Bool>.Binding
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(ReminderCenter.self) private var reminders
    @Environment(LoadErrorCenter.self) private var loadErrors
    @Environment(\.storeClock) private var clock
    @State private var again: LoadRetry?
    @AccessibilityFocusState private var isAtRetry: Bool

    var body: some View {
        let engine = session.engine
        let words = CheckinNotAsking(
            engine.phase, engine.nothing, online: sync.online, reminds: reminds(engine.checkin), now: clock.now(), flow: session.flow)
        Group {
            if let words {
                FocusColumn {
                    CheckinWordsView(
                        name: session.name, title: words.title, message: words.text, icon: words.alert ? .alert : nil,
                        live: words.isLive, buttons: words.buttons, again: again, retryFocus: $isAtRetry, press: press)
                        .id(words.isLive ? again?.attempt ?? 0 : 0)
                }
            } else {
                CheckinOpening(name: session.name)
            }
        }
        .onAppear { if again == nil { again = LoadRetry(center: loadErrors) { [session] in await session.retry() } } }
        .onChange(of: Card(isShown: words?.saysLoadFailed == true, retrying: store.retrying), initial: true) { _, card in
            again?.cardShown(card.isShown, storeRetrying: card.retrying)
        }
        .onChange(of: engine.phase) { if engine.phase == .lost { Task { isAtRetry = true } } }
        .onDisappear { if session.isAsking, again?.takeFocus() == true { isAtQuestion.wrappedValue = true } }
    }

    private struct Card: Equatable {
        var isShown: Bool
        var retrying: Bool
    }

    private func reminds(_ checkin: CheckinDef?) -> Bool {
        HomeModel.remindsHere(checkin, device: device.settings(for: session.id), live: reminders.isLive)
    }

    private func press(_ press: CheckinNotAsking.Press) {
        switch press {
        case .tryAgain:
            // The one the server turned down opens afresh at once; a load that
            // failed runs again behind a busy button.
            if session.engine.phase == .lost { Task { await session.retry() } } else { again?.press() }
        case .home: router.openHome()
        case .checkins: router.openCheckins()
        case .setup: router.openCheckinSetup(session.id)
        case .start: router.openCheckin(session.id)
        }
    }
}

/// Why there is nothing here, in a check-in's colours or the page's.
struct CheckinWordsView: View {
    /// The screen's name, its heading to VoiceOver.
    let name: String
    let title: String
    let message: String
    var icon: ConceptIcon?
    var live = false
    let buttons: [CheckinNotAsking.Button]
    /// Try again's, which outlives these words: a read that fails again puts up
    /// new ones, and its button has VoiceOver again.
    var again: LoadRetry?
    var retryFocus: AccessibilityFocusState<Bool>.Binding?
    let press: (CheckinNotAsking.Press) -> Void
    @Environment(TrackerStore.self) private var store
    @Environment(\.surfaceTone) private var surface
    @Environment(\.colorScheme) private var colorScheme
    @AccessibilityFocusState private var ownFocus: Bool

    private var isDark: Bool { surface == .checkin }

    var body: some View {
        let isBusy = again?.isBusy(storeRetrying: store.retrying) ?? false, focus = retryFocus ?? $ownFocus
        EmptyState(title: title, message: message, icon: icon, tone: .plain, live: live) {
            ForEach(buttons, id: \.self) { button in
                Button(button.label) { press(button.press) }
                    .buttonStyle(
                        .concept(
                            button.isPrimary ? (isDark ? .onDark : .primary) : .secondary, busy: button.press == .tryAgain && isBusy,
                            busyLabel: "Loading"))
                    .modifier(FocusedIf(isOn: button.press == .tryAgain, focus: focus))
            }
            .environment(\.secondaryFill, isDark ? Palette.checkinChip : Palette.fill)
        }
        .environment(\.colorScheme, isDark ? .dark : colorScheme)
        .padding(.top, Space.s10)
        .accessibilityElement(children: .contain)
        .background(alignment: .top) { ScreenNameHeading(name) }
        .onAppear { if again?.takeFocus() == true { focus.wrappedValue = true } }
    }

    private struct FocusedIf: ViewModifier {
        let isOn: Bool
        let focus: AccessibilityFocusState<Bool>.Binding

        func body(content: Content) -> some View {
            if isOn { content.accessibilityFocused(focus) } else { content }
        }
    }
}

/// The page's heading, for VoiceOver alone, where what it shows is something
/// else.
struct ScreenNameHeading: View {
    private let name: String

    init(_ name: String) { self.name = name }

    var body: some View {
        Color.clear.frame(width: 1, height: 1)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: name))
            .heading(1)
            .accessibilitySortPriority(1)
    }
}

/// Where the card will be, so a slow first load isn't an empty page.
private struct CheckinOpening: View {
    let name: String
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let isPad = layout == .desktop
        LoadingRegion(label: CheckinNotAsking.opening(name)) {
            RoundedRectangle.rounded(Radius.checkinCard).fill(Palette.checkinRaised)
                .frame(maxWidth: isPad ? 640 : .infinity, minHeight: isPad ? 0 : 560, maxHeight: isPad ? 560 : .infinity)
        }
        .background(alignment: .top) { ScreenNameHeading(name) }
        .padding(
            isPad ? EdgeInsets(top: 80, leading: Space.s4, bottom: 56, trailing: Space.s4)
                : EdgeInsets(top: 10, leading: Space.s3, bottom: 28, trailing: Space.s3))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
