// Add a chart, or change one (docs/ios/port/12-screens-trackers.md §5.6;
// `ChartSheet.jsx`): the chart as it will look, then its tracker, its kind,
// what it reads and what it is called.

import SwiftUI
import TrackerKit

struct ChartSheet: View {
    let model: ChartSheetViewModel
    @Environment(AuthSession.self) private var auth

    var body: some View {
        SheetScaffold(title: model.state.title, description: ChartSheetState.description(model.dashboard), onClose: close) {
            if let empty = model.emptyWords { quiet(empty) } else { form }
        } footer: {
            foot
        }
    }

    private func close() { model.board.state.sheet.close() }

    // MARK: The form

    private var form: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            if let preview = model.preview {
                WidgetTileView(chart: preview)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(verbatim: "How the chart will look"))
            }
            sharing
            FormGroup(label: "Tracker") {
                SelectMenu(
                    label: "Tracker", options: items(ChartSheetState.trackerOptions(model.board.store.trackers)), selection: model.pick)
            }
            if let tracker = model.tracker {
                if model.refusal.isEmpty { choices(tracker) } else { refusal(tracker) }
            }
            if !model.state.error.isEmpty {
                let error = model.state.error
                reason(error).onAppear { AccessibilityNotification.Announcement(error).post() }
            }
        }
    }

    private func quiet(_ words: String) -> some View {
        Text(verbatim: words).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Why it can't be saved: ink with the alert icon, never red.
    private func reason(_ words: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            ConceptIconView(.alert, size: 16, relativeTo: .subheadline).padding(.top, 2)
            Text(verbatim: words).type(.secondary, weight: .bold).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Palette.ink)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func refusal(_ tracker: TrackerRef) -> some View {
        if FieldPrivacy.inSpace(tracker) {
            PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted), size: .md, tone: .ink) { Text(verbatim: model.refusal) }
        } else {
            reason(model.refusal)
        }
    }

    @ViewBuilder private func choices(_ tracker: TrackerRef) -> some View {
        let draft = model.draft
        FormGroup(label: "Chart") {
            radio("Chart", Dashboard.chartKinds(model.state.widget?.widget.type), \.type)
        }
        if tracker.substrate == .dataset {
            select("What the chart reads", lead: "Reads", Dashboard.sourceOptions(tracker), \.source)
        }
        if draft.type == .bar {
            FormGroup(label: "One bar for each") { radio("One bar for each", Dashboard.periods, \.period) }
            select("Each bar shows", lead: "Each bar shows", Dashboard.aggregations, \.aggregation)
        }
        if draft.type == .stat { select("The figure", lead: "Figure", Dashboard.statOptions(tracker), \.stat) }
        if draft.type != .stat, draft.type != .distribution { select("Over", lead: "Over", Dashboard.ranges, \.rangeDays) }
        if model.offersGoalLine {
            Toggle(isOn: model.binding(\.showGoal)) { CheckboxLabel("Show the goal line") }.toggleStyle(.conceptCheckbox)
        }
        ConceptField(
            label: "Name", note: "optional", text: model.binding(\.title), prompt: tracker.nameWord(or: "Chart"),
            maxLength: Dashboard.chartTitleMax)
            .submitLabel(.done)
    }

    private func radio<Value: Hashable>(
        _ label: String, _ options: [ChartOption<Value>], _ path: WritableKeyPath<ChartDraft, Value>
    ) -> some View {
        let value = model.binding(path)
        return Segmented(
            kind: .radio, items: options.map { SegmentItem(value: $0.id, title: $0.label) }, selection: value.wrappedValue,
            onChange: { value.wrappedValue = $0 }, label: label)
    }

    private func select<Value: Hashable>(
        _ label: String, lead: String, _ options: [ChartOption<Value>], _ path: WritableKeyPath<ChartDraft, Value>
    ) -> some View {
        SelectMenu(label: label, lead: lead, options: items(options), selection: model.binding(path))
    }

    private func items<Value: Hashable>(_ options: [ChartOption<Value>]) -> [SelectItem<Value>] {
        options.map { SelectItem(value: $0.id, title: $0.label) }
    }

    // MARK: Share to Bluesky

    @ViewBuilder private var sharing: some View {
        let (offer, post) = model.sharing(auth.session.map { ShareSession(did: $0.did, handle: $0.handle) })
        switch offer {
        case .hidden: EmptyView()
        case .locked(let words): quiet(words)
        case .ready, .held:
            let isHeld = offer == .held
            FlowLayout(spacing: Space.s3, lineSpacing: Space.s2) {
                Button("Share to Bluesky") {
                    if !isHeld, let post { model.board.share(post) }
                }
                .buttonStyle(.concept(.secondary, size: .sm, icon: .share, waits: isHeld))
                .accessibilityHint(Text(verbatim: isHeld ? ChartSheetState.saveFirst : ""))
                if isHeld { quiet(ChartSheetState.saveFirst).frame(minHeight: Size.target) }
            }
            .padding(.top, -Space.s2)
        }
    }

    // MARK: The foot

    @ViewBuilder private var foot: some View {
        if let widget = model.state.widget {
            Button("Remove") { model.board.remove(widget, from: model.dashboard, now: model.now) }.buttonStyle(.concept(.secondary))
            saveButton("Save", busy: "Saving")
        } else {
            Button("Cancel", action: close).buttonStyle(.concept(.secondary))
            // With nothing to chart, only the way out.
            if model.emptyWords == nil { saveButton("Add the chart", busy: "Adding") }
        }
    }

    private func saveButton(_ words: String, busy: String) -> some View {
        Button(words) { model.board.save(on: model.dashboard, now: model.now) }
            .buttonStyle(.concept(.primary, full: true, busy: model.state.busy, busyLabel: busy))
            .disabled(!model.isReady)
    }
}
