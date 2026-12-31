// One card of a check-in, on its tracker's solid (docs/ios/port/
// 10-design-system.md §9.11; the web's `CheckinCard.jsx`; D2, D2b, D2c, DD2):
// whose it is, the question, the input for its answer, and a foot of quiet
// ways on.
//
//     CheckinCard(
//         color: .plum, emoji: "🙂", name: "Mood", question: "How was today, overall?",
//         position: "Question 3 of 6", hint: "Tap an answer to log it and move on.", onBack: { … }, onLater: { … }
//     ) { _ in
//         RatingInput(value: answer, label: question) { log($0) }
//     }
//
// On iPhone it fills the height it is given; in a scroll view give it the
// screen's as a minimum. On its side a phone has the answer beside the question
// (`CheckinCardLayout`). The keys (1 to 5, ←, N, L) are the screen's, in its
// `ShortcutLayer`; the card only draws their hints.

import SwiftUI
import TrackerKit

/// The side a card comes in from.
nonisolated enum CardEnter: Sendable {
    /// The next one, from the trailing side.
    case forward
    /// One already seen.
    case back
}

struct CheckinCard<Context: View, Input: View>: View {
    private let color: TrackerLabel?
    private let mark: LeadMark?
    private let name: String
    private let offProfile: Bool
    private let offProfileLabel: String
    private let meta: String?
    private let question: String
    private let position: String?
    private let hint: String?
    private let headingLevel: Int
    private let foot: CheckinCardFoot
    private let peekColor: TrackerLabel?
    private let layout: LayoutMode?
    private let room: CardRoom
    private let enter: CardEnter?
    private let questionFocus: AccessibilityFocusState<Bool>.Binding?
    private let context: Context
    private let input: (AccessibilityFocusState<Bool>.Binding) -> Input

    @Environment(\.layoutMode) private var screenLayout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var ownFocus: Bool
    @State private var hasEntered = false

    /// - Parameters:
    ///   - offProfile: Draws "Off your profile" at the end of the head, over
    ///     `meta`.
    ///   - meta: What is known so far: "This week: 14.1 of 20 km".
    ///   - position: "Question 3 of 6", read with the question.
    ///   - backDisabled: The first card's Back keeps its place.
    ///   - no: The real no, where a no means something: "No run today".
    ///   - keys: Draws the keys of the foot on iPad, while there is a keyboard.
    ///   - peekColor: The next card's colour, seen under this one on iPhone.
    ///   - room: On a phone on its side the answer goes beside the question.
    ///   - enter: The side it comes in from, `nil` to be there at once.
    ///   - questionFocus: The screen's hold on VoiceOver's place, to move it to
    ///     the question when the card changes.
    ///   - context: A chart or a note, in the free space over the input.
    ///   - input: The answer. It is handed the question's focus, for an input
    ///     that sends VoiceOver back to it.
    init(
        color: TrackerLabel?, icon: ConceptIcon? = nil, emoji: String? = nil, name: String, offProfile: Bool = false,
        offProfileLabel: String = DesignStrings.offYourProfile, meta: String? = nil, question: String,
        position: String? = nil, hint: String? = nil, headingLevel: Int = 1, onBack: (() -> Void)? = nil,
        backLabel: String = DesignStrings.back, backDisabled: Bool = false, onNote: (() -> Void)? = nil,
        noteLabel: String = DesignStrings.addANote, no: (label: String, run: () -> Void)? = nil,
        onLater: (() -> Void)? = nil, laterLabel: String = DesignStrings.later, keys: Bool = false,
        peekColor: TrackerLabel? = nil, layout: LayoutMode? = nil, room: CardRoom = .whole, enter: CardEnter? = nil,
        questionFocus: AccessibilityFocusState<Bool>.Binding? = nil,
        @ViewBuilder context: () -> Context = { EmptyView() },
        @ViewBuilder input: @escaping (AccessibilityFocusState<Bool>.Binding) -> Input
    ) {
        self.color = color
        // The tracker's emoji, on a white circle (D-37), in place of `icon`
        // when there is one.
        mark = LeadMark(emoji: emoji, icon: icon)
        self.name = name
        self.offProfile = offProfile
        self.offProfileLabel = offProfileLabel
        self.meta = meta
        self.question = question
        self.position = position
        self.hint = hint
        self.headingLevel = headingLevel
        foot = CheckinCardFoot(
            onBack: onBack, backLabel: backLabel, backDisabled: backDisabled, onNote: onNote, noteLabel: noteLabel, no: no,
            onLater: onLater, laterLabel: laterLabel, keys: keys)
        self.peekColor = peekColor
        self.layout = layout
        self.room = room
        self.enter = enter
        self.questionFocus = questionFocus
        self.context = context()
        self.input = input
    }

