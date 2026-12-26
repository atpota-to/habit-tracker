// A tracker's metrics in its settings (docs/ios/port/12-screens-trackers.md
// §10.6.1; the web's `MetricsEditor.jsx`): the figures it works out from its
// own entries, each with an optional target. A row per metric with its reading
// now, Move up and Move down; open, its name, what it counts, how and over
// what, and its target. The edits wait for the page's one Save.
//
// What a row offers is `MetricRow`'s and what an edit does `MetricForm`'s.

import SwiftUI
import TrackerKit

struct MetricsEditor: View {
    @Binding var metrics: [MetricDef]
    /// The tracker as Save would leave it.
    let spec: TrackerRef
    /// Its own entries; nil while they load.
    let entries: [EntryRef]?
    var headingLevel = 3
    /// The rows that are open, by `MetricRow.ids`.
    @State private var open: Set<String> = []
    @State private var said = ""
    @FocusState private var naming: String?
    @AccessibilityFocusState private var spoken: String?
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.storeClock) private var clock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// What VoiceOver goes to once the last metric is removed.
    private static let add = "add a metric"

    var body: some View {
        MinuteClock { now in
            FormTight {
                if !metrics.isEmpty { list(now) }
                if metrics.count >= TrackerMetrics.maxMetrics {
                    FormNote(MetricRow.most)
                } else if !TrackerMetrics.metricOptions(spec).isEmpty {
                    AddRowButton(label: "Add a metric", action: add).accessibilityFocused($spoken, equals: Self.add)
                }
            }
        }
        .announces(said)
    }

    private var system: UnitSystem { store.unitsViewer.system }

    private var form: MetricForm {
        MetricForm(core: TrackerMetrics(cal: clock.cal, locale: clock.locale, words: DateWords(locale: clock.locale, cal: clock.cal)))
    }

    // MARK: The rows

    private func list(_ now: Date) -> some View {
        let ids = MetricRow.ids(metrics), form = form
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(zip(ids, metrics).enumerated()), id: \.element.0) { index, item in
                let (id, metric) = item, row = MetricRow(metric, spec: spec, system: system), isOpen = open.contains(id)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: Space.s1) {
                        ConceptDisclosure(
                            title: row.name, meta: meta(form.metricRowMeta(spec, entries: entries, metric, now: now, system: system)),
                            headingLevel: headingLevel, look: .editor,
                            isExpanded: Binding { isOpen } set: { if $0 { open.insert(id) } else { open.remove(id) } }
                        )
                        .accessibilityFocused($spoken, equals: id)
                        moves(row, at: index)
                    }
                    if isOpen {
                        MetricFields(row: row, label: label(of: id), naming: $naming, id: id) { change in
                            edit(id, change)
                        } onDirection: { direction in
                            turn(id, direction, now: now)
                        } onAmount: { amount in
                            edit(id) { form.setMetricTarget(spec, $0, direction: nil, display: .double(amount), system: system) }
                        } onRemove: { remove(id) }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Metrics"))
    }

    private func meta(_ words: String) -> String? { words.isEmpty ? nil : words }

    private func moves(_ row: MetricRow, at index: Int) -> some View {
        HStack(spacing: Space.s1) {
            IconButton(label: "Move \(row.name) up", icon: .chevronDown, variant: .bare) { move(index, by: -1) }
                .rotationEffect(.degrees(180))
                .disabled(index == 0)
            IconButton(label: "Move \(row.name) down", icon: .chevronDown, variant: .bare) { move(index, by: 1) }
                .disabled(index == metrics.count - 1)
        }
        .padding(.top, max(0, (Size.disclosureRowH - Size.target) / 2))
    }

    // MARK: What a press does

    /// A metric's name as it is now, for the field it is typed in.
    private func label(of id: String) -> Binding<String> {
        Binding { zip(MetricRow.ids(metrics), metrics).first { $0.0 == id }?.1.raw["label"]?.stringValue ?? "" } set: { label in
            edit(id) { MetricForm.editMetric(spec, $0, .label(label)) }
        }
    }

    private func edit(_ id: String, _ change: (MetricDef) -> MetricDef) {
        guard let index = MetricRow.ids(metrics).firstIndex(of: id) else { return }
        let next = change(metrics[index])
        if next != metrics[index] { metrics[index] = next }
    }

    /// The target's direction: none takes it off, the first one starts from
    /// the figure now.
    private func turn(_ id: String, _ direction: MetricTargetDirection, now: Date) {
        edit(id) { metric in
            let held = MetricForm.targetOf(spec, metric, system: system).direction
            guard direction != held else { return metric }
            if GoalDirection(rawValue: held.rawValue) == nil, let aim = GoalDirection(rawValue: direction.rawValue) {
                return form.startTarget(spec, entries: entries, metric, direction: aim, now: now, system: system)
            }
            return form.setMetricTarget(spec, metric, direction: direction, display: nil, system: system)
        }
    }

    private func add() {
        guard let added = form.addMetric(spec, metrics, entries: entries, now: clock.now(), viewer: store.unitsViewer) else { return }
        metrics = added.metrics
        guard let id = MetricRow.ids(added.metrics).last else { return }
        open.insert(id)
        // The field is there once the row is drawn.
        Task { naming = id }
    }

    private func move(_ index: Int, by delta: Int) {
        let to = index + delta
        guard metrics.indices.contains(to) else { return }
        said = MetricRow(metrics[index], spec: spec, system: system).movedWords(to: to, of: metrics.count)
        withAnimation(Motion.quick.unless(reduceMotion)) { metrics = MetricForm.moveMetric(metrics, index: index, delta: delta) }
    }

    private func remove(_ id: String) {
        guard let index = MetricRow.ids(metrics).firstIndex(of: id) else { return }
        let words = MetricRow(metrics[index], spec: spec, system: system).removedWords
        let removal = MetricForm.removeMetric(metrics, index: index)
        guard let removed = removal.removed else { return }
        metrics = removal.metrics
        let left = MetricRow.ids(metrics)
        spoken = left.indices.contains(index) ? left[index] : Self.add
        let metrics = $metrics
        toasts.push(words, ttl: .seconds(6), action: ToastAction(label: "Undo") {
            metrics.wrappedValue = MetricForm.restoreMetric(metrics.wrappedValue, removed)
        })
    }
}

