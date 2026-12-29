// "How it will look" (docs/ios/port/12-screens-trackers.md §11.6; the web's
// `Preview.jsx`; D8's card on a phone, DD4's right column): the card a
// check-in will show, the row in the list and the tile on the board, drawn
// from the draft as it changes. A picture, not controls: it takes no press, and
// VoiceOver hears it as one sentence. A tracker's settings give it `live`, the
// tracker's own figures.

import SwiftUI
import TrackerKit

/// What a tracker's settings draw from its own entries, as Save would leave it.
struct LivePreview {
    /// The tracker with the draft over it, which its glyph reads.
    let tracker: TrackerRef
    let tile: TileModel
    /// The list's line under its name.
    let subtitle: String
    /// Where tonight's card would open, for a count or an amount.
    let cardValue: String?
    /// Its metrics, as the list draws them under the row.
    let details: TrackerRowDetails?
    /// Apple Health fills it in, so its row in the list has no button.
    let isFilledIn: Bool
}

struct TrackerPreview: View {
    private let draft: TrackerDraft
    private let offProfile: Bool
    private let isAsked: Bool
    private let live: LivePreview?
    private let auto: AutoPreviewTile?
    @Environment(TrackerStore.self) private var store
    @Environment(\.storeClock) private var clock
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - isAsked: Whether a check-in can ask about it; without one there is no
    ///     card.
    ///   - auto: The figures of a connection's preview, before it is made.
    init(draft: TrackerDraft, offProfile: Bool = false, isAsked: Bool = true, live: LivePreview? = nil, auto: AutoPreviewTile? = nil) {
        self.draft = draft
        self.offProfile = offProfile
        self.isAsked = isAsked
        self.live = live
        self.auto = auto
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How it will look").type(.secondary, weight: .heavy).foregroundStyle(Palette.ink).heading(2)
                .padding(EdgeInsets(top: 6, leading: Space.s1, bottom: Space.s1, trailing: Space.s1))
            if draft.substrate == nil {
                FormNote(SettingsWords.previewEmpty)
            } else {
                let model = model
                let board = SettingsWords.board(model, live: live?.tile.summary, auto: auto)
                parts(model)
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        Text(verbatim: SettingsWords.preview(model, board: board, details: details, checkin: isAsked)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var details: TrackerRowDetails? { live?.details.flatMap { $0.lines.isEmpty ? nil : $0 } }
    private var glyph: GlyphSubject? { live.map { GlyphSubject($0.tracker) } ?? TrackerGlyph.draftAsTracker(draft) }

    /// The draft's picture, its row reading the tracker's own line, the
    /// connection's, or the goal, and its card opening on tonight's figure.
    private var model: PreviewModel {
        let subtitle = live?.subtitle ?? auto?.subtitle
            ?? SettingsWords.goalWords(draft, viewer: store.unitsViewer, now: clock.now(), cal: clock.cal, locale: clock.locale)
        var model = TrackerForm.previewModel(draft, subtitle: subtitle, viewer: store.unitsViewer, locale: clock.locale)
        if let value = live?.cardValue, model.card.value != nil { model.card.value = value }
        if live?.isFilledIn == true { model.row.action = "" }
        return model
    }

    private func parts(_ model: PreviewModel) -> some View {
        let color = TrackerLabels.colorIdOf(model.color)
        return VStack(alignment: .leading, spacing: 10) {
            if isAsked {
                caption("In the check-in", isFirst: true)
                PreviewCheckinCard(model: model, glyph: glyph)
            }
            caption("In your list", isFirst: !isAsked)
            TrackerRow(
                color: color, emoji: TrackerGlyph.emoji(for: glyph), name: model.name, subtitle: model.row.subtitle, target: nil,
                action: action(model.row.action), details: details
            )
            // The row's own 6 and this: 12 from the edge, as the web's.
            .padding(.horizontal, 6)
            .frame(minHeight: Size.rowH)
            .background(Palette.surface, in: .rounded(Space.s5))
            .innerRing(Palette.fill2, in: .rounded(Space.s5))
            caption("On your board")
            // The board is one column at the largest text sizes.
            tile(model, color: color).frame(maxWidth: textSize.isAccessibilitySize ? .infinity : 220)
        }
    }

    private func caption(_ words: String, isFirst: Bool = false) -> some View {
        Text(verbatim: words).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
            .padding(EdgeInsets(top: isFirst ? Space.s1 : Space.s2, leading: Space.s1, bottom: 0, trailing: Space.s1))
    }

    /// The one tap at the row's end, drawn and never pressed.
    private func action(_ words: String) -> TrackerRowAction? {
        if words.isEmpty { return nil }
        guard words == "Done" else { return TrackerRowAction(text: words, kind: .tint, target: .perform {}) }
        var done = TrackerRowAction(label: words, icon: .check, kind: .toggle, target: .perform {})
        done.iconSize = 18
        return done
    }

    // MARK: - On the board

    @ViewBuilder private func tile(_ model: PreviewModel, color: TrackerLabel) -> some View {
        if let own = live?.tile {
            Tile(
                color: color, title: model.name, offProfile: offProfile, meta: some(own.metaShort) ?? some(own.meta), value: some(own.value),
                unit: some(own.unit), valueSize: .sm, note: some(own.deskNote ?? own.note), caption: some(own.caption)
            ) { PreviewTileChart(chart: own.chart, viewer: store.unitsViewer, locale: clock.locale) }
        } else if let auto {
            Tile(
                color: color, title: model.name, offProfile: offProfile, value: some(auto.value), unit: some(auto.unit), valueSize: .sm,
                note: some(auto.note)
            ) { MiniBars(values: auto.values, height: 36, label: auto.summary) }
        } else {
            Tile(
                color: color, title: model.name, offProfile: offProfile, value: some(model.tile.value), unit: some(model.tile.unit),
                valueSize: .sm, note: model.tile.note.flatMap(some)
            ) { stand(in: model.tile) }
        }
    }

    private func some(_ text: String) -> String? { text.isEmpty ? nil : text }

    /// The tile's chart before there is anything to draw.
    @ViewBuilder private func stand(in tile: PreviewModel.BoardTile) -> some View {
        let week = [Double?](repeating: nil, count: 7)
        switch tile.chart {
        case .bars: MiniBars(values: week, height: 36, label: "No entries yet")
        case .ring: Ring(value: 0, max: tile.max ?? 1, size: 64)
        case .boxes: DayBoxes(days: [DayBoxState](repeating: .future, count: 7), label: "No days yet")
        case .line: MiniLine(values: week, height: 40, label: "No ratings yet")
        case .session: TileSession(when: nil, rows: ["No rows yet"])
        case .steps:
            let steps = tile.steps ?? 0, drawn = min(14, max(1, steps)), done = min(drawn, tile.done ?? 0)
            DayBoxes(
                days: (0 ..< drawn).map { $0 < done ? .done : .todo }, label: "\(done) of \(steps) steps done", noun: "steps")
        case .quote, .none: EmptyView()
        }
    }
}

/// A tile's own chart, at the size the rail has for it.
private struct PreviewTileChart: View {
    let chart: TileChart?
    let viewer: UnitsViewer
    let locale: Locale

    var body: some View {
        switch chart {
        case .bars(let week):
            MiniBars(
                values: week.values, longLabels: week.longLabels, todayIndex: week.todayIndex, pending: week.pending, height: 36,
                label: week.label)
        case .ring(let value, let max, let label): Ring(value: value, max: max, size: 64, label: label)
        case .boxes(let days): DayBoxes(days: days, size: .sm)
        case .steps(let steps, let columns): DayBoxes(days: steps, columns: columns, size: .sm, noun: "steps")
        case .line(let week):
            MiniLine(
                values: week.values, longLabels: week.longLabels, todayIndex: week.todayIndex, min: week.min, max: week.max,
                pending: week.pending, baseline: week.baseline, height: 40, label: week.label)
        case .trend(let values, let format, let label):
            let viewer = viewer, locale = locale
            TrendLine(values: values, label: label, format: { format.text($0, viewer: viewer, locale: locale) })
        case .split(let segments, let label): HBar(segments: segments, label: label)
        case .session(let when, let rows, let route):
            if let route {
                RouteFigureView(polyline: route.polyline, label: route.label, size: .md, tone: .tint)
            } else {
                TileSession(when: when, rows: rows)
            }
        case .quote(let text, let when): TileQuote(text: text, when: when)
        case nil: EmptyView()
        }
    }
}

// MARK: - In the check-in

/// The check-in's card, small. D8 draws it alone, with its "Preview" badge.
struct PreviewCheckinCard: View {
    private let model: PreviewModel
    private let glyph: GlyphSubject?
    private let hasBadge: Bool
    @ScaledMetric(relativeTo: .subheadline) private var disc: CGFloat = 30
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameter glyph: What its icon reads: the tracker, or the draft as it
    ///   would save, never its kind alone.
    init(model: PreviewModel, glyph: GlyphSubject?, hasBadge: Bool = false) {
        self.model = model
        self.glyph = glyph
        self.hasBadge = hasBadge
    }

    var body: some View {
        let label = TrackerLabels.colorIdOf(model.color), colors = label.palette
        VStack(alignment: .leading, spacing: Space.s3) {
            // The largest text has room for the name alone beside the icon.
            let head = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s2)) : AnyLayout(HStackLayout(spacing: Space.s2))
            head {
                HStack(spacing: Space.s2) {
                    TrackerGlyphView(tracker: glyph, kind: model.card.kind.rawValue, size: 16, relativeTo: .subheadline)
                        .frame(width: disc, height: disc)
                        // White under the emoji, as the check-in card it previews (D-37).
                        .background(Palette.white, in: .circle)
                    Text(verbatim: model.name).type(.secondary, weight: .bold).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if hasBadge {
                    Text("Preview").type(.micro, weight: .heavy).lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 10)
                        .frame(minHeight: 24)
                        .background(Palette.onSolidWash2, in: .capsule)
                }
            }
            Text(verbatim: model.question).type(layout == .desktop ? .sheet : .sheetTitleWithIcon)
                .fixedSize(horizontal: false, vertical: true)
            PreviewCardInput(card: model.card)
        }
        .foregroundStyle(colors.onSolid)
        .padding(EdgeInsets(top: 18, leading: Space.s5, bottom: 18, trailing: Space.s5))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.solid, in: .rounded(28))
        .solidRing(in: RoundedRectangle.rounded(28))
        .surfaceTone(.solid)
        .trackerLabel(label)
    }
}