    private var isPad: Bool { (layout ?? screenLayout) == .desktop }
    private var isBeside: Bool { room != .whole }

    var body: some View {
        // The keyboard covers what is under the card.
        let peeks = peekColor != nil && !isPad && room != .typing
        CardFace(isPad: isPad, room: room) {
            VStack(alignment: .leading, spacing: 0) {
                CheckinCardHead(
                    mark: mark, name: name, pill: offProfile ? offProfileLabel : nil, meta: offProfile ? nil : meta, isPad: isPad)
                questionWords
            }
            .cardPart(.words)
            answer
            if !foot.isEmpty {
                foot.environment(\.layoutMode, isPad ? .desktop : .phone).padding(.top, isPad ? 14 : 10).cardPart(.foot)
            }
        }
        .surfaceTone(.solid)
        .trackerLabel(color)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: question))
        .modifier(CardEntrance(enter: enter, hasEntered: hasEntered, reduceMotion: reduceMotion))
        .padding(.bottom, peeks ? Space.s4 : 0)
        .background { if peeks { CardPeek().trackerLabel(peekColor) } }
        .onAppear {
            withAnimation(Motion.card.reduced(reduceMotion)) { hasEntered = true }
        }
    }

    @ViewBuilder private var questionWords: some View {
        BalancedLines {
            questionText(question)
                .heading(headingLevel)
                .accessibilityValue(Text(verbatim: position ?? ""))
                // The foot's ways on, from where VoiceOver lands.
                .accessibilityActions { foot.actions }
                .accessibilityFocused(questionFocus ?? $ownFocus)
            questionText(BalancedLines.stacked(question)).hidden()
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, isPad ? 26 : isBeside ? 14 : 22)
        if let hint { CardHint(text: hint, isPad: isPad).padding(.top, Space.s2) }
    }

    private func questionText(_ words: String) -> some View {
        Text(verbatim: words).type(isPad ? .hero : .question, line: isPad ? 52 : nil)
    }

    /// The input stands at the foot; the context has the free space over it to
    /// itself.
    @ViewBuilder private var answer: some View {
        let holdsContext = Context.self != EmptyView.self
        if holdsContext {
            context.padding(contextRoom).frame(maxWidth: .infinity, alignment: .leading).cardPart(.context)
        }
        VStack(spacing: 10) { input(questionFocus ?? $ownFocus) }
            .environment(\.cardRoom, room)
            .frame(maxWidth: .infinity)
            .padding(.top, holdsContext || isBeside ? 0 : isPad ? 36 : Space.s4)
            .cardPart(.input)
    }

    private var contextRoom: EdgeInsets {
        isPad ? EdgeInsets(top: 36, leading: 0, bottom: Space.s6, trailing: 0)
            : isBeside ? EdgeInsets(top: 0, leading: Space.s1, bottom: 14, trailing: Space.s1)
            : EdgeInsets(top: 14 + Space.s4, leading: Space.s1, bottom: 18, trailing: Space.s1)
    }
}

// MARK: - The card's parts

private struct CardFace<Content: View>: View {
    let isPad: Bool
    let room: CardRoom
    @ViewBuilder let content: Content
    @Environment(\.trackerLabel) private var label

    var body: some View {
        let shape: RoundedRectangle = .rounded(Radius.checkinCard)
        CheckinCardLayout(isBeside: room != .whole, fills: !isPad) { content }
            .padding(insets)
            .frame(maxWidth: .infinity, maxHeight: isPad ? nil : .infinity, alignment: .topLeading)
            .foregroundStyle(label.palette.onSolid)
            .background { shape.fill(label.palette.solid).depth(.card) }
            .solidRing(in: shape)
    }