// MARK: - One metric's settings

private struct MetricFields: View {
    let row: MetricRow
    @Binding var label: String
    let naming: FocusState<String?>.Binding
    let id: String
    let onEdit: ((MetricDef) -> MetricDef) -> Void
    let onDirection: (MetricTargetDirection) -> Void
    let onAmount: (Double) -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            ConceptField(
                label: "Name", text: $label, prompt: TrackerMetrics.suggestedLabel(row.spec, row.metric), maxLength: MetricForm.labelMax
            )
            .focused(naming, equals: id)
            FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) {
                select("What it counts", row.counts) { .option($0) }
                if let category = row.category { select("Category", category) { .choice($0.isEmpty ? nil : $0) } }
                if let how = row.how { select("How", how) { .aggregation($0) } }
                select("Over", row.over) { .period($0) }
            }
            let privacy = MetricForm.metricPrivacyLine(row.spec, row.metric, name: row.name)
            if !privacy.isEmpty { FormNote(privacy) }
            if let target = row.target {
                FormGroup(label: "Target") {
                    Segmented(
                        kind: .radio, items: MetricRow.directions.map { SegmentItem(value: $0.value, title: $0.label) },
                        selection: target.direction.rawValue, onChange: { MetricTargetDirection(rawValue: $0).map(onDirection) },
                        label: "Target", surface: .sunken)
                }
                if let amount = target.amount { MetricAmount(amount: amount, onChange: onAmount) }
            }
            RemoveButton(name: row.name, action: onRemove)
        }
        .modifier(FieldsCard(name: row.name))
    }

    private func change(_ change: MetricChange) { onEdit { MetricForm.editMetric(row.spec, $0, change) } }

    private func select(_ label: String, _ choice: MetricRow.Choice, _ made: @escaping (String) -> MetricChange) -> some View {
        SelectMenu(
            label: label, lead: label, look: .outline, options: choice.options,
            selection: Binding { choice.value } set: { change(made($0)) })
    }
}

/// A target's amount: a time and a pace on two steppers, anything else on one.
private struct MetricAmount: View {
    let amount: MetricRow.Amount
    let onChange: (Double) -> Void
    @Environment(\.storeClock) private var clock

    var body: some View {
        switch amount {
        case .time(let pair, let most):
            HoursAndMinutes(
                label: "Amount", hours: pair.large, minutes: pair.small, most: most, leastHours: pair.largeMin, leastMinutes: pair.smallMin
            ) { hours, minutes in
                onChange(hours == pair.large ? pair.with(small: minutes) : pair.with(large: hours))
            }
        case .pace(let pair, let per):
            let name = "Pace per \(per)"
            VStack(alignment: .leading, spacing: Space.s2) {
                FieldLabel(name).accessibilityHidden(true)
                FormPair {
                    part("Minutes", name, pair.large, step: 1, range: pair.largeMin ... .infinity, unit: "m", nudge: "1 minute") { onChange(pair.with(large: $0)) }
                    part("Seconds", name, pair.small, step: MetricRow.Pair.smallStep, range: pair.smallMin ... MetricRow.Pair.smallMax, unit: "s", nudge: "5 seconds") {
                        onChange(pair.with(small: $0))
                    }
                }
            }
        case .figure(let value, let look, let signed):
            let locale = clock.locale, unit = look.unit(for: value)
            ConceptStepper(
                value: Binding { value } set: { onChange($0) }, step: look.step, decimals: look.decimals,
                // A temperature or an elevation goes below zero.
                range: (signed ? -.infinity : look.min) ... .infinity, unit: unit.isEmpty ? nil : unit, label: "Amount",
                lessLabel: look.less(locale: locale), moreLabel: look.more(locale: locale), format: { look.text($0, locale: locale) })
        }
    }

    private func part(
        _ title: String, _ name: String, _ value: Double, step: Double, range: ClosedRange<Double>, unit: String, nudge: String,
        set: @escaping (Double) -> Void
    ) -> some View {
        VStack(spacing: Space.s1) {
            MiniLabel(title).namesItsControl()
            ConceptStepper(
                value: Binding { value } set: { set($0) }, step: step, range: range, unit: unit, label: "\(name), \(title.lowercased())",
                lessLabel: "\(nudge) less", moreLabel: "\(nudge) more")
        }
        .frame(maxWidth: .infinity)
        .formShare(least: 140)
    }
}
