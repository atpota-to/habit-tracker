// First run, which the gate draws in place of the places (docs/ios/port/
// 11-screens-home-checkin.md §9; `src/screens/onboarding/FirstRun.jsx`): the
// ideas, how friends see you, then the check-ins, with Skip on every step. A
// new account sees it once; Settings and an empty Trackers list open it again.
//
// `FirstRunViewModel` holds every answer. The steps are views of their own.

import SwiftUI
import TrackerIntelligence
import TrackerKit

struct FirstRunView: View {
    @Environment(\.social) private var social
    @Environment(TrackerStore.self) private var store
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(OnboardingState.self) private var onboarding
    @Environment(AppRouter.self) private var router
    @Environment(IntelligenceService.self) private var intelligence: IntelligenceService?
    @State private var model: FirstRunViewModel?

    var body: some View {
        ZStack {
            Palette.page.ignoresSafeArea()
            if let model { FirstRunScreen(model: model).id(ObjectIdentifier(model)) }
        }
        // Its answers are one account's.
        .onChange(of: store.did, initial: true) {
            model = social.map { FirstRunViewModel($0, device: device, onboarding: onboarding, router: router, intelligence: intelligence) }
        }
    }
}

private struct FirstRunScreen: View {
    let model: FirstRunViewModel
    /// The way the steps are going, and that one was asked for.
    @State private var wentBack = false
    @State private var moves = 0
    @Environment(\.layoutMode) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.healthEngine) private var healthEngine

    var body: some View {
        FocusScreen(
            Self.name, exit: FocusExit("Skip", accessibilityLabel: FirstRunBar.skipLabel) { model.skip() }, title: Self.name,
            step: model.state.count
        ) {
            FirstRunPanel(isShown: layout == .desktop) { page }
        } phoneBar: {
            FirstRunBar(model: model) { go(back: true) }
        }
        .task { await model.keepUp() }
#if DEBUG
        .task { await PreviewFirstRun.answer(model) }
#endif
        // The step going out has been drawn knowing which way it leaves.
        .onChange(of: moves) {
            withAnimation(Motion.step.unless(reduceMotion)) {
                if wentBack { model.state.back() } else { _ = model.state.next() }
            }
        }
        .sheet(isPresented: Binding(get: { model.state.asksToSkip }, set: { if !$0 { model.state.answerSkip() } })) {
            ConfirmSheet(
                title: FirstRunState.skipTitle, message: FirstRunState.skipDetail,
                keep: ConfirmAnswer("Keep going") { model.state.answerSkip() }, confirm: ConfirmAnswer("Skip") { model.skipAnyway() })
        }
        .sheet(item: Bindable(model).healthSheet) { HealthLinkSheet(model: $0) }
    }

    private static let name = "Welcome"

    private var page: some View {
        FirstRunPage(model: model, wentBack: wentBack) { FirstRunFoot(model: model, move: go) }
    }

    private func go(back: Bool) {
        guard !back, model.state.step == .health else { return move(back: back) }
        model.askHealth(healthEngine) { move(back: false) }
    }

    private func move(back: Bool) {
        wentBack = back
        moves += 1
    }
}

// MARK: - The page

