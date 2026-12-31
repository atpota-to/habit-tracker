// A check-in's summary: what was answered, and what it came to (docs/ios/port/
// 11-screens-home-checkin.md §5; `src/screens/checkin/CheckinDone.jsx`; D3).
// TrackerKit's `CheckinSummary` has the words and the rows; a row opens its
// card again.

import SwiftUI
import TrackerKit

struct CheckinSummaryView: View {
    let id: String
    /// The occurrence; nil is the last one answered.
    let rkey: String?
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(AuthSession.self) private var auth
    @Environment(HealthDeviceStore.self) private var health: HealthDeviceStore?
    @Environment(LevelingModel.self) private var leveling
    @Environment(\.layoutMode) private var layout
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.pageColorScheme) private var pageColorScheme
    /// What Undo here takes back, and the card it came back from: handed over
    /// once, with the route.
    @State private var last: CarriedUndo?
    @State private var reopened: String?
    @State private var hasOpened = false
    @AccessibilityFocusState private var row: String?
    @AccessibilityFocusState private var isAtTitle: Bool

    var body: some View {
        let name = CheckinFlow.screenName(store.checkin(byId: id))
        MinuteClock { now in
            let read = store.checkinSummary(
                for: id, rkey: rkey, now: now, desktop: layout == .desktop, health: health?.state.trackers ?? [:])
            switch read.state {
            case .loading: page { SummaryOpening(name: name) }
            case .words(let words): page { SummaryWords(id: id, name: name, words: words) { isAtTitle = true } }
            case .ready: if let summary = read.summary { drawn(summary, now: now) }
            }
        }
        .foregroundStyle(Palette.ink)
        .surfaceTone(.page)
        .background { Palette.page.ignoresSafeArea() }
        .sceneTitle("\(name) summary")
        .interactiveDismissDisabled(true)
        // The cards asked the cover they share for the dark, and it keeps it
        // until it is asked for something else.
        .environment(\.colorScheme, pageColorScheme)
        .preferredColorScheme(pageColorScheme)
        .onAppear(perform: open)
    }

    private func open() {
        guard !hasOpened else { return }
        hasOpened = true
        last = router.hints.takeCarriedUndo(id)
        reopened = router.hints.takeSummaryCard(id)
        guard let reopened else { return }
        // The row that was reopened, once it is drawn.
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            row = reopened
        }
    }

    // MARK: The page

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                SyncStatusView().padding(.top, Space.s3)
                VStack(alignment: .leading, spacing: 0) { content() }
                    .frame(maxWidth: Self.width - 2 * Space.gutter, alignment: .leading)
                    .padding(.horizontal, Space.gutter)
                    .padding(.top, layout == .desktop ? Space.s10 : 0)
                    .padding(.bottom, Space.s6)
            }
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    /// The column's, its gutters included.
    private static let width: CGFloat = 560

    private func drawn(_ summary: CheckinSummary, now: Date) -> some View {
        let undo = summary.undo(last, given: rkey)
        return page {
            SummaryHead(summary: summary, isAtTitle: $isAtTitle)
            if !summary.rows.isEmpty {
                ConceptList(label: "Your answers") {
                    ForEach(summary.rows) { answer in
                        SummaryAnswerRow(row: answer) { change(answer.id, summary) }.accessibilityFocused($row, equals: answer.id)
                    }
                }
                .padding(.top, 14)
            }
            if let streak = summary.streak { SummaryStreak(value: streak.value, rule: streak.rule).padding(.top, 14) }
            if let earned = leveling.earned(by: summary, locale: locale) { SummaryEarned(words: earned).padding(.top, 10) }
            CheckinSummaryRace(trackers: summary.answered, now: now)
            if let privacy = summary.privacy {
                PrivacyNote(kind: privacy.kind == "public" ? .public : .offProfile) { Text(verbatim: privacy.text) }
                    .padding(EdgeInsets(top: 14, leading: 6, bottom: 0, trailing: 6))
            }
        }
        .scrollFoot(endPadding: Space.s6) { foot(summary, undo: undo) }
    }

    private func foot(_ summary: CheckinSummary, undo: CarriedUndo?) -> some View {
        // One over the other at the largest text, and then as wide as each other.
        let other: ConceptButtonStyle = .concept(.secondary, full: textSize.isAccessibilitySize)
        return VStack(spacing: 10) {
            if let undo {
                UndoStrip(text: undo.text, name: undo.name, onUndo: {
                    router.openCheckin(id, start: CheckinStart(rkey: summary.rkey, card: undo.plan.uri, undo: undo))
                })
            }
            ButtonRow(spacing: Space.s2) {
                if summary.hasOpen {
                    Button("Carry on") { router.openCheckin(id, start: CheckinStart(rkey: summary.rkey)) }
                        .buttonStyle(other)
                } else if let post = store.checkinShare(summary, session: ShareSession(did: auth.session?.did, handle: auth.session?.handle)) {
                    Button("Share to Bluesky") { router.overlays.openCompose(post) }.buttonStyle(other)
                }
                Button("Done") { router.openHome() }
                    .buttonStyle(.concept(.primary, full: true))
                    .keyboardShortcut(.cancelAction)
            }
        }
        .frame(maxWidth: Self.width - 2 * Space.gutter)
        .padding(EdgeInsets(top: Space.s3, leading: Space.gutter, bottom: Space.s6, trailing: Space.gutter))
        .frame(maxWidth: .infinity)
    }

    private func change(_ uri: String, _ summary: CheckinSummary) {
        router.openCheckin(id, start: CheckinStart(rkey: summary.rkey, card: uri, fromSummary: true))
    }
}

