// Start something together (docs/ios/port/13-screens-social-you.md §8;
// `src/screens/groups/NewChallenge.jsx`; not drawn: New tracker's language, D7
// to D10 and DD4): what it counts, the rules, then who it's for, and once it is
// made what to do with it. On a phone the steps follow one another over a foot;
// on iPad the form stands between its steps and how it will look.
//
// `NewChallengeModel` holds the draft and makes it. The steps are views of
// their own.

import SwiftUI
import TrackerKit

struct NewChallengeFlow: View {
    @Environment(\.social) private var social
    @Environment(AppRouter.self) private var router
    /// Made once: what opened it, a group or the people a profile sent, is
    /// handed over the once.
    @State private var model: NewChallengeModel?

    var body: some View {
        Group { if let model { NewChallengeScreen(model: model) } else { Palette.canvas.ignoresSafeArea() } }
            .onAppear {
                guard model == nil, let social else { return }
                let hint = router.hints.takeNewChallenge()
                model = NewChallengeModel(social, group: hint?.group, invitees: hint?.invitees ?? [])
            }
    }
}

private struct NewChallengeScreen: View {
    /// What the foot or a step's row asks for.
    enum Move {
        case on
        case back(DraftStep?)
    }

    let model: NewChallengeModel
    @State private var question = LeaveQuestion<Void>()
    /// The move asked for, and the way it goes: the step going out has to be
    /// drawn knowing it.
    @State private var move = Move.on
    @State private var wentBack = false
    @State private var moves = 0
    /// The field in the way, and how often it was asked for.
    @State private var asked = NewChallengeAsk()
    @Environment(\.layoutMode) private var layout
    @Environment(\.storeClock) private var clock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppRouter.self) private var router

    var body: some View {
        let state = model.state, total = DraftStep.allCases.count, position = state.position
        FocusScreen(
            NewChallengeState.title, exit: exit, title: NewChallengeState.title, step: state.made == nil ? "\(position) of \(total)" : nil
        ) {
            FormPage { MinuteClock { now in NewChallengePage(model: model, now: now, wentBack: wentBack, asked: asked, go: go) } }
        } progress: {
            if layout == .phone, state.made == nil {
                SegmentedProgress(
                    total: total, current: position, surface: .light, label: "\(NewChallengeState.title) progress",
                    valueText: A11yText.progressValueText(current: position, total: total, noun: "Step"))
            }
        }
        .onChange(of: moves) { withAnimation(Motion.step.unless(reduceMotion)) { make(move) } }
        .onAppear {
            model.start()
#if DEBUG
            PreviewNewChallenge.answer(model, now: clock.now())
#endif
        }
        .onDisappear { model.stop() }
        .asksBeforeLeaving(when: { [model] in model.state.hasDraft }, ask: { [question] in await question.ask() })
        .sheet(isPresented: Binding(get: { question.isUp }, set: { if !$0 { question.settle(false) } })) {
            ConfirmSheet(
                title: state.leaveTitle, message: NewChallengeState.leaveLine,
                keep: ConfirmAnswer(NewChallengeState.leaveKeep) { question.settle(false) },
                confirm: ConfirmAnswer(NewChallengeState.leaveGo) { question.settle(true) }, closeLabel: NewChallengeState.leaveClose)
        }
    }

    /// Cancel, and once it is made Close, on to its page.
    private var exit: FocusExit {
        if let made = model.state.made {
            FocusExit("Close") { router.openChallenge(made.uri) }
        } else {
            FocusExit("Cancel", accessibilityLabel: NewChallengeState.cancelLabel) { router.goBack() }
        }
    }

    private func go(_ next: Move) {
        move = next
        wentBack = switch next {
        case .on: model.goesBack(now: clock.now())
        case .back: true
        }
        moves += 1
    }

    private func make(_ move: Move) {
        switch move {
        case .back(let step): model.back(to: step)
        case .on:
            switch model.submit(now: clock.now()) {
            case .ignored, .next: break
            case .fix(let field): asked = NewChallengeAsk(field: field, times: asked.times + 1, turns: false)
            case .back(_, let field): asked = NewChallengeAsk(field: field, times: asked.times + 1, turns: true)
            case .create: Task { await model.create() }
            }
        }
    }
}