/// One step's words and controls, over the foot. On iPad it is no taller than
/// the two of them.
private struct FirstRunPage<Foot: View>: View {
    let model: FirstRunViewModel
    let wentBack: Bool
    @ViewBuilder let foot: Foot
    @AccessibilityFocusState private var isTitleFocused: Bool
    @Environment(\.layoutMode) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let step = model.state.step, isPhone = layout == .phone
        NoTallerThanItsPage(isOn: !isPhone) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        content(step, isPhone: isPhone)
                            .id(step)
                            .transition(reduceMotion ? .identity : .stepSlide(wentBack ? .leading : .trailing))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(
                        isPhone ? EdgeInsets(top: 18, leading: Space.gutter, bottom: Space.s8, trailing: Space.gutter)
                            : EdgeInsets(top: Space.s10, leading: Space.s10, bottom: Space.s8, trailing: Space.s10)
                    )
                    .id(Self.top)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
                .scrollFoot(background: isPhone ? Palette.page : Palette.surface, endPadding: Space.s8, hint: step) { foot }
                .onChange(of: step) {
                    reader.scrollTo(Self.top, anchor: .top)
                    isTitleFocused = true
                }
            }
        }
    }

    private static var top: String { "top" }

    private func content(_ step: FirstRunState.Step, isPhone: Bool) -> some View {
        VStack(alignment: .leading, spacing: isPhone ? 18 : Space.s5) {
            head(step)
            switch step {
            case .ideas: IdeasStepView(model: model, state: Bindable(model).state)
            case .health: HealthStepView(state: Bindable(model).state, device: model.device)
            case .you: ProfileStepView(model: model)
            case .setup: SetupStepView(model: model)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func head(_ step: FirstRunState.Step) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            BalancedLines {
                FirstRunTitle(words: title(step))
                    .heading(1)
                    .pageTitle()
                    .accessibilityFocused($isTitleFocused)
                FirstRunTitle(words: BalancedLines.stacked(title(step))).hidden()
            }
            if let lede = lede(step) {
                Text(verbatim: lede).type(.body, weight: .medium).foregroundStyle(Palette.dim)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, layout == .phone ? Space.gutterTitle - Space.gutter : 0)
    }

    private func title(_ step: FirstRunState.Step) -> String {
        switch step {
        case .ideas: IdeasStepView.title
        case .health: HealthWords.firstRunTitle
        case .you: model.state.youTitle
        case .setup: SetupStepView.title
        }
    }

    private func lede(_ step: FirstRunState.Step) -> String? {
        switch step {
        case .ideas: "Pick a few to start. You can change any of it later."
        case .you: model.state.asksProfile ? ProfileStepView.lede : nil
        case .health: HealthWords.firstRunLede
        case .setup: nil
        }
    }
}

/// A step's question: 32 on a phone, a page's title on iPad.
private struct FirstRunTitle: View {
    let words: String
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 32
    @Environment(\.layoutMode) private var layout

    var body: some View {
        if layout == .phone {
            Text(verbatim: words).type(.title, fitted: size, line: 36)
        } else {
            Text(verbatim: words).type(.titleXL)
        }
    }
}

/// Small words between a step's controls.
struct FirstRunNote: View {
    let words: String
    let inset: CGFloat

    init(_ words: String, inset: CGFloat = 6) {
        self.words = words
        self.inset = inset
    }

    var body: some View {
        Text(verbatim: words).type(.caption).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, inset)
    }
}

/// The iPad's panel on the canvas: as tall as the step and its foot, or as the
/// window, when the step runs on under the foot.
private struct FirstRunPanel<Content: View>: View {
    /// On a phone the page is the page.
    let isShown: Bool
    @ViewBuilder let content: Content