// MARK: - Its parts

private struct SummaryHead: View {
    let summary: CheckinSummary
    let isAtTitle: AccessibilityFocusState<Bool>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            Text(verbatim: summary.dateLine).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim)
            Text(verbatim: summary.title).type(.question)
                .accessibilityLabel(Text(verbatim: "\(summary.name): \(summary.title)"))
                .heading(1)
                .accessibilityFocused(isAtTitle)
            Text(verbatim: summary.line).type(.body, weight: .medium).foregroundStyle(Palette.dim)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, Space.s8)
        .padding(.horizontal, 6)
    }
}

/// An answer: whose, and what it was. A tap changes it.
private struct SummaryAnswerRow: View {
    let row: CheckinSummary.Row
    let change: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    /// The row's first line, which its icon, name and reading are centred on.
    private let line: CGFloat = 52

    var body: some View {
        let t = row.item.tracker, color = TrackerLabels.colorIdOf(t), stacks = textSize.isAccessibilitySize
        Button(action: change) {
            VStack(alignment: stacks ? .leading : .trailing, spacing: Space.s1) {
                RowLayout(gap: Space.s3, valueShare: 0.72) {
                    RowIcon(emoji: TrackerGlyph.emoji(for: t, kind: row.card.rawValue), color: color, size: .s32)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: row.name).type(.row, weight: .bold)
                        if stacks { reading }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutValue(key: RowPart.self, value: .words)
                    if !stacks {
                        Text(verbatim: BalancedLines.stacked(row.name)).type(.row, weight: .bold).rowMeasure()
                        reading.multilineTextAlignment(.trailing).layoutValue(key: RowPart.self, value: .value)
                    }
                    ConceptIconView(.chevronRight, size: 16, relativeTo: .callout).foregroundStyle(Palette.iconDim).padding(.leading, -2)
                }
                .padding(.vertical, 6)
                .frame(minHeight: line)
                if let route = row.route {
                    RouteFigureView(polyline: route.polyline, color: color, label: nil, size: .sm, align: .end)
                        // Under the reading, which is centred on the first line.
                        .padding(.top, stacks ? 0 : -14)
                        .padding(.trailing, stacks ? 0 : 26)
                        .padding(.bottom, Space.s2)
                }
            }
        }
        .buttonStyle(SummaryRowStyle(minHeight: line))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: row.name))
        .accessibilityValue(Text(verbatim: spoken))
        .accessibilityAction(.default, change)
    }

    private var reading: some View {
        let isAnswer = row.kind == .answered
        var words = Text(verbatim: row.value)
            .font(TypeRole.rowSm.font(weight: isAnswer ? .bold : .semibold))
            .foregroundStyle(isAnswer ? Palette.ink : Palette.dim)
        if let extra = row.extra { words = Text("\(words)\(Text(verbatim: " · \(extra)").font(TypeRole.rowSm.font(weight: .medium)))") }
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            if row.offProfile { icon(.eyeOff) } else if row.kind == .later { icon(.time) }
            words.type(.rowSm).foregroundStyle(Palette.dim)
        }
    }

    private func icon(_ icon: ConceptIcon) -> some View {
        ConceptIconView(icon, size: 15, relativeTo: .callout).foregroundStyle(Palette.dim)
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
    }

    private var spoken: String {
        let said = [row.value, row.extra].compactMap { $0 }.joined(separator: " · ")
        return [row.offProfile ? "Off your profile" : nil, said, row.route?.label].compactMap { $0 }.joined(separator: ", ")
    }
}