    private var insets: EdgeInsets {
        guard !isPad else { return EdgeInsets(top: 30, leading: 32, bottom: 18, trailing: 32) }
        return switch room {
        case .whole: EdgeInsets(top: 22, leading: 22, bottom: 12, trailing: 20)
        case .short: EdgeInsets(top: Space.s4, leading: 22, bottom: 10, trailing: 20)
        // What is left over the keyboard is the field's whole box and Log.
        case .typing: EdgeInsets(top: Space.s4, leading: 22, bottom: Space.s1, trailing: 20)
        }
    }
}

/// The next card, under this one.
private struct CardPeek: View {
    @Environment(\.trackerLabel) private var label

    var body: some View {
        let shape: RoundedRectangle = .rounded(Radius.checkinCard)
        shape.fill(label.palette.solid)
            .solidRing(in: shape)
            .padding(.top, 18)
            .padding(.horizontal, Space.s4)
            .accessibilityHidden(true)
    }
}

private struct CheckinCardHead: View {
    let mark: LeadMark?
    let name: String
    let pill: String?
    let meta: String?
    let isPad: Bool
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.trackerLabel) private var label

    var body: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Space.s2) {
                HStack(spacing: 10) { who }
                end
            }
        } else {
            RowLayout(gap: 10, valueShare: 0.6) {
                who
                end
                    .multilineTextAlignment(.trailing)
                    .layoutValue(key: RowPart.self, value: .value)
            }
            .frame(minHeight: 40)
        }
    }

    @ViewBuilder private var who: some View {
        if let mark {
            // White under the tracker's emoji (D-37): on the solid, or on a
            // wash of it, an emoji of the card's own hue would be lost.
            LeadMarkView(mark, size: isPad ? 24 : 22, scales: false)
                .frame(width: isPad ? 44 : 40, height: isPad ? 44 : 40)
                .foregroundStyle(label.palette.onWhite)
                .background(Palette.white, in: .circle)
        }
        Text(verbatim: name).type(isPad ? .cardName : .row, weight: .bold)
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutValue(key: RowPart.self, value: .words)
    }

    @ViewBuilder private var end: some View {
        if let pill {
            Chip(pill, tone: .onSolid, size: isPad ? .md : .sm, icon: .eyeOff)
        } else if let meta {
            Text(verbatim: meta).type(.secondary)
        }
    }
}

private struct CardHint: View {
    let text: String
    let isPad: Bool
    @Environment(\.trackerLabel) private var label

