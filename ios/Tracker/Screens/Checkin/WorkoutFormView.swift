// A form's rows on its card, each an entry of its own once logged (docs/ios/
// port/11-screens-home-checkin.md §4.5 "WorkoutFormView"; `src/screens/
// checkin/WorkoutForm.jsx`). TrackerKit's `WorkoutForm` holds what is typed,
// the words and what is still missing; this draws it on the tracker's solid.

import SwiftUI
import TrackerKit

struct WorkoutFormView: View {
    let ask: CheckinCardAsk
    /// The rows it opens on; none for one blank row.
    let seeds: [EntryRef]
    /// Back to the rows as they read; nil where the form is all there is.
    let cancel: (() -> Void)?

    @Environment(TrackerStore.self) private var store
    @Environment(\.trackerLabel) private var label
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize
    /// The narrowest a column gets grows with its label.
    @ScaledMetric(relativeTo: .caption) private var textScale: CGFloat = 1
    @State private var form: WorkoutForm?
    /// The field with the keyboard.
    @FocusState private var typing: WorkoutForm.Focus?
    /// Where VoiceOver is put.
    @AccessibilityFocusState private var reading: WorkoutForm.Focus?

    /// What the store can change under the form.
    private struct Source: Equatable {
        var tracker: TrackerRef
        var seeds: [EntryRef]
        var locks: InputLocks
        var viewer: UnitsViewer
    }

    private var source: Source {
        Source(
            tracker: ask.tracker, seeds: seeds,
            locks: store.privateInputLocks(for: ask.tracker, row: WorkoutForm.lockedRow(seeds, changes: ask.reviewing)),
            viewer: ask.flow.viewer)
    }

