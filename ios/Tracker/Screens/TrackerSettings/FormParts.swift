// What New tracker's steps, its one page and a tracker's settings share: the
// form a field reads and writes, and the layout round the fields
// (docs/ios/port/12-screens-trackers.md §10.1, §10.5; the web's `form` object
// and Form.module.css). Every field view takes a `DraftForm` and nothing else
// of the screen's, so New tracker draws the same ones.

import SwiftUI
import TrackerKit

/// The form a field is in: the draft it edits, and what the tracker behind it
/// (none in New tracker) already holds.
struct DraftForm {
    @Binding var draft: TrackerDraft
    /// What the tracker holds: its locks, its stored columns, its areas. `nil`
    /// in New tracker, where nothing is stored and nothing is locked.
    var standing: TrackerSettingsStanding?
    /// Who the tracker is seen by, as drafted.
    var visibility: TrackerVisibility
    /// Whether it is, or will be, in a space.
    var isInSpace: Bool
    /// Whether a private value can be kept: a personal space there is, or can be.
    var privateOffered: Bool
    /// New tracker only: nobody has picked who can see it yet.
    var isOpen = false
    /// The column New tracker's last press stopped at for want of who can see
    /// it, and which press that was.
    var askedColumn: AskedColumn?
    /// New tracker's presses stopped for want of an emoji: each opens the
    /// picker (web D-36).
    var askedEmoji = 0
    /// What Apple Health fixes while it fills the tracker in.
    var healthLocks = HealthFormLocks()
    /// The line over a timer's categories: where its last seven days went.
    var categoryNote: String?
    /// New tracker's presses of Next or Create that were stopped: what is
    /// missing is marked from the first.
    var tries = 0
    /// New tracker's "How it will look" follows a connection's preview.
    var onPreview: ((PreviewFacts?) -> Void)?

    init(
        draft: Binding<TrackerDraft>, standing: TrackerSettingsStanding? = nil, visibility: TrackerVisibility? = nil,
        isInSpace: Bool = false, privateOffered: Bool = false, isOpen: Bool = false, askedColumn: AskedColumn? = nil,
        askedEmoji: Int = 0, healthLocks: HealthFormLocks = .init(), categoryNote: String? = nil, tries: Int = 0,
        onPreview: ((PreviewFacts?) -> Void)? = nil
    ) {
        _draft = draft
        self.standing = standing
        self.visibility = visibility ?? draft.wrappedValue.visibility ?? .public
        self.isInSpace = isInSpace
        self.privateOffered = privateOffered
        self.isOpen = isOpen
        self.askedColumn = askedColumn
        self.askedEmoji = askedEmoji
        self.healthLocks = healthLocks
        self.categoryNote = categoryNote
        self.tries = tries
        self.onPreview = onPreview
    }

    struct AskedColumn: Equatable {
        var key: String
        var press: Int
    }

    /// What the choice on one of its columns is read against.
    func privacy(of row: FieldDraftRow) -> ColumnPrivacy {
        ColumnPrivacy(visibility: visibility, inSpace: isInSpace, privateOffered: privateOffered, isOpen: isOpen).forColumn(row.key)
    }

    /// Whether this is a tracker's settings, not New tracker.
    var isSettings: Bool { standing != nil }
    var locks: Locks? { standing?.locks }
    var kind: KindID? { TrackerForm.kindOf(draft) }

    /// Another draft, made from the one there is.
    func edit(_ change: (TrackerDraft) -> TrackerDraft) { draft = change(draft) }

    /// One value of the draft, for a field.
    func binding<Value>(_ path: WritableKeyPath<TrackerDraft, Value>) -> Binding<Value> { $draft[dynamicMember: path] }

    /// The same for a value the draft may not have: a blank for a word, an
    /// empty list for a list.
    func binding<Value>(_ path: WritableKeyPath<TrackerDraft, Value?>, or none: Value) -> Binding<Value> {
        let draft = $draft
        return Binding { draft.wrappedValue[keyPath: path] ?? none } set: { draft.wrappedValue[keyPath: path] = $0 }
    }
}

