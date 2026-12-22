// A check-in: one question at a time, each answer written as it is given
// (docs/ios/port/11-screens-home-checkin.md §4; `src/screens/checkin/
// Checkin.jsx`; D2, DD2). `CheckinSessionViewModel` holds it; this lays out the
// bar, the undo strip, the card and what stands beside it on iPad.

import SwiftUI
import TrackerKit

struct CheckinFlowView: View {
    let id: String
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(CelebrationCenter.self) private var celebrations
    @Environment(HealthDeviceStore.self) private var health: HealthDeviceStore?
    @Environment(\.scenePhase) private var scenePhase
    @State private var session: CheckinSessionViewModel?
    /// Where it was opened from.
    @State private var start = CheckinStart()
    /// A goal reached or a level up waits for the summary: here its toast would
    /// stand on the card's foot.
    @State private var release: (() -> Void)?

    var body: some View {
        Group {
            if let session {
                CheckinScreen(session: session, leave: leave)
                    .task { await session.keepUp() }
                    .task { await session.wait() }
                    .task { await everyMinute(session) }
                    .onChange(of: scenePhase) { if scenePhase == .active { session.update() } }
            } else {
                Palette.checkinPage.ignoresSafeArea()
            }
        }
        .onAppear(perform: open)
        .onDisappear {
            release?()
            release = nil
        }
    }

    private func open() {
        if release == nil { release = celebrations.hold() }
        guard session == nil else { return }
        start = router.hints.takeCheckinStart(id) ?? CheckinStart()
        let router = router, id = id, card = start.fromSummary ? start.card : nil
        let session = CheckinSessionViewModel(id, start: start, store: store, health: health) { rkey, last in
            // The summary has the last answer's undo, and the card it reopened.
            router.openCheckinDone(id, rkey: rkey, last: rkey == nil ? nil : last, card: rkey == nil ? nil : card)
        }
        session.update()
        self.session = session
    }

    /// Nothing is written: the check-in carries on from here another time.
    private func leave() {
        if start.fromSummary {
            router.openCheckinDone(id, rkey: start.rkey, card: start.card)
        } else {
            router.goBack()
        }
    }

    private func everyMinute(_ session: CheckinSessionViewModel) async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(60))
            session.update()
        }
    }
}

private struct CheckinScreen: View {
    let session: CheckinSessionViewModel
    let leave: () -> Void
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(\.layoutMode) private var layout
    @AccessibilityFocusState private var isAtQuestion: Bool

    private var exit: FocusExit {
        FocusExit("Leave", accessibilityLabel: "Leave the check-in. Answers so far are saved", run: leave)
    }

    var body: some View {
        @Bindable var session = session
        // One screen for every phase, so only what is in it changes when the
        // occurrence opens.
        FocusScreen(
            session.name, surface: .checkin, exit: exit, step: step, context: isAsking ? session.name : nil
        ) {
            if isAsking, let current = session.engine.current {
                CheckinCards(session: session, current: current, isAtQuestion: $isAtQuestion)
            } else {
                CheckinNotAskingView(session: session, isAtQuestion: $isAtQuestion)
            }
        } progress: {
            if isAsking, let progress {
                SegmentedProgress(total: progress.total, current: progress.current, states: segments, color: color)
            } else {
                Text(verbatim: session.name).type(.buttonSm).lineLimit(1)
            }
        }
        .sheet(item: $session.noteItem) { item in
            NoteSheet(session: session, item: item)
        }
        .onChange(of: session.engine.current?.uri) { old, new in
            // A new card's question is where VoiceOver starts; the first card
            // leaves it where the screen's opening put it.
            guard old != nil, new != nil else { return }
            Task { isAtQuestion = true }
        }
    }