/// The field a press stopped at.
struct NewChallengeAsk: Equatable {
    var field: DraftField?
    var times = 0
    /// It is on a step coming in, so its field has to come first.
    var turns = false
}

// MARK: - The columns

private struct NewChallengePage: View {
    let model: NewChallengeModel
    let now: Date
    let wentBack: Bool
    let asked: NewChallengeAsk
    let go: (NewChallengeScreen.Move) -> Void
    @AccessibilityFocusState private var isTitleFocused: Bool
    @Environment(\.formScroll) private var scroll
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if layout == .phone { phone } else { pad }
        }
        .scrollDismissesKeyboard(.interactively)
        .submitLabel(model.state.step == .who ? .done : .next)
        .onSubmit { go(.on) }
        .onChange(of: page) {
            scroll?.reveal(Self.top, anchor: .top)
            isTitleFocused = true
        }
    }

    private static var top: String { "new-challenge-top" }

    /// The step, or the end screen after them.
    private var page: String { model.state.made == nil ? model.state.step.rawValue : "made" }

    private var phone: some View {
        ScrollView {
            form.padding(EdgeInsets(top: 18, leading: Space.gutter, bottom: Space.s6, trailing: Space.gutter)).id(Self.top)
        }
        .scrollFoot(endPadding: Space.s6, hint: page) {
            NewChallengeFoot(model: model, now: now, go: go)
                .padding(.horizontal, Space.gutter).padding(.vertical, Space.s3)
                .hairline(.top)
        }
    }

    private var pad: some View {
        let isOneColumn = textSize.isAccessibilitySize
        return StickyPage {
            CreateColumns(stacks: isOneColumn) {
                VStack(alignment: .leading, spacing: 0) { if !isOneColumn { StepList(steps: steps) } }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .staysUnderBar(Space.s6, end: Self.padEnd)
                VStack(alignment: .leading, spacing: Space.s3) {
                    form
                    NewChallengeFoot(model: model, now: now, go: go)
                        .padding(.top, Space.s4).padding(.bottom, Space.s6)
                        .modifier(ChallengePadFoot())
                }
                NewChallengePreview(preview: model.preview).staysUnderBar(Space.s6, end: Self.padEnd)
            }
            .padding(.top, Space.s10).padding(.bottom, Self.padEnd)
            .id(Self.top)
        }
    }

    private static let padEnd = Space.s12

    /// Where you are; once it is made they all stay, done, so nothing jumps.
    private var steps: [FlowStep] {
        model.steps.map { row in
            let state: FlowStep.State = switch row.state {
            case .done: .done
            case .current: .current
            case .todo: .todo
            }
            return FlowStep(id: row.id.rawValue, title: row.title, value: row.value, state: state,
                            onSelect: row.opens ? { go(.back(row.id)) } : nil)
        }
    }

    private var form: some View {
        VStack(spacing: 0) {
            FormStack {
                BalancedLines {
                    Text(verbatim: model.state.heading).type(layout == .phone ? .flowTitle : .flowTitlePad).foregroundStyle(Palette.ink)
                        .heading(1)
                        .pageTitle()
                        .accessibilityFocused($isTitleFocused)
                    Text(verbatim: BalancedLines.stacked(model.state.heading))
                        .type(layout == .phone ? .flowTitle : .flowTitlePad).hidden()
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, layout == .phone ? Space.gutterTitle - Space.gutter : 0)
                .padding(.bottom, layout == .phone ? 0 : 2)
                if let end = model.state.end {
                    ChallengeLede(end.line)
                } else {
                    NewChallengeStepView(model: model, now: now, asked: asked)
                }
            }
            .id(page)
            .transition(reduceMotion ? .identity : .stepSlide(wentBack ? .leading : .trailing))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A line under the heading, in the page's own words.
struct ChallengeLede: View {
    private let words: String
    @Environment(\.layoutMode) private var layout

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words).type(.body, weight: .medium).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, layout == .phone ? Space.gutterTitle - Space.gutter : 0)
    }
}