extension Binding {
    /// One row of a list, read and written in the list as it stands. A field
    /// asks for its text again before the page is drawn with it: the row the
    /// last drawing had gives back the text without the letters just typed.
    func row<Row: Identifiable & Sendable>(_ drawn: Row) -> Binding<Row> where Value == [Row], Row.ID: Sendable {
        let list = self
        return Binding<Row> { list.wrappedValue.first { $0.id == drawn.id } ?? drawn } set: { next in
            list.wrappedValue = list.wrappedValue.map { $0.id == drawn.id ? next : $0 }
        }
    }
}

// MARK: - The layout

/// The form's own column: 14 between fields, 18 on an iPad.
struct FormStack<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.layoutMode) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: layout == .desktop ? 18 : 14) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Fields that belong together: 10 between them.
struct FormTight<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A label over a control that isn't a text field, whose own name says it.
struct FormGroup<Content: View>: View {
    let label: String
    var note: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            FieldLabel(label, note: note).namesItsControl()
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Two controls side by side while each has its room, else one over the other,
/// as they always are at the accessibility sizes.
struct FormPair<Content: View>: View {
    var gap: CGFloat = Space.s3
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        FormPairLayout(gap: gap, stacks: textSize.isAccessibilitySize) { content }
            .environment(\.controlsShareALine, !textSize.isAccessibilitySize)
            // The one on the left takes a sort priority where the other starts higher.
            .accessibilityElement(children: .contain)
    }
}

struct FormPairLayout: Layout {
    /// The width a control asks for, and its share of what is left.
    struct Share: LayoutValueKey {
        nonisolated static let defaultValue: (least: CGFloat, weight: CGFloat) = (140, 1)
    }

    var gap: CGFloat
    var stacks: Bool

    nonisolated func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
            ?? subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(0, +) + gap * CGFloat(max(subviews.count - 1, 0))
        return CGSize(width: width, height: rows(in: width, subviews).map(\.maxY).max() ?? 0)
    }

    nonisolated func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, rows(in: bounds.width, subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(width: frame.width, height: nil))
        }
    }

    private nonisolated func rows(in width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        let shares = subviews.map { $0[Share.self] }
        // A control too large for its share (the largest text) takes the row.
        let least = zip(subviews, shares).map { max($0.0.sizeThatFits(ProposedViewSize(width: 0, height: nil)).width, $0.1.least) }
        let gaps = gap * CGFloat(max(subviews.count - 1, 0))
        let spare = width - gaps - shares.map(\.least).reduce(0, +), weights = max(shares.map(\.weight).reduce(0, +), 1)
        let widths = shares.map { $0.least + spare * $0.weight / weights }
        var frames: [CGRect] = []
        if !stacks, spare >= 0, zip(widths, least).allSatisfy({ $0 >= $1 }) {
            var x: CGFloat = 0
            for (subview, mine) in zip(subviews, widths) {
                frames.append(CGRect(x: x, y: 0, width: mine, height: subview.sizeThatFits(ProposedViewSize(width: mine, height: nil)).height))
                x += mine + gap
            }
        } else {
            var y: CGFloat = 0
            for subview in subviews {
                let height = subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
                frames.append(CGRect(x: 0, y: y, width: width, height: height))
                y += height + gap
            }
        }
        return frames
    }
}

extension View {
    /// How wide a control of a `FormPair` asks to be, and its share of the rest.
    func formShare(least: CGFloat, weight: CGFloat = 1) -> some View { layoutValue(key: FormPairLayout.Share.self, value: (least, weight)) }
}

// MARK: - Words round the fields

/// A quiet line: a hint, a count, what a row means.
struct FormNote: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(verbatim: text).type(.caption, weight: .medium).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.s1)
    }
}

/// Why a setting can't change, with a lock: "Fixed once you log: …".
struct LockLine: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            ConceptIconView(.lock, size: 14, relativeTo: .footnote).padding(.top, 1)
            Text(verbatim: text).type(.caption, weight: .semibold).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Palette.ink3)
        .padding(.horizontal, Space.s1)
        .accessibilityElement(children: .combine)
    }
}

/// An error that isn't one field's: ink with the alert icon, never red.
struct FormError: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        FieldMessages(error: text)
            .accessibilityElement(children: .combine)
            .onAppear { AccessibilityNotification.Announcement(text).post() }
            .onChange(of: text) { AccessibilityNotification.Announcement(text).post() }
    }
}

/// A small label over a control inside a card: "Lowest", "Moving time".
struct MiniLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View { Text(verbatim: text).type(.caption, weight: .bold).foregroundStyle(Palette.dim) }
}

