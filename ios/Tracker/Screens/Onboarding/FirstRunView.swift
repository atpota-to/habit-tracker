// First run, which the gate draws in place of the places (docs/ios/port/
// 11-screens-home-checkin.md §9; `src/screens/onboarding/FirstRun.jsx`): the
// ideas, how friends see you, then the check-ins, with Skip on every step. A
// new account sees it once; Settings and an empty Trackers list open it again.
//
// `FirstRunViewModel` holds every answer. The steps are views of their own.

import SwiftUI
import TrackerKit

struct FirstRunView: View {
    @Environment(\.social) private var social
    @Environment(TrackerStore.self) private var store
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(OnboardingState.self) private var onboarding
    @Environment(AppRouter.self) private var router
    @State private var model: FirstRunViewModel?

    var body: some View {
        ZStack {
            Palette.page.ignoresSafeArea()
            if let model { FirstRunScreen(model: model).id(ObjectIdentifier(model)) }
        }
        // Its answers are one account's.
        .onChange(of: store.did, initial: true) {
            model = social.map { FirstRunViewModel($0, device: device, onboarding: onboarding, router: router) }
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

    var body: some View {
        Group {
            if layout == .phone {
                page
                    .safeAreaInset(edge: .top, spacing: 0) { FirstRunBar(model: model) { go(back: true) } }
                    .background { Palette.page.ignoresSafeArea() }
                    .foregroundStyle(Palette.ink)
                    .sceneTitle(Self.name)
            } else {
                FocusScreen(
                    Self.name, exit: FocusExit("Skip", accessibilityLabel: Self.skipLabel) { model.skip() }, title: Self.name,
                    step: model.state.count
                ) {
                    FirstRunPanel { page }
                }
            }
        }
        .task { await model.keepUp() }
#if DEBUG
        .task { await PreviewFirstRun.answer(model) }
#endif
        .sheet(isPresented: Binding(get: { model.state.asksToSkip }, set: { if !$0 { model.state.answerSkip() } })) {
            SheetScaffold(title: FirstRunState.skipTitle, description: FirstRunState.skipDetail) {
            } footer: {
                Button("Keep going") { model.state.answerSkip() }.buttonStyle(.concept(.secondary))
                Button("Skip") { model.skipAnyway() }.buttonStyle(.concept(.primary, full: true))
            }
        }
        // The step going out has been drawn knowing which way it leaves.
        .onChange(of: moves) {
            withAnimation(Motion.step.unless(reduceMotion)) {
                if wentBack { model.state.back() } else { _ = model.state.next() }
            }
        }
    }

    private static let name = "Welcome"
    static let skipLabel = "Skip setting up. You can do it later from Settings"

    private var page: some View {
        FirstRunPage(model: model, wentBack: wentBack) { FirstRunFoot(model: model, move: go) }
    }

    private func go(back: Bool) {
        wentBack = back
        moves += 1
    }
}

// MARK: - The page

/// One step's words and controls, over the foot.
private struct FirstRunPage<Foot: View>: View {
    let model: FirstRunViewModel
    let wentBack: Bool
    @ViewBuilder let foot: Foot
    @AccessibilityFocusState private var isTitleFocused: Bool
    @Environment(\.layoutMode) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let step = model.state.step, isPhone = layout == .phone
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

    private static var top: String { "top" }

    private func content(_ step: FirstRunState.Step, isPhone: Bool) -> some View {
        VStack(alignment: .leading, spacing: isPhone ? 18 : Space.s5) {
            head(step)
            switch step {
            case .ideas: IdeasStepView(state: Bindable(model).state)
            // N6.3b's step stands here; nothing maps to it until then.
            case .health: EmptyView()
            case .you: ProfileStepView(model: model)
            case .setup: SetupStepView(model: model)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func head(_ step: FirstRunState.Step) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            FirstRunTitle(words: title(step))
                .heading(1)
                .pageTitle()
                .accessibilityFocused($isTitleFocused)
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
        case .health: ""
        case .you: model.state.youTitle
        case .setup: SetupStepView.title
        }
    }

    private func lede(_ step: FirstRunState.Step) -> String? {
        switch step {
        case .ideas: "Pick a few to start. You can change any of it later."
        case .you: model.state.asksProfile ? ProfileStepView.lede : nil
        case .health, .setup: nil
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
    @ViewBuilder let content: Content
    @State private var height: CGFloat?

    var body: some View {
        let shape: RoundedRectangle = .rounded(Radius.cardLarge)
        content
            .onScrollGeometryChange(for: CGFloat.self) {
                $0.contentSize.height + $0.contentInsets.top + $0.contentInsets.bottom
            } action: { _, whole in
                height = whole
            }
            .frame(maxWidth: 720, maxHeight: height)
            .background(Palette.surface)
            .clipShape(shape)
            .innerRing(Palette.fill2, in: shape)
            .padding(EdgeInsets(top: Space.s12, leading: Space.s6, bottom: Space.s6, trailing: Space.s6))
            .frame(maxHeight: .infinity, alignment: .top)
    }
}

// MARK: - The phone's top row

/// The app's mark, or Back; the sync words, when there are any; then where you
/// are and Skip.
private struct FirstRunBar: View {
    let model: FirstRunViewModel
    let back: () -> Void

    var body: some View {
        let state = model.state
        FirstRunBarLayout {
            ZStack(alignment: .leading) {
                if state.canGoBack {
                    Button(action: back) {
                        HStack(spacing: 2) {
                            ConceptIconView(.chevronLeft, size: 22)
                            Text(verbatim: "Back").type(.row)
                        }
                        .padding(.horizontal, Space.s2)
                    }
                    .buttonStyle(BarButtonStyle())
                    .disabled(state.busy != nil)
                    .transition(.opacity)
                } else {
                    BrandMark().padding(.leading, 14).transition(.opacity)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            // One view wherever it is put: making another would lose what it
            // was about to say of the connection.
            HStack(spacing: 0) { SyncStatusView() }
            HStack(spacing: Space.s1) {
                Text(verbatim: state.count).type(.secondary, weight: .bold)
                    .foregroundStyle(Palette.dim)
                    .contentTransition(.opacity)
                    .lineLimit(1)
                Button("Skip") { model.skip() }
                    .buttonStyle(.concept(.text, size: .sm, busy: state.busy == .skip))
                    .disabled(state.busy != nil && state.busy != .skip)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel(Text(verbatim: FirstRunScreen.skipLabel))
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .padding(EdgeInsets(top: 10, leading: Space.s2, bottom: 0, trailing: Space.s2))
        .background { Palette.page.ignoresSafeArea(edges: .top) }
    }
}

/// Its start, its sync words and its end in one row, the words before the end.
/// When they don't fit there whole they take a line of their own under it, at
/// the title's edge.
private nonisolated struct FirstRunBarLayout: Layout {
    private static let gap: CGFloat = 8
    private static let lineGap: CGFloat = 4
    private static let lineInset: CGFloat = 14

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.map { $0.isFinite ? $0 : natural(subviews) } ?? natural(subviews)
        return CGSize(width: width, height: frames(in: width, subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(in: bounds.width, subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func natural(_ subviews: Subviews) -> CGFloat {
        subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(0, +) + 2 * Self.gap
    }

    private func frames(in width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        guard subviews.count == 3 else { return [] }
        let start = subviews[0].sizeThatFits(.unspecified), sync = subviews[1].sizeThatFits(.unspecified)
        let end = subviews[2].sizeThatFits(.unspecified)
        let fits = sync.width == 0 || start.width + sync.width + end.width + 2 * Self.gap <= width
        let row = max(Size.target, start.height, end.height, fits ? sync.height : 0)
        func inRow(_ size: CGSize, x: CGFloat) -> CGRect {
            CGRect(x: x, y: (row - size.height) / 2, width: size.width, height: size.height)
        }
        let line = CGSize(width: min(sync.width, width - 2 * Self.lineInset), height: sync.height)
        return [
            inRow(start, x: 0),
            fits ? inRow(sync, x: width - end.width - Self.gap - sync.width)
                : CGRect(origin: CGPoint(x: Self.lineInset, y: row + Self.lineGap), size: line),
            inRow(end, x: width - end.width),
        ]
    }
}

// MARK: - The foot

/// What is picked and Next; on the last step, the ways to finish. Back is here
/// on iPad.
private struct FirstRunFoot: View {
    let model: FirstRunViewModel
    let move: (_ back: Bool) -> Void
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let state = model.state, isPhone = layout == .phone
        VStack(spacing: Space.s2) {
            if state.step == .ideas, !state.pickNote.isEmpty {
                Text(verbatim: state.pickNote).type(.caption, weight: .semibold)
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
        .hairline(.top)
        .onChange(of: state.pickNote) { _, words in
            if !words.isEmpty { AccessibilityNotification.Announcement(words).post() }
        }
        .onChange(of: state.pickedWords) { _, words in
            // After the chip has said it is on.
            var words = AttributedString(words)
            words.accessibilitySpeechAnnouncementPriority = .low
            AccessibilityNotification.Announcement(words).post()
        }
    }

    @ViewBuilder private func back(_ state: FirstRunState) -> some View {
        if layout == .desktop, state.canGoBack {
            Button("Back") { move(true) }.buttonStyle(.concept(.outline)).disabled(state.busy != nil)
        }
    }

    private func next(_ state: FirstRunState) -> some View {
        HStack(spacing: layout == .phone ? Space.s2 : 10) {
            back(state)
            Text(verbatim: state.step == .ideas ? state.pickedWords : "").type(.rowSm)
                .contentTransition(.opacity)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 6)
            Button { move(false) } label: { Text(verbatim: "Next").padding(.horizontal, 14) }
                .buttonStyle(.concept(.primary))
        }
    }

    private func finish(_ state: FirstRunState) -> some View {
        ButtonRow(spacing: layout == .phone ? Space.s2 : 10) {
            back(state)
            if let first = model.first {
                Button { model.finish() } label: { Text(verbatim: "Not now").frame(minHeight: 60) }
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