private struct SummaryRowStyle: ButtonStyle {
    let minHeight: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        ListRowFace(
            style: ListRowFaceStyle(
                minHeight: minHeight, padding: EdgeInsets(top: 0, leading: 6, bottom: 0, trailing: Space.s1), radius: Radius.segment,
                isCurrent: false),
            isInteractive: true, isPressed: configuration.isPressed
        ) { configuration.label }
    }
}

private struct SummaryStreak: View {
    let value: String
    let rule: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "Check-in streak").type(.caption, weight: .bold).foregroundStyle(Palette.dim)
            Text(verbatim: value).type(.subtitle)
            Text(verbatim: rule).type(.caption, weight: .medium).foregroundStyle(Palette.dim)
        }
        .padding(.vertical, Space.s4)
        .padding(.horizontal, Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.fill, in: .rounded(Radius.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Check-in streak, \(value)"))
        .accessibilityValue(Text(verbatim: rule))
    }
}

/// What the answers earned, and how far the next level is: one line.
private struct SummaryEarned: View {
    let words: EarnedWords

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                value
                Spacer(minLength: 0)
                rule
            }
            VStack(alignment: .leading, spacing: 2) {
                value
                rule
            }
        }
        .padding(.vertical, Space.s3)
        .padding(.horizontal, Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.fill, in: .rounded(Radius.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "This check-in earned \(words.value)"))
        .accessibilityValue(Text(verbatim: words.rule))
    }

    private var value: some View { Text(verbatim: words.value).type(.body, weight: .heavy) }
    @ViewBuilder private var rule: some View {
        if !words.rule.isEmpty { Text(verbatim: words.rule).type(.caption, weight: .semibold).foregroundStyle(Palette.dim) }
    }
}

// MARK: - Before there is one

private struct SummaryOpening: View {
    let name: String

    var body: some View {
        LoadingRegion(label: "Opening the summary") {
            VStack(alignment: .leading, spacing: Space.s3) {
                SkeletonBlock(width: 150, height: 14)
                SkeletonBlock(width: 240, height: 38)
                ForEach(0 ..< 3, id: \.self) { _ in SkeletonRow(subtitle: false) }
            }
        }
        .background(alignment: .top) { ScreenNameHeading(name) }
        .padding(.top, Space.s8)
        .padding(.horizontal, 6)
    }
}

private struct SummaryWords: View {
    let id: String
    let name: String
    let words: CheckinSummaryWords
    /// Try again brought the summary: VoiceOver goes to it.
    let onLoaded: () -> Void
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(LoadErrorCenter.self) private var loadErrors
    @State private var again: LoadRetry?

    var body: some View {
        CheckinWordsView(
            name: name, title: words.title, message: words.text, icon: words.saysLoadFailed ? .alert : nil, live: words.saysLoadFailed,
            buttons: words.buttons, again: again, press: press)
            .id(words.saysLoadFailed ? again?.attempt ?? 0 : 0)
            .onAppear { if again == nil { again = LoadRetry(center: loadErrors, store: store) } }
            .onChange(of: [words.saysLoadFailed, store.retrying, again == nil], initial: true) {
                again?.cardShown(words.saysLoadFailed, storeRetrying: store.retrying)
            }
            .onDisappear { if store.status != .error, again?.takeFocus() == true { onLoaded() } }
    }

    private func press(_ press: CheckinNotAsking.Press) {
        switch press {
        case .tryAgain: again?.press()
        case .home: router.openHome()
        case .checkins: router.openCheckins()
        case .setup: router.openCheckinSetup(id)
        case .start: router.openCheckin(id)
        }
    }
}