/// How its row will look in Groups and challenges.
private struct NewChallengePreview: View {
    let preview: NewChallengeState.Preview?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: "How it will look").type(.secondary, weight: .heavy).foregroundStyle(Palette.ink).heading(2)
                .padding(EdgeInsets(top: 6, leading: Space.s1, bottom: Space.s1, trailing: Space.s1))
            ConceptCard(pad: .list) {
                if let preview {
                    ConceptList(label: "Preview") {
                        ListRow(title: preview.title, subtitle: preview.rule.isEmpty ? nil : preview.rule) {
                            RowIcon(icon: ConceptIcon(ChallengeRowReading.glyph(preview.value, tracker: preview.counted)),
                                    color: TrackerLabel(rawValue: preview.color))
                        }
                    }
                } else {
                    Text(verbatim: NewChallengeState.previewEmpty).type(.caption, weight: .medium).foregroundStyle(Palette.dim)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, Space.s3)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "How it will look"))
    }
}

// MARK: - The foot

/// What stops it, Back, and the step's one action; once it is made, its invite
/// and its page.
private struct NewChallengeFoot: View {
    let model: NewChallengeModel
    let now: Date
    let go: (NewChallengeScreen.Move) -> Void
    @ChallengePost private var post
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(AppRouter.self) private var router
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        let state = model.state, words = line
        VStack(alignment: layout == .phone ? .center : .leading, spacing: Space.s2) {
            if !words.isEmpty {
                Text(verbatim: words).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                    .multilineTextAlignment(layout == .phone ? .center : .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .saysOnAppear(words)
            }
            // A long name ends in an ellipsis; the largest text takes the
            // lines it needs.
            let isLarge = textSize.isAccessibilitySize
            let row = isLarge ? AnyLayout(ButtonRowLayout(spacing: Space.s2)) : AnyLayout(HStackLayout(spacing: Space.s2))
            row {
                if let end = state.end, let made = state.made {
                    ended(end, made, why: words)
                } else {
                    if state.position > 1 {
                        Button("Back") { go(.back(nil)) }
                            .buttonStyle(.concept(layout == .phone ? .secondary : .outline))
                            .disabled(state.busy)
                            .fixedSize(horizontal: !isLarge, vertical: false)
                    }
                    Button { go(.on) } label: { Text(verbatim: state.buttonLabel).lineLimit(isLarge ? nil : 1) }
                        .buttonStyle(.concept(
                            .primary, full: true, kbd: layout == .phone ? nil : "Return", busy: state.busy, busyLabel: NewChallengeState.busyLabel))
                        .keyboardShortcut(.defaultAction)
                        .accessibilityHint(Text(verbatim: words))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: layout == .phone ? .center : .leading)
    }

    private var line: String {
        guard let end = model.state.end else { return model.footLine(now: now) }
        return end.shares && !sync.online ? NewChallengeState.shareOffline : ""
    }

    @ViewBuilder private func ended(_ end: NewChallengeState.End, _ made: ChallengeRef, why: String) -> some View {
        if end.shares {
            Button(NewChallengeState.openLabel) { router.openChallenge(made.uri) }
                .buttonStyle(.concept(layout == .phone ? .secondary : .outline))
            Button(end.main) {
                let people = model.state.draft.invitees
                if sync.online, let payload = post.payload(made, mentions: people) { router.overlays.openCompose(payload) }
            }
            .buttonStyle(.concept(.primary, full: true, waits: !sync.online))
            .accessibilityHint(Text(verbatim: why))
        } else {
            Button(end.main) { router.openChallenge(made.uri) }.buttonStyle(.concept(.primary, full: true))
        }
    }
}

/// The foot on iPad: over the form while it scrolls under it.
private struct ChallengePadFoot: ViewModifier {
    /// Past the foot of any iPad's safe area.
    private static let under: CGFloat = 40

    @State private var over = false

    func body(content: Content) -> some View {
        ScrollFoot(background: Palette.canvas, over: over) { content }
            // The page would show again between the foot and the window's edge.
            .background { if over { Palette.canvas.padding(.bottom, -Self.under) } }
            .pageFoot()
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.bounds(of: .scrollView(axis: .vertical)).map { $0.maxY < proxy.size.height - 1 } ?? false
            } action: { over = $0 }
            .staysAtFoot()
    }
}