/// The heading over a note where a list's legend would be: "Ask me in".
struct LegendLine: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View { Text(verbatim: text).type(.secondary, weight: .heavy).padding(.horizontal, Space.s1) }
}

/// A setting that is read, not chosen: its words at the left, its value at the
/// right. The caller says which is the last of its rows.
struct ReadRow: View {
    let title: String
    let value: String
    /// The last thing in its group, with no line under it.
    var isLast = false
    /// Something is in the way: the alert icon in ink before the value, never red.
    var isRefused = false
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.s3))
        layout {
            Text(verbatim: title).type(.rowSm, weight: .bold).foregroundStyle(Palette.ink)
                .frame(maxWidth: textSize.isAccessibilitySize ? .infinity : nil, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if isRefused { ConceptIconView(.alert, size: 14, relativeTo: .footnote).foregroundStyle(Palette.ink).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 } }
                Text(verbatim: value).type(.secondary, weight: .semibold).foregroundStyle(isRefused ? Palette.ink : Palette.dim)
                    .multilineTextAlignment(textSize.isAccessibilitySize ? .leading : .trailing)
            }
            .frame(maxWidth: .infinity, alignment: textSize.isAccessibilitySize ? .leading : .trailing)
        }
        .padding(.vertical, Space.s3)
        .padding(.horizontal, Space.s1)
        .frame(minHeight: Size.rowHMin)
        .hairline(.bottom, isLast ? .clear : Palette.rule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: value))
    }
}

// MARK: - A card of fields

/// A column, a total, a metric or a checkpoint being edited: a card with its
/// name over its fields.
struct ItemCard<Actions: View, Content: View>: View {
    private let title: String
    private let headingLevel: Int
    private let onCard: Bool
    private let actions: Actions
    private let content: Content
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameter onCard: Inside a chosen `ChoiceCard`, which is sunken
    ///   already.
    init(
        title: String, headingLevel: Int = 3, onCard: Bool = false, @ViewBuilder content: () -> Content,
        @ViewBuilder actions: () -> Actions = { EmptyView() }
    ) {
        self.title = title
        self.headingLevel = headingLevel
        self.onCard = onCard
        self.content = content()
        self.actions = actions()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            // Beside its actions the largest text has no room for a whole word.
            let layout = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Space.s2))
            layout {
                Text(verbatim: title).type(.rowSm, weight: .heavy, face: .display).heading(headingLevel)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilitySortPriority(1)
                actions
            }
            .frame(minHeight: Size.target)
            // Its name, then its Remove, which starts higher.
            .modifier(ReadInOrder(isOn: Actions.self != EmptyView.self))
            content
        }
        .modifier(FieldsCard(name: title, onCard: onCard))
    }
}

/// The card itself: sunken, or a surface with a ring where a sunken one barely
/// shows (the iPad's canvas, a chosen `ChoiceCard`).
struct FieldsCard: ViewModifier {
    /// What VoiceOver calls the group.
    let name: String
    var onCard = false
    @Environment(\.layoutMode) private var layout

    func body(content: Content) -> some View {
        let raised = onCard || layout == .desktop
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: Space.s3, leading: Space.s4, bottom: Space.s4, trailing: Space.s4))
            .background(raised ? Palette.surface : Palette.sunken, in: .rounded(Radius.choice))
            .innerRing(raised ? Palette.line : .clear, in: .rounded(Radius.choice))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: name))
    }
}

/// A card's Remove: "Remove", its close icon, named for what it takes away.
struct RemoveButton: View {
    let name: String
    let action: () -> Void

    var body: some View {
        Button("Remove", action: action)
            .buttonStyle(.concept(.text, size: .sm, icon: .close))
            .accessibilityLabel(Text(verbatim: "Remove \(name)"))
    }
}

/// An Add at a list's end: "Add a column".
struct AddRowButton: View {
    let label: String
    var icon: ConceptIcon = .plus
    var hint: String?
    let action: () -> Void

    var body: some View {
        Button(label, action: action)
            .buttonStyle(.concept(.outline, size: .sm, icon: icon))
            .accessibilityHint(Text(verbatim: hint ?? ""))
    }
}