    var body: some View {
        // Made as it opens: what is typed is kept from then on.
        let source = source
        let form = form ?? WorkoutForm(ask.flow, ask.tracker, seeds: seeds, changes: ask.reviewing, locks: source.locks)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(form.rows.enumerated()), id: \.element.id) { i, row in
                rowView(form, row, isFirst: i == 0)
            }
            Button(form.addLabel) { edit { $0.addRow() } }
                .buttonStyle(.concept(.onSolidOutline, size: .sm, full: true, icon: .plus))
                .accessibilityFocused($reading, equals: .addRow)
            if !form.error.isEmpty { errorLine(form.error) }
            ButtonRow(spacing: Space.s2) {
                if let cancel { Button("Cancel", action: cancel).buttonStyle(.concept(.onSolidOutline, size: .sm)) }
                Button(form.submitLabel(locale: ask.flow.locale), action: submit)
                    .buttonStyle(.concept(.onSolid, full: true, busy: ask.session.engine.busy))
            }
        }
        .padding(14)
        .foregroundStyle(label.palette.onSolid)
        .background(Palette.onSolidWash, in: .rounded(Radius.card))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: form.label))
        .onAppear(perform: open)
        .onChange(of: source) { _, now in
            edit { form in
                form.update(ask.flow, ask.tracker, seeds: seeds, locks: now.locks)
                return nil
            }
        }
    }

    // MARK: A row

    private func rowView(_ form: WorkoutForm, _ row: WorkoutForm.Row, isFirst: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if form.showsRowNames {
                Text(verbatim: form.name(of: row)).type(.rowSm, weight: .heavy).accessibilityHidden(true)
                    .padding(.trailing, form.canRemove ? Size.target + Space.s2 : 0)
            }
            HStack(alignment: .bottom, spacing: Space.s2) {
                FormCells(columns: columns(form), fillsGaps: layout == .desktop) {
                    ForEach(form.cells) { cell in
                        cellView(form, cell, row.id).layoutValue(key: FormCells.Width.self, value: width(cell))
                    }
                }
                if form.canRemove {
                    IconButton(label: "Remove \(form.name(of: row))", icon: .close, variant: .wash, iconSize: 18) {
                        edit { $0.removeRow(row.id) }
                    }
                }
            }
        }
        .padding(.top, isFirst ? 0 : 10)
        .overlay(alignment: .top) {
            if !isFirst { Rectangle().fill(label.palette.onSolidLine).frame(height: 1).accessibilityHidden(true) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: form.name(of: row)))
    }

    private func columns(_ form: WorkoutForm) -> FormCells.Columns {
        switch (form.isWorkout, layout) {
        case (true, .phone): .count(textSize.isAccessibilitySize ? 1 : 2)
        case (true, .desktop): .fill(132 * textScale)
        case (false, .phone): .fit(72 * textScale)
        case (false, .desktop): .fill(84 * textScale)
        }
    }

    private func width(_ cell: WorkoutForm.Cell) -> FormCells.Width.Value {
        switch cell.input {
        case .locked, .toggle: .line
        default: cell.isWide ? (layout == .phone ? .line : .two) : .one
        }
    }

    // MARK: A cell

    @ViewBuilder private func cellView(_ form: WorkoutForm, _ cell: WorkoutForm.Cell, _ row: Int) -> some View {
        let place = WorkoutForm.Focus.cell(row: row, key: cell.id)
        switch cell.input {
        case .toggle:
            Toggle(isOn: Binding { form.isOn(cell.id, in: row) } set: { on in set(cell, row, .flag(on)) }) {
                Text(verbatim: cell.label).type(.rowSm)
            }
            .toggleStyle(OnSolidCheckbox())
            .accessibilityFocused($reading, equals: place)
        case .options(let options):
            field(cell, isFocused: false) {
                let chosen = form.text(cell.id, in: row)
                Menu {
                    Picker(selection: Binding { chosen } set: { set(cell, row, .text($0)) }) {
                        Text(verbatim: "Not set").tag("")
                        ForEach(options, id: \.id) { Text(verbatim: $0.label).tag($0.id) }
                    } label: {
                        Text(verbatim: cell.label)
                    }
                    .pickerStyle(.inline)
                } label: {
                    HStack(spacing: Space.s1) {
                        Text(verbatim: options.first { $0.id == chosen }?.label ?? (chosen.isEmpty ? "Not set" : chosen))
                            .type(.row, weight: .semibold).lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ConceptIconView(.chevronDown, size: 14)
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(.rect)
                }
                .accessibilityLabel(Text(verbatim: cell.label))
                .accessibilityValue(Text(verbatim: options.first { $0.id == chosen }?.label ?? "Not set"))
                .accessibilityFocused($reading, equals: place)
            }
        case .locked(let why):
            VStack(alignment: .leading, spacing: Space.s1) {
                field(cell, isFocused: false, isLocked: true) {
                    Color.clear.frame(height: 1).frame(maxWidth: .infinity)
                }
                Text(verbatim: why).type(.caption, weight: .bold).foregroundStyle(label.palette.onSolidDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: cell.label))
            .accessibilityHint(Text(verbatim: why))
            .accessibilityRespondsToUserInteraction(false)
            .accessibilityFocused($reading, equals: place)
        case .text, .number, .movingTime:
            field(cell, isFocused: typing == place) {
                TextField(
                    // The rows as they are when it is asked: letters typed fast
                    // come two or three between drawings.
                    text: Binding { (self.form ?? form).text(cell.id, in: row) } set: { type($0, cell, row) },
                    // With none at all, the label would be drawn in the box.
                    prompt: Text(verbatim: cell.input == .movingTime ? "h:mm:ss" : "")
                        .foregroundStyle(label.palette.onSolidDim.opacity(0.85))
                ) {
                    Text(verbatim: cell.label)
                }
                .type(.row, weight: .semibold)
                .tint(label.palette.onSolid)
                .modifier(CellKeyboard(input: cell.input))
                .submitLabel(.done)
                // A hardware keyboard's Return logs, as in the web's form. The
                // one on the screen puts itself away: the row may be half typed.
                .onKeyPress(.return) {
                    submit()
                    return .handled
                }
                .focused($typing, equals: place)
                .frame(maxHeight: .infinity)
                .accessibilityLabel(Text(verbatim: cell.isRequired ? "\(cell.label), required" : cell.label))
                .accessibilityHint(Text(verbatim: cell.input == .movingTime && form.badMoving == row ? form.error : ""))
                .accessibilityFocused($reading, equals: place)
            }
        }
    }

    /// A label over a box on the solid.
    private func field(
        _ cell: WorkoutForm.Cell, isFocused: Bool, isLocked: Bool = false, @ViewBuilder box: () -> some View
    ) -> some View {
        let l = label.palette
        return VStack(alignment: .leading, spacing: Space.s1) {
            Text(verbatim: cell.label).type(.caption, weight: .bold).foregroundStyle(l.onSolidDim)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            box()
                .padding(.horizontal, Space.s3)
                .frame(minHeight: Size.target)
                .background(isLocked ? .clear : Palette.onSolidWash, in: .rounded(Radius.segment))
                .innerRing(isFocused ? l.onSolid : l.onSolidLine, width: isFocused ? 2.5 : isLocked ? 1 : 1.5, in: .rounded(Radius.segment))
        }
    }

    private func errorLine(_ words: String) -> some View {
        HStack(spacing: Space.s2) {
            ConceptIconView(.alert, size: 16, relativeTo: .subheadline)
            Text(verbatim: words).type(.secondary, weight: .bold).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .saysOnAppear(words)
    }

    // MARK: What is pressed

    private func open() {
        guard form == nil else { return }
        let opened = WorkoutForm(ask.flow, ask.tracker, seeds: seeds, changes: ask.reviewing, locks: source.locks)
        form = opened
        // Opened by "Change it first". A field with the keyboard up would cover
        // the rows on a phone, so there only VoiceOver moves.
        guard cancel != nil else { return }
        go(to: opened.firstFocus, typing: layout == .desktop)
    }

    private func set(_ cell: WorkoutForm.Cell, _ row: Int, _ value: RowDraftValue) {
        edit {
            $0.set(cell.id, in: row, to: value)
            return nil
        }
    }

    private func type(_ text: String, _ cell: WorkoutForm.Cell, _ row: Int) {
        // A decimal pad's comma, where that is the region's point.
        var text = text
        if cell.input == .number, let comma = text.firstIndex(of: ",") { text.replaceSubrange(comma ... comma, with: ".") }
        set(cell, row, .text(text))
    }

    private func edit(_ change: (inout WorkoutForm) -> WorkoutForm.Focus?) {
        guard var next = form else { return }
        let place = change(&next)
        form = next
        go(to: place, typing: true)
    }

    private func submit() {
        guard var next = form else { return }
        let result = next.submit()
        form = next
        switch result {
        case .log(let answer):
            typing = nil
            ask.answer(answer)
        case .fix(let place): go(to: place, typing: true)
        }
    }

    /// Once what it goes to is drawn.
    private func go(to place: WorkoutForm.Focus?, typing types: Bool) {
        guard let place else { return }
        Task {
            if types { typing = place }
            reading = place
        }
    }
}

// MARK: - Its parts

private struct CellKeyboard: ViewModifier {
    let input: WorkoutForm.Cell.Input

    func body(content: Content) -> some View {
        switch input {
        case .number: content.numberKeyboard().textInputAutocapitalization(.never)
        // A clock's colons aren't on a number pad.
        case .movingTime: content.keyboardType(.numbersAndPunctuation).autocorrectionDisabled().textInputAutocapitalization(.never)
        default: content
        }
    }
}

/// A box ticked in the colour of what is on the solid.
private struct OnSolidCheckbox: ToggleStyle {
    @Environment(\.trackerLabel) private var label

    func makeBody(configuration: Configuration) -> some View {
        let l = label.palette
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle.rounded(6).fill(configuration.isOn ? l.onSolid : Palette.onSolidWash)
                    if configuration.isOn {
                        ConceptIconView(.check, size: 14, scales: false).foregroundStyle(l.solid)
                    }
                }
                .frame(width: Size.checkbox, height: Size.checkbox)
                .innerRing(configuration.isOn ? l.onSolid : l.onSolidLine, width: 1.5, in: .rounded(6))
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: Size.target)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// A row's cells on lines of equal columns, each at its line's foot, so that a
/// label that wraps leaves the boxes level.
nonisolated struct FormCells: Layout {
    enum Columns: Sendable, Equatable {
        case count(Int)
        /// As many as fit, none narrower than this: CSS's `auto-fill`.
        case fill(CGFloat)
        /// The same, but columns no cell reaches give up their room: `auto-fit`.
        case fit(CGFloat)
    }

    /// How much of a line a cell takes.
    enum Width: LayoutValueKey {
        enum Value: Sendable { case one, two, line }
        static let defaultValue = Value.one
    }

    let columns: Columns
    /// A later cell goes into a gap left before it (`grid-auto-flow: dense`).
    let fillsGaps: Bool
    var spacing: CGFloat = Space.s2

    struct Place: Equatable {
        var line: Int
        var column: Int
        var span: Int
    }

    /// Where each cell goes, in order.
    static func places(_ widths: [Width.Value], columns: Int, fillsGaps: Bool) -> [Place] {
        var taken: [[Bool]] = []
        // Where the next one is looked for from.
        var (line, column) = (0, 0)
        return widths.map { width in
            let span = width == .line ? columns : min(width == .two ? 2 : 1, columns)
            if fillsGaps { (line, column) = (0, 0) }
            while true {
                while line >= taken.count { taken.append(Array(repeating: false, count: columns)) }
                if let start = (0 ... columns - span).first(where: { $0 >= column && !taken[line][$0 ..< $0 + span].contains(true) }) {
                    for i in start ..< start + span { taken[line][i] = true }
                    column = start + span
                    return Place(line: line, column: start, span: span)
                }
                (line, column) = (line + 1, 0)
            }
        }
    }

    static func count(_ columns: Columns, in width: CGFloat, spacing: CGFloat, widths: [Width.Value]) -> Int {
        func fit(_ narrowest: CGFloat) -> Int {
            width.isFinite ? max(1, Int((width + spacing) / (narrowest + spacing))) : max(1, widths.count)
        }
        return switch columns {
        case .count(let n): n
        case .fill(let narrowest): fit(narrowest)
        // One that takes the whole line reaches them all.
        case .fit(let narrowest): widths.contains(.line) ? fit(narrowest) : max(1, min(fit(narrowest), widths.reduce(0) { $0 + ($1 == .two ? 2 : 1) }))
        }
    }

    private func arranged(in width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], height: CGFloat) {
        let widths = subviews.map { $0[Width.self] }
        let n = Self.count(columns, in: width, spacing: spacing, widths: widths)
        let each = max(0, (width - spacing * CGFloat(n - 1)) / CGFloat(n))
        let places = Self.places(widths, columns: n, fillsGaps: fillsGaps)
        let sizes = zip(subviews, places).map { subview, place in
            let w = each * CGFloat(place.span) + spacing * CGFloat(place.span - 1)
            return CGSize(width: w, height: subview.sizeThatFits(ProposedViewSize(width: w, height: nil)).height)
        }
        var heights = Array(repeating: CGFloat(0), count: (places.map(\.line).max() ?? -1) + 1)
        for (place, size) in zip(places, sizes) { heights[place.line] = max(heights[place.line], size.height) }
        var tops: [CGFloat] = [], y: CGFloat = 0
        for height in heights {
            tops.append(y)
            y += height + spacing
        }
        let frames = zip(places, sizes).map { place, size in
            CGRect(
                origin: CGPoint(x: (each + spacing) * CGFloat(place.column), y: tops[place.line] + heights[place.line] - size.height),
                size: size)
        }
        return (frames, max(0, y - spacing))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: arranged(in: width, subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arranged(in: bounds.width, subviews).frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
}
