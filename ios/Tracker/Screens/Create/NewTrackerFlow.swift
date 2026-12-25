// New tracker (docs/ios/port/12-screens-trackers.md §11; D7 to D10, DD4;
// `src/screens/create/NewTracker.jsx`): what kind, its details, a goal, when
// and who sees it, a step at a time or all on one page. On a phone the steps
// follow one another over a foot; on iPad the form stands between its steps and
// how the tracker will look.
//
// `NewTrackerViewModel` holds the draft and makes the tracker. The steps are
// views of their own.

import SwiftUI
import TrackerIntelligence
import TrackerKit

struct NewTrackerFlow: View {
    /// The step showing: a change is `AppRouter.openCreate(step:)`, and the
    /// view stays the same one.
    let step: NewTrackerStep
    let kind: KindID?
    let startIn: TrackerDestination?
    @Environment(TrackerStore.self) private var store
    @Environment(SpaceStore.self) private var spaces
    @Environment(SyncStatus.self) private var sync
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppRouter.self) private var router
    @Environment(\.storeClock) private var clock
    @Environment(\.layoutMode) private var layout
    @Environment(\.healthEngine) private var engine
    @Environment(IntelligenceService.self) private var intelligence: IntelligenceService?
    @State private var model: NewTrackerViewModel?

    var body: some View {
        ZStack {
            (layout == .phone ? Palette.page : Palette.canvas).ignoresSafeArea()
            if let model { NewTrackerScreen(model: model) }
        }
        .onAppear {
            guard model == nil else { return }
            let tools = TrackerSettingsTools(store: store, spaces: spaces, sync: sync, toasts: toasts, router: router, clock: clock)
            let made = NewTrackerViewModel(step: step, kind: kind, startIn: startIn, tools: tools, engine: engine, intelligence: intelligence)
#if DEBUG
            PreviewNewTracker.answer(made, opening: step)
#endif
            model = made
            follow(made.state.step)
        }
        // A link to another step while it is up; one its draft isn't ready for
        // goes to the first it still needs.
        .onChange(of: step) {
            guard let model, model.state.step != step else { return }
            model.make(.open(step))
            follow(model.state.step)
        }
        .onChange(of: model?.state.step) { _, now in if let now { follow(now) } }
    }

    /// The router's address is the step's.
    private func follow(_ now: NewTrackerStep) {
        if now != step { router.openCreate(step: now, kind: kind, startIn: startIn) }
    }
}

// MARK: - The page

private struct NewTrackerScreen: View {
    let model: NewTrackerViewModel
    @State private var question = LeaveQuestion<Void>()
    /// The move asked for, and the way it goes: the step going out has to be
    /// drawn knowing it.
    @State private var move: NewTrackerViewModel.Move?
    @State private var wentBack = false
    @State private var moves = 0
    @Environment(AppRouter.self) private var router
    @Environment(\.layoutMode) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let state = model.state, isPhone = layout == .phone
        FocusScreen(
            Self.name, exit: FocusExit("Cancel", accessibilityLabel: CreateTrackerState.cancel) { router.goBack() }, title: Self.name,
            step: state.progress
        ) {
            FormPage { NewTrackerPage(model: model, wentBack: wentBack, go: go) }
        } progress: {
            if isPhone, let index = state.index {
                SegmentedProgress(
                    total: FormStep.allCases.count, current: index + 1, surface: .light, label: CreateTrackerState.progressName,
                    valueText: A11yText.progressValueText(current: index + 1, total: FormStep.allCases.count, noun: "Step"))
            }
        }
        .onChange(of: moves) {
            guard let move else { return }
            withAnimation(Motion.step.unless(reduceMotion)) { model.make(move) }
        }
#if DEBUG
        .task { await PreviewNewTracker.leave(router) }
#endif
        .asksBeforeLeaving(when: { [model] in model.state.asksToLeave }, ask: { [question] in await question.ask() })
        .sheet(isPresented: Binding(get: { question.isUp }, set: { if !$0 { question.settle(false) } })) {
            let words = state.leaving
            ConfirmSheet(
                title: words.title, message: words.detail, keep: ConfirmAnswer(words.keep) { question.settle(false) },
                confirm: ConfirmAnswer(words.go) {
                    model.leave()
                    question.settle(true)
                },
                closeLabel: "Keep setting it up")
        }
    }

    private static let name = "New tracker"

    /// Next, unless something stops it; Create on the last step; or straight to
    /// a step.
    private func go(_ next: NewTrackerViewModel.Move) {
        if case .next = next, !model.canMoveOn { return model.press() }
        (move, wentBack) = (next, model.goesBack(next))
        moves += 1
    }
}