    private var isAsking: Bool { session.isAsking }
    private var progress: CheckinFlowEngine.Progress? { session.engine.progress }
    private var step: String? { isAsking ? progress.map { "\($0.current) of \($0.total)" } : nil }
    private var color: TrackerLabel? { session.engine.current.map { TrackerLabels.colorIdOf($0.tracker) } }
    private var segments: [SegmentState]? {
        progress.map { p in p.done.enumerated().map { i, done in i == p.current - 1 ? .current : done ? .done : .todo } }
    }
}

// MARK: - The cards

private struct CheckinCards: View {
    let session: CheckinSessionViewModel
    let current: SequenceItem
    let isAtQuestion: AccessibilityFocusState<Bool>.Binding
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(\.layoutMode) private var layout
    @Environment(\.keyboardHintsVisible) private var hintsVisible
    @Environment(\.storeClock) private var clock
    /// The page's, whether or not the keyboard is over it.
    @State private var size = CGSize.zero
    /// What the keyboard leaves of it.
    @State private var clearHeight: CGFloat = 0
    @State private var inputHeight: CGFloat = 0

    private var isPad: Bool { layout == .desktop }
    private var engine: CheckinFlowEngine { session.engine }
    private var keysOn: Bool { device.keyboardShortcuts }

    var body: some View {
        let ask = CheckinCardAsk(session, current, desktop: isPad)
        ScrollViewReader { scroll in
            ScrollView {
                Group {
                    if isPad { pad(ask) } else { phone(ask) }
                }
                // A scroll view is as wide as what is in it, and its width says
                // whether the side columns fit.
                .frame(maxWidth: .infinity, minHeight: size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            // A field being typed in stands clear of the keyboard.
            .contentMargins(.bottom, isTyping ? Space.s3 : 0, for: .scrollContent)
            .background {
                // The card keeps its height while the keyboard is up.
                Color.clear.ignoresSafeArea(.keyboard).onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                Color.clear.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { clearHeight = $0 }
            }
            .task(id: isTyping) { await showInput(scroll) }
        }
        .shortcuts(keys(ask), isEnabled: session.noteItem == nil)
    }

    // MARK: The keyboard

    private var isTyping: Bool { clearHeight > 0 && size.height - clearHeight > 80 }

    /// A number pad has no Return, so what logs the answer comes up over the
    /// keyboard with the field. A form's rows are too tall for that: there the
    /// system shows the field.
    private func showInput(_ scroll: ScrollViewProxy) async {
        guard isTyping, inputHeight > 0, inputHeight + Space.s3 <= clearHeight else { return }
        // The system scrolls to the field as the keyboard comes; this is after.
        try? await Task.sleep(for: .milliseconds(120))
        guard !Task.isCancelled else { return }
        withAnimation(Motion.quick) { scroll.scrollTo(CardPart.input, anchor: .bottom) }
    }

    private enum CardPart { case input }

    // MARK: iPhone

    private func phone(_ ask: CheckinCardAsk) -> some View {
        VStack(spacing: 0) {
            strip.padding(.bottom, engine.strip == nil ? 0 : 10)
            card(ask).frame(minHeight: 560, maxHeight: .infinity)
            if let words = ask.face.footHint {
                Text(verbatim: words).type(.caption, weight: .semibold).foregroundStyle(Palette.checkinDim)
                    .multilineTextAlignment(.center)
                    .padding(.top, 10)
                    // An amount's number says it as its hint.
                    .accessibilityHidden(ask.face.kind == .amount)
            }
        }
        .padding(.top, 10)
        .padding([.horizontal, .bottom], Space.s3)
    }

    // MARK: iPad

    private func pad(_ ask: CheckinCardAsk) -> some View {
        let gutter = min(40, max(Space.s4, size.width * 0.04))
        let hasSides = size.width - 2 * gutter >= 520 + 2 * (Size.focusColW + Space.s8)
        return VStack(spacing: Space.s4) {
            strip
            Spacer(minLength: 0)
            HStack(alignment: .top, spacing: Space.s8) {
                if hasSides { queue.frame(width: Size.focusColW).padding(.top, Space.s2) }
                card(ask).frame(maxWidth: 640)
                if hasSides {
                    CheckinContextColumn(ask: ask).frame(width: Size.focusColW, alignment: .top).padding(.top, Space.s2)
                }
            }
            Spacer(minLength: 0)
            if keysOn, hintsVisible {
                Text(verbatim: CheckinFlow.keysLine(
                    rating: ask.face.kind == .rating ? CheckinFlow.ratingOptions(ask.tracker).count : 0, note: ask.face.takesNote,
                    reviewing: ask.reviewing))
                    .type(.caption, weight: .semibold).foregroundStyle(Palette.checkinFaint)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Space.s5)
        .padding(.horizontal, gutter)
    }

    private var queue: some View {
        CheckinQueue(title: session.queueTitle(now: clock.now()), items: session.queue.map { row in
            let isDone = row.state == .done
            return CheckinQueue.Row(
                id: row.id, name: row.name, color: row.color, state: isDone ? .done : row.state == .now ? .current : .todo,
                reading: row.reading, onSelect: isDone ? { session.send(.show(row.id)) } : nil)
        })
    }

    // MARK: Both

    private var strip: some View {
        let strip = engine.strip
        return UndoStrip(
            text: strip?.text, name: strip?.name, onUndo: strip?.undoable == true ? { session.send(.undo) } : nil,
            onNote: strip?.noteItem.map { item in { session.noteItem = item } })
    }

    /// A rating has the week over its answers on iPhone; on iPad it is in the
    /// column beside the card.
    @ViewBuilder private func card(_ ask: CheckinCardAsk) -> some View {
        if !isPad, ask.face.kind == .rating {
            card(ask) { RatingWeekChart(ask: ask, tone: .solid) }
        } else {
            card(ask) { EmptyView() }
        }
    }

    private func card(_ ask: CheckinCardAsk, @ViewBuilder context: () -> some View) -> some View {
        let face = ask.face, kind = face.kind, item = ask.item
        return CheckinCard(
            color: TrackerLabels.colorIdOf(ask.tracker), icon: ConceptIcon(TrackerGlyph.name(for: ask.tracker, kind: kind.rawValue)),
            name: face.name, offProfile: face.offProfile, meta: face.meta, question: face.question,
            position: engine.progress?.words, hint: face.hint, onBack: { session.send(.back) },
            backDisabled: !engine.canBack, onNote: face.showsNote ? { session.noteItem = item } : nil, noteLabel: face.noteLabel,
            no: face.noLabel.map { ($0, { session.send(.skip(item)) }) }, onLater: { session.later(item) }, laterLabel: face.laterLabel,
            keys: isPad && keysOn && !face.reviewing, peekColor: isPad ? nil : engine.nextAsk.map { TrackerLabels.colorIdOf($0.tracker) },
            enter: engine.enter.map { $0 == .back ? .back : .forward }, questionFocus: isAtQuestion,
            context: context
        ) { _ in
            CheckinCardInput(ask: ask)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { inputHeight = $0 }
                .background { Color.clear.id(CardPart.input) }
        }
        .id("\(item.uri):\(item.status)")
    }

    private func keys(_ ask: CheckinCardAsk) -> [Shortcut] {
        let face = ask.face, item = ask.item
        let answers = face.kind == .rating ? CheckinFlow.ratingOptions(ask.tracker).filter { (1 ... 9).contains($0.value) } : []
        return answers.map { option in
            Shortcut(String(option.value), option.label) { session.answer(item, .number(Double(option.value))) }
        } + [
            Shortcut("ArrowLeft", DesignStrings.back) {
                guard engine.canBack else { return .ignored }
                session.send(.back)
                return .handled
            },
            Shortcut("n", face.noteLabel) {
                guard face.takesNote else { return .ignored }
                session.noteItem = item
                return .handled
            },
            Shortcut("l", face.laterLabel) { session.later(item) },
        ]
    }
}