    var body: some View {
        let shape: RoundedRectangle = .rounded(Radius.cardLarge)
        content
            .frame(maxWidth: isShown ? 720 : .infinity)
            .background(isShown ? Palette.surface : .clear)
            .mask { if isShown { shape } else { Rectangle().ignoresSafeArea() } }
            .innerRing(isShown ? Palette.fill2 : .clear, in: shape)
            .padding(isShown ? EdgeInsets(top: Space.s12, leading: Space.s6, bottom: Space.s6, trailing: Space.s6) : EdgeInsets())
            .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// Holds a page and its foot to their own height where the window has more,
/// and to the window's where it has less. A scroll view asked for no height
/// answers with its content's and its insets', so one pass settles it: with
/// the heights measured and handed back, a taller step ran on under the foot
/// for a moment, and the foot could keep the fade of that moment.
nonisolated struct NoTallerThanItsPage: Layout {
    let isOn: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let page = subviews.first else { return .zero }
        let given = page.sizeThatFits(proposal)
        guard isOn, let height = proposal.height else { return given }
        return CGSize(width: given.width, height: min(page.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).height, height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

// MARK: - The foot

/// What is picked and Next; on the last step, the ways to finish. Back is here
/// on iPad.
private struct FirstRunFoot: View {
    let model: FirstRunViewModel
    let move: (_ back: Bool) -> Void
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let state = model.state, isPhone = layout == .phone
        VStack(spacing: Space.s2) {
            if !note(state).isEmpty {
                Text(verbatim: note(state)).type(.caption, weight: .semibold)
                    .foregroundStyle(Palette.dim)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if state.step == .setup { finish(state) } else { next(state) }
        }
        .padding(
            isPhone ? EdgeInsets(top: Space.s3, leading: Space.gutter, bottom: Space.s3, trailing: Space.gutter)
                : EdgeInsets(top: Space.s5, leading: Space.s10, bottom: Space.s6, trailing: Space.s10)
        )
        .frame(maxWidth: .infinity)
        .footHairline()
        .onChange(of: note(state)) { _, words in
            if !words.isEmpty { AccessibilityNotification.Announcement(words).post() }
        }
        .onChange(of: state.pickedWords) { _, words in
            // After the chip has said it is on.
            var words = AttributedString(words)
            words.accessibilitySpeechAnnouncementPriority = .low
            AccessibilityNotification.Announcement(words).post()
        }
    }

    /// Why the last press went nowhere: nothing picked, or a health tracker
    /// nobody has said who can see (D-33).
    private func note(_ state: FirstRunState) -> String {
        switch state.step {
        case .ideas: state.pickNote
        case .setup: state.whoNote
        case .you, .health: ""
        }
    }

    @ViewBuilder private func back(_ state: FirstRunState) -> some View {
        if layout == .desktop, state.canGoBack {
            Button("Back") { move(true) }.buttonStyle(.concept(.outline)).disabled(state.busy != nil)
        }
    }

    private func next(_ state: FirstRunState) -> some View {
        ButtonRow(spacing: layout == .phone ? Space.s2 : 10) {
            // From left to right, though the words are the shortest.
            back(state).accessibilitySortPriority(2)
            Text(verbatim: status(state)).type(.rowSm)
                .contentTransition(.opacity)
                .accessibilitySortPriority(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 6)
            Button { move(false) } label: { Text(verbatim: "Next").padding(.horizontal, 14) }
                .buttonStyle(.concept(.primary, full: typeSize.isAccessibilitySize, busy: model.isAskingHealth))
        }
        .accessibilityElement(children: .contain)
    }

    private func status(_ state: FirstRunState) -> String {
        switch state.step {
        case .ideas: state.pickedWords
        case .health: HealthWords.firstRunStatus(state.filled.count)
        case .you, .setup: ""
        }
    }

    private func finish(_ state: FirstRunState) -> some View {
        ButtonRow(spacing: layout == .phone ? Space.s2 : 10) {
            back(state)
            if let first = model.first {
                // As high as the one beside it: 60, with the room a button keeps
                // over and under its words.
                Button { model.finish() } label: { Text(verbatim: "Not now").frame(minHeight: 60 - 2 * Space.s1) }
                    .buttonStyle(.concept(.secondary, busy: state.busy == .home, busyLabel: Self.busyLabel))
                Button { model.finish(opening: first) } label: { ButtonLabel("First check-in", sub: first.sub) }
                    .buttonStyle(.concept(.primary, full: true, busy: state.busy == .checkin, busyLabel: Self.busyLabel))
            } else {
                Button("Done") { model.finish() }
                    .buttonStyle(.concept(.primary, full: true, busy: state.busy == .home, busyLabel: Self.busyLabel))
            }
        }
    }

    private static let busyLabel = "Setting up"
}