// MARK: - The columns

/// One step's form and its foot; on iPad, between the steps and the preview.
private struct NewTrackerPage: View {
    let model: NewTrackerViewModel
    let wentBack: Bool
    let go: (NewTrackerViewModel.Move) -> Void
    @AccessibilityFocusState private var isTitleFocused: Bool
    @Environment(\.formScroll) private var scroll
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let step = model.state.step
        Group {
            if layout == .phone { phone(step) } else { pad(step) }
        }
        .scrollDismissesKeyboard(.interactively)
        // Return in a field is Next, or Create.
        .submitLabel(model.state.isLast ? .done : .next)
        .onSubmit { go(.next) }
        .onDisappear { model.shaper?.stop() }
        .onChange(of: step) {
            scroll?.reveal(Self.top, anchor: .top)
            isTitleFocused = true
        }
    }

    private static var top: String { "new-tracker-top" }

    private func phone(_ step: NewTrackerStep) -> some View {
        ScrollView {
            form(step)
                .padding(EdgeInsets(top: 18, leading: Space.gutter, bottom: Space.s6, trailing: Space.gutter))
                .id(Self.top)
        }
        .scrollFoot(endPadding: Space.s6, hint: step) {
            NewTrackerFoot(model: model, go: go)
                .padding(.horizontal, Space.gutter).padding(.vertical, Space.s3)
                .hairline(.top)
        }
    }

    private func pad(_ step: NewTrackerStep) -> some View {
        let isOneColumn = textSize.isAccessibilitySize
        return StickyPage {
            CreateColumns(stacks: isOneColumn) {
                VStack(alignment: .leading, spacing: Space.s4) {
                    if !isOneColumn {
                        if !model.state.isOnePage { StepList(steps: steps) }
                        onePageLink
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .staysUnderBar(Space.s6, end: Self.padEnd)
                VStack(alignment: .leading, spacing: Space.s3) {
                    form(step)
                    NewTrackerFoot(model: model, go: go)
                        .padding(.top, Space.s4).padding(.bottom, Space.s6)
                        .modifier(PadFoot())
                }
                NewTrackerPreview(model: model).staysUnderBar(Space.s6, end: Self.padEnd)
            }
            .padding(.top, Space.s10).padding(.bottom, Self.padEnd)
            .id(Self.top)
        }
    }

    private static let padEnd = Space.s12

    private var steps: [FlowStep] {
        model.rows(model.standing).map { row in
            let state: FlowStep.State = switch row.state {
            case .done: .done
            case .current: .current
            case .todo: .todo
            }
            let target = NewTrackerStep(rawValue: row.id.rawValue) ?? .kind
            return FlowStep(id: row.id.rawValue, title: row.title, value: row.value.flatMap { $0.isEmpty ? nil : $0 }, state: state,
                            onSelect: row.state == .done ? { go(.open(target)) } : nil)
        }
    }

    private var onePageLink: some View {
        Button(model.state.onePageSwitch) { go(.open(model.state.isOnePage ? .kind : .all)) }
            .buttonStyle(.concept(.text, size: .sm))
    }

    private func form(_ step: NewTrackerStep) -> some View {
        VStack(spacing: 0) {
            FormStack {
                VStack(alignment: .leading, spacing: Space.s1) {
                    BalancedLines {
                        Text(verbatim: model.state.title).type(layout == .phone ? .flowTitle : .flowTitlePad).foregroundStyle(Palette.ink)
                            .heading(1)
                            .pageTitle()
                            .accessibilityFocused($isTitleFocused)
                    }
                    if step == .goal {
                        Text(verbatim: CreateTrackerState.goalLede).type(.body, weight: .medium).foregroundStyle(Palette.dim)
                    }
                    if step == .details, model.isShaped, let device = model.shaper?.device { SuggestedNote(device: device) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, layout == .phone ? Space.gutterTitle - Space.gutter : 0)
                .padding(.bottom, layout == .phone ? 0 : 2)
                NewTrackerStepView(model: model, step: step) { go($0) }
                    .sheet(item: Binding { model.linking } set: { model.linking = $0 }) { HealthLinkSheet(model: $0) }
                if layout == .phone || textSize.isAccessibilitySize { onePageLink }
            }
            .id(step)
            .transition(reduceMotion ? .identity : .stepSlide(wentBack ? .leading : .trailing))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// How the draft will look, from the draft and a connection's figures.
private struct NewTrackerPreview: View {
    let model: NewTrackerViewModel

    var body: some View {
        let at = model.standing
        TrackerPreview(
            draft: model.draft, offProfile: model.state.audience(at) == .unlisted, isAsked: model.state.checkinsBlocked(at) == nil,
            auto: model.autoTile)
    }
}

// MARK: - The foot

/// Why it was stopped, Back, and the step's one action.
private struct NewTrackerFoot: View {
    let model: NewTrackerViewModel
    let go: (NewTrackerViewModel.Move) -> Void
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let reason = model.reason
        VStack(alignment: layout == .phone ? .center : .leading, spacing: Space.s2) {
            if !reason.isEmpty {
                Text(verbatim: reason).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                    .multilineTextAlignment(layout == .phone ? .center : .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            buttons(reason)
        }
        .frame(maxWidth: .infinity, alignment: layout == .phone ? .center : .leading)
        .onChange(of: model.stop) { if !model.reason.isEmpty { AccessibilityNotification.Announcement(model.reason).post() } }
    }

    private func buttons(_ reason: String) -> some View {
        let state = model.state, isLarge = textSize.isAccessibilitySize
        // A long name ends in an ellipsis; the largest text takes the lines it
        // needs.
        let row = isLarge ? AnyLayout(ButtonRowLayout(spacing: Space.s2)) : AnyLayout(HStackLayout(spacing: layout == .phone ? Space.s2 : 10))
        return row {
            if let index = state.index, index > 0 {
                Button("Back") { go(.back) }
                    .buttonStyle(.concept(layout == .phone ? .secondary : .outline))
                    .disabled(state.isCreating)
                    .fixedSize(horizontal: !isLarge, vertical: false)
            }
            Button { go(.next) } label: { Text(verbatim: state.primary).lineLimit(isLarge ? nil : 1) }
                .buttonStyle(.concept(
                    .primary, full: true, kbd: layout == .phone ? nil : "Enter", busy: state.isCreating, busyLabel: CreateTrackerState.creating))
                .keyboardShortcut(.defaultAction)
                .accessibilityHint(Text(verbatim: reason))
        }
    }
}

/// The iPad's foot: under the form, and at the window's own foot while the form
/// runs on under it.
struct PadFoot: ViewModifier {
    /// A chosen swatch's ring stands out to the form's side.
    private static let side: CGFloat = 6
    /// Past the foot of any iPad's safe area.
    private static let under: CGFloat = 40

    @State private var over = false

    func body(content: Content) -> some View {
        ScrollFoot(background: Palette.canvas, over: over) { content.padding(.horizontal, Self.side) }
            // The page would show again between the foot and the window's edge.
            .background { if over { Palette.canvas.padding(.bottom, -Self.under) } }
            .padding(.horizontal, -Self.side)
            .pageFoot()
            .staysAtFoot()
            // Outside the shift, which what is inside it is measured with: where
            // the foot would be, against the end of the window.
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.bounds(of: .scrollView(axis: .vertical)).map { $0.maxY < proxy.size.height - 1 } ?? false
            } action: { over = $0 }
    }
}