/// The answer's place on the small card.
private struct PreviewCardInput: View {
    let card: PreviewModel.Card
    @Environment(\.trackerLabel) private var label
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        switch card.kind {
        case .amount, .count:
            if textSize.isAccessibilitySize {
                FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) {
                    figure
                    if !card.picks.isEmpty { chips(card.picks) }
                }
            } else {
                HStack(alignment: .bottom, spacing: Space.s2) {
                    figure.layoutPriority(1)
                    Spacer(minLength: 0)
                    if !card.picks.isEmpty { chips(card.picks) }
                }
            }
        case .yesno:
            // Half a phone's card can't hold the second at the largest text.
            let pair = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
            pair {
                ForEach(["Yes", "No, not today"], id: \.self) { answer in
                    chip(answer, height: 40).frame(maxWidth: .infinity)
                }
            }
        case .rating:
            HStack(spacing: 6) {
                ForEach(Array(card.words.enumerated()), id: \.offset) { _, word in
                    Text(verbatim: word).type(.micro, weight: .heavy).multilineTextAlignment(.center).lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .padding(EdgeInsets(top: 0, leading: 2, bottom: Space.s2, trailing: 2))
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .bottom)
                        .background(Palette.onSolidWash, in: .rounded(Radius.segment))
                }
            }
        case .time:
            HStack(alignment: .bottom, spacing: Space.s2) {
                figure.frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    ConceptIconView(.play, size: 14, relativeTo: .footnote)
                    Text("Start").type(.caption, weight: .heavy)
                }
                .foregroundStyle(label.palette.onWhite)
                .padding(.horizontal, Space.s3)
                .frame(minHeight: Size.chipH)
                .background(Palette.checkinOn, in: .rounded(Radius.segment))
            }
        case .note: note("Write a line")
        case .choice, .form, .game, .project:
            let items = card.kind == .choice ? card.picks : card.rows
            if items.isEmpty {
                note(SettingsWords.emptyCard(card.kind) ?? "")
            } else {
                chips(items.map { $0.isEmpty ? "…" : $0 })
            }
        case .auto: EmptyView()
        }
    }

    private var figure: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
            Text(verbatim: card.value ?? "").type(.tileLG)
            if !card.unit.isEmpty { Text(verbatim: card.unit).type(.secondary, weight: .bold) }
        }
    }

    private func chips(_ words: [String]) -> some View {
        FlowLayout(spacing: 6, lineSpacing: 6) {
            ForEach(Array(words.enumerated()), id: \.offset) { _, word in chip(word, height: Size.chipH) }
        }
    }

    private func chip(_ word: String, height: CGFloat) -> some View {
        Text(verbatim: word).type(.caption, weight: .heavy).lineLimit(1)
            .padding(.horizontal, Space.s3)
            .frame(maxWidth: height == 40 ? .infinity : nil, minHeight: height)
            .background(Palette.onSolidWash, in: .rounded(Radius.segment))
    }

    private func note(_ words: String) -> some View {
        Text(verbatim: words).type(.caption, weight: .bold).foregroundStyle(label.palette.onSolidDim)
            .padding(.horizontal, Space.s3)
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .background(Palette.onSolidWash, in: .rounded(Radius.segment))
    }
}