/// A button's words inside a text field's box: Add, Done. It sits 8 nearer the
/// box's edge than the text does.
struct InFieldButton: View {
    let label: String
    var icon: ConceptIcon?
    var waits = false
    let action: () -> Void

    var body: some View {
        Button(label) { if !waits { action() } }
            .buttonStyle(.concept(.text, size: .sm, icon: icon, waits: waits))
            .padding(.trailing, -Space.s2)
    }
}

/// One row of an ordered list: its field, then Move up, Move down and Remove
/// level with the field's box.
struct OrderedRow<RowField: View>: View {
    let name: String
    let isFirst: Bool
    let isLast: Bool
    var canRemove = true
    let move: (Int) -> Void
    let remove: () -> Void
    @ViewBuilder let field: RowField
    @Environment(\.dynamicTypeSize) private var textSize
    /// The label over the box, and the 6 between them.
    @ScaledMetric(relativeTo: .footnote) private var labelHeight: CGFloat = 18

    var body: some View {
        let stacks = textSize.isAccessibilitySize
        let layout = stacks ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 0)) : AnyLayout(HStackLayout(alignment: .top, spacing: Space.s1))
        layout {
            field.frame(maxWidth: .infinity)
            HStack(spacing: Space.s1) {
                IconButton(label: "Move \(name) up", icon: .chevronDown, variant: .bare) { move(-1) }
                    .rotationEffect(.degrees(180))
                    .disabled(isFirst)
                IconButton(label: "Move \(name) down", icon: .chevronDown, variant: .bare) { move(1) }
                    .disabled(isLast)
                IconButton(label: "Remove \(name)", icon: .close, variant: .bare, action: remove)
                    .disabled(!canRemove)
            }
            // The box is taller than the button by 8: 4 to its middle.
            .padding(.top, stacks ? 0 : labelHeight + 6 + (Size.fieldH - Size.target) / 2)
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - A date that may be none

/// A day kept as `YYYY-MM-DD`, or none: the compact picker once there is one,
/// with a button that takes it away.
struct OptionalDateField: View {
    let label: String
    var note: String?
    /// `YYYY-MM-DD`, or blank for none.
    @Binding var day: String
    /// The day a first press picks.
    let start: Date
    var hint: String?
    var error: String?
    var range: ClosedRange<Date>?
    var canClear = true
    /// What names it for VoiceOver, where the label alone doesn't say whose.
    var name: String?
    @Environment(\.storeClock) private var clock
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let cal = clock.cal
        // The button's own room is the gap beside the day: any more and "Starts"
        // and "Ends" don't share a phone's line in "Oct 18, 2026".
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s1)) : AnyLayout(HStackLayout(spacing: -Space.s1))
        FieldStack(label: label, note: note, hideLabel: false, hint: hint, error: error) {
            layout {
                if let date = Dates(cal: cal, words: DateWords(locale: clock.locale, cal: cal)).parseDayKey(day) {
                    let picked = Binding { date } set: { day = cal.dayKey($0) }
                    Group {
                        if let range {
                            // A day outside the range is shown as it is, under what is wrong with it.
                            DatePicker(
                                selection: picked, in: min(range.lowerBound, date) ... max(range.upperBound, date),
                                displayedComponents: .date
                            ) { Text(verbatim: full) }
                        } else {
                            DatePicker(selection: picked, displayedComponents: .date) { Text(verbatim: full) }
                        }
                    }
                    .datePickerStyle(.compact)
                    .labelsHidden()
                    // The system's picker never wraps its day: any larger is
                    // wider than a card on a phone.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                    .frame(minHeight: Size.target)
                    if canClear {
                        IconButton(label: "Clear \(spoken)", icon: .close, variant: .bare, iconSize: 16) { day = "" }
                    }
                } else {
                    Button("Pick a day") { day = cal.dayKey(start) }
                        .buttonStyle(.concept(.outline, size: .sm, icon: .calendar))
                        .accessibilityLabel(Text(verbatim: "\(full), not set. Pick a day"))
                        .accessibilityInputLabels([Text(verbatim: "Pick a day"), Text(verbatim: spoken)])
                }
            }
        }
        .environment(\.calendar, cal.gregorian)
        .environment(\.timeZone, cal.timeZone)
    }

    private var spoken: String { name ?? label }
    /// "Started, optional", as a text field's name has it.
    private var full: String { FieldLabel.name(spoken, note: note) }
}