    var body: some View {
        Text(verbatim: text).type(isPad ? .row : .body, weight: .semibold).foregroundStyle(label.palette.onSolidDim)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Back, a note, the real no, and Later.
private struct CheckinCardFoot: View {
    let onBack: (() -> Void)?
    let backLabel: String
    let backDisabled: Bool
    let onNote: (() -> Void)?
    let noteLabel: String
    let no: (label: String, run: () -> Void)?
    let onLater: (() -> Void)?
    let laterLabel: String
    let keys: Bool
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

    var isEmpty: Bool { onBack == nil && onNote == nil && no == nil && onLater == nil }

    /// The same, as the question's own actions.
    @ViewBuilder var actions: some View {
        if let onBack, !backDisabled { Button(backLabel, action: onBack) }
        if let onNote { Button(noteLabel, action: onNote) }
        if let no { Button(no.label, action: no.run) }
        if let onLater { Button(laterLabel, action: onLater) }
    }

    var body: some View {
        FlowLayout(spacing: Space.s3, lineSpacing: Space.s1, lines: .spread) {
            if let onBack {
                Button(action: onBack) {
                    HStack(spacing: Space.s1) {
                        ConceptIconView(.chevronLeft, size: 18, relativeTo: .subheadline)
                        Text(verbatim: backLabel).type(.rowSm)
                        key("←")
                    }
                }
                .buttonStyle(CardFootStyle(edge: .leading))
                .disabled(backDisabled)
            } else {
                gap
            }
            if onNote != nil || no != nil {
                // One over another at the largest text, where they share an edge.
                FlowLayout(spacing: Space.s2, lineSpacing: 0, lines: textSize.isAccessibilitySize ? .leading : .center) {
                    if let onNote {
                        Button(action: onNote) {
                            HStack(spacing: 6) {
                                ConceptIconView(.pencil, size: 17, relativeTo: .subheadline)
                                Text(verbatim: noteLabel).type(.rowSm)
                                key("N")
                            }
                        }
                        .buttonStyle(CardFootStyle())
                    }
                    if let no {
                        Button(action: no.run) { Text(verbatim: no.label).type(.rowSm) }.buttonStyle(CardFootStyle())
                    }
                }
            }
            if let onLater {
                Button(action: onLater) {
                    HStack(spacing: 6) {
                        Text(verbatim: laterLabel).type(.rowSm)
                        key("L")
                    }
                }
                .buttonStyle(CardFootStyle(edge: .trailing))
            } else {
                gap
            }
        }
    }

    /// Holds an end of the foot, so what is left keeps its side.
    private var gap: some View { Color.clear.frame(width: 0, height: 0).accessibilityHidden(true) }

    @ViewBuilder private func key(_ key: String) -> some View {
        if keys, layout == .desktop { KbdHint(key).padding(.leading, 2) }
    }
}

private struct CardFootStyle: ButtonStyle {
    /// The end of the foot it stands at, where its words come out to the
    /// card's own edge.
    var edge: HorizontalEdge?
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.chip)
        configuration.label
            .padding(.leading, edge == .leading || textSize.isAccessibilitySize ? 2 : 6)
            .padding(.trailing, edge == .trailing ? 2 : 6)
            .frame(
                minWidth: Size.cardFootButton, minHeight: Size.cardFootButton,
                alignment: textSize.isAccessibilitySize ? .leading : .center)
            .background(isEnabled && (configuration.isPressed || isHovered) ? Palette.onSolidWash : .clear, in: shape)
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.55)
            .onHover { isHovered = $0 }
            .animation(Motion.quick, value: configuration.isPressed || isHovered)
    }
}

/// Slides the card in as it appears. Swapping one card for the next is the
/// screen's, with `.id(card.id)`.
private struct CardEntrance: ViewModifier {
    let enter: CardEnter?
    let hasEntered: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        let isOut = enter != nil && !hasEntered
        content
            .opacity(isOut ? 0 : 1)
            .offset(x: isOut && !reduceMotion ? (enter == .forward ? Motion.cardSlide : -Motion.cardSlide) : 0)
    }
}

#Preview("CheckinCard") {
    @Previewable @State var mood: Int?
    CheckinCard(
        color: .plum, emoji: "🙂", name: "Mood", offProfile: true, question: "How was today, overall?",
        position: "Question 3 of 6", hint: "Tap an answer to log it and move on.", onBack: {}, onNote: {}, onLater: {},
        peekColor: .brick, enter: .forward
    ) { _ in
        RatingInput(value: mood, label: "How was today, overall?") { mood = $0 }
    }
    .frame(height: 640)
    .padding(10)
    .background(Palette.checkinPage)
}

#Preview("CheckinCard, iPad, dark") {
    CheckinCard(
        color: .brick, emoji: "🏃", name: "Run", meta: "This week: 14.1 of 20 km", question: "How far did you run?",
        onBack: {}, backDisabled: true, no: ("No run today", {}), onLater: {}, keys: true, layout: .desktop
    ) { _ in
        AmountInput(value: .constant(5.9), step: 0.1, unit: "km", label: "Distance in km") { _ in }
    }
    .environment(\.keyboardHintsVisible, true)
    .padding()
    .background(Palette.checkinPage)
    .preferredColorScheme(.dark)
}

#Preview("CheckinCard, large text") {
    ScrollView {
        CheckinCard(
            color: .mustard, emoji: "🌱", name: "Garden log", offProfile: true, question: "Anything from the garden?",
            hint: "A line is plenty.", onBack: {}, onNote: {}, no: ("No, not today", {}), onLater: {}
        ) { _ in YesNoInput(value: nil, label: "Anything from the garden?", onYes: {}, onNo: {}) }
    }
    .background(Palette.checkinPage)
    .dynamicTypeSize(.accessibility3)
}
