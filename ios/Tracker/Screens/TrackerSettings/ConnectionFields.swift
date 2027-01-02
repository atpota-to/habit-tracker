// "From another app": where a number tracker counts from, what it counts, the
// conditions and the date, the preview, and bringing in the past
// (docs/ios/port/12-screens-trackers.md §10.9; the web's
// `ConnectionFields.jsx`). A tracker's settings draw it over their own editor;
// New tracker draws `ConnectionDraftFields` over its draft, where a source
// also names the tracker.

import SwiftUI
import TrackerKit

struct ConnectionFields<Shape: View>: View {
    @Binding private var connection: ConnectionDraft
    private let onSource: (String) -> Void
    private let onMetric: (ConnectionMetric) -> Void
    private let scale: Int
    private let unit: String
    private let color: TrackerLabel
    private let standing: ConnectionPast
    private let past: (PreviewFacts?) -> ConnectionWords.PastOffer?
    private let onPast: (Bool) -> Void
    private let isLocked: Bool
    private let tries: Int
    private let headingLevel: Int
    private let onPreview: ((PreviewFacts?) -> Void)?
    private let shape: Shape
    @State private var form: ConnectionFormViewModel?
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(\.storeClock) private var clock
    @Environment(\.layoutMode) private var layout

    /// - Parameters:
    ///   - unit: What the preview's figures are in.
    ///   - past: What bringing in the past adds, once the preview has found it;
    ///     `nil` when there is nothing to offer.
    ///   - isLocked: It has counted, so where it counts from is fixed.
    ///   - tries: How many saves were stopped: what is missing is marked from
    ///     the first, and the source is shown at each while there is none.
    ///   - onPreview: The preview's figures once read, for New tracker's "How
    ///     it will look"; `nil` when there are none.
    ///   - shape: Under what it counts: the unit and the precision, when a save
    ///     sets them too.
    init(
        connection: Binding<ConnectionDraft>, onSource: @escaping (String) -> Void, onMetric: @escaping (ConnectionMetric) -> Void,
        scale: Int = 0, unit: String = "", color: TrackerLabel = .grey,
        standing: ConnectionPast = .init(), past: @escaping (PreviewFacts?) -> ConnectionWords.PastOffer?, onPast: @escaping (Bool) -> Void,
        isLocked: Bool = false, tries: Int = 0, headingLevel: Int = 2, onPreview: ((PreviewFacts?) -> Void)? = nil, @ViewBuilder shape: () -> Shape = { EmptyView() }
    ) {
        _connection = connection
        self.onSource = onSource
        self.onMetric = onMetric
        self.scale = scale
        self.unit = unit
        self.color = color
        self.standing = standing
        self.past = past
        self.onPast = onPast
        self.isLocked = isLocked
        self.tries = tries
        self.headingLevel = headingLevel
        self.onPreview = onPreview
        self.shape = shape()
    }

    var body: some View {
        let collection = connection.collection ?? "", source = ConnectionForm.sourceOf(collection)
        VStack(alignment: .leading, spacing: Space.s6) {
            if let form {
                if isLocked {
                    FixedSource(name: source.name)
                } else {
                    SourcePicker(form: form, connection: $connection, tries: tries, onSource: onSource)
                }
                if Connections.looksLikeNsid(JSText.trim(collection)), ConnectionForm.typedError(collection).isEmpty {
                    MetricPicker(form: form, connection: $connection, source: source, tried: tries > 0, onMetric: onMetric)
                    shape
                    RefineFields(form: form, connection: $connection, source: source, tried: tries > 0, headingLevel: headingLevel)
                    ConnectionPreviewPanel(
                        form: form, connection: connection, source: source, unit: unit, color: color, standing: standing, headingLevel: headingLevel)
                    if let offer = past(form.state.preview.facts) {
                        Toggle(isOn: Binding { offer.isOn } set: { onPast($0) }) { CheckboxLabel(offer.label, description: offer.detail) }
                            .toggleStyle(.conceptCheckbox)
                            .disabled(!offer.isEnabled)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            if let form {
                form.resume()
                onPreview?(facts)
            } else {
                form = ConnectionFormViewModel(store: store, clock: clock)
                read()
            }
        }
        .onChange(of: reading) { read() }
        .onChange(of: facts) { _, facts in onPreview?(facts) }
        .onDisappear {
            form?.stop()
            onPreview?(nil)
        }
    }

    /// What the reads depend on.
    private struct Reading: Hashable {
        let connection: ConnectionDraft
        let scale: Int
        let online: Bool
    }

    private var reading: Reading { Reading(connection: connection, scale: scale, online: sync.online) }
    private var facts: PreviewFacts? {
        guard let preview = form?.state.preview, preview.status == .ready else { return nil }
        return preview.facts
    }

    private func read() {
        form?.show(connection, scale: scale, connectedAt: standing.connectedAt, online: sync.online)
    }
}

/// What the tracker's stored connection has counted, for the preview to say
/// what a change counts again.
struct ConnectionPast: Hashable {
    var connectedAt: String?
    var backfilledAt: String?
    /// It counts differently from the stored one.
    var isChanged = false
    /// It counted days before, and is being connected again.
    var isCounted = false
}

/// The same form over New tracker's draft: what the account's other apps hold
/// that is recent comes first (D-45), a source names the tracker and its unit
/// until they are typed, and bringing in the past waits for the record.
struct ConnectionDraftFields: View {
    @Binding var draft: TrackerDraft
    var tries = 0
    var headingLevel = 2
    var onPreview: ((PreviewFacts?) -> Void)?
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        SuggestedSources(draft: $draft)
        ConnectionFields(
            connection: Binding { ConnectionForm.editableConnection(draft.connection) } set: { draft.connection = $0.config },
            onSource: { draft = ConnectionForm.withSource(draft, $0) },
            onMetric: { draft = ConnectionForm.withMetric(draft, $0) },
            scale: draft.config.scale ?? 0, unit: draft.config.unit ?? "", color: TrackerLabels.colorIdOf(draft.color),
            past: { ConnectionWords.bringInPast($0, isOn: draft.connectionBackfill, online: sync.online) },
            onPast: { draft.connectionBackfill = $0 }, tries: tries, headingLevel: headingLevel, onPreview: onPreview)
    }
}

/// "From your other apps": the suggestions first run offers
/// (`AppSuggestionsModel`), each a card with its figure. A press fills the form
/// under it with the source and its conditions, and the name, the unit and the
/// emoji where none was given; Books and Films turn the draft to their own
/// kind, whose page and sheet they need. Nothing where nothing is suggested.
private struct SuggestedSources: View {
    @Binding var draft: TrackerDraft
    @State private var apps: AppSuggestionsModel?
    @State private var showsAll = false
    /// The one pressed before: what it filled in makes way for the next one's.
    @State private var last: FirstRunIdea?
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        let suggestions = apps?.suggestions ?? []
        let current = suggestions.first { AppSuggestions.matches(draft, $0) }
        let (shown, hidden) = AppSuggestions.shown(suggestions, all: showsAll, picked: current.map { [$0.id] } ?? [])
        VStack(alignment: .leading, spacing: Space.s2) {
            if !shown.isEmpty {
                ChoiceGroup(legend: AppSuggestions.title) {
                    ForEach(shown) { idea in
                        SuggestionCard(idea: idea, type: .radio, isOn: idea.id == current?.id) { pick(idea) }
                    }
                }
                if hidden > 0 {
                    Button(AppSuggestions.moreWords(hidden)) { showsAll = true }.buttonStyle(.concept(.text, size: .sm))
                }
            }
        }
        .onAppear {
            if apps == nil { apps = AppSuggestionsModel(store) }
            apps?.read(online: sync.online)
        }
        .onChange(of: sync.online) { _, online in apps?.read(online: online) }
        .onDisappear { apps?.stop() }
    }

    private func pick(_ idea: FirstRunIdea) {
        let before = last
        last = idea
        if let kind = idea.suggestion?.library.flatMap({ KindID(rawValue: $0.rawValue) }) {
            draft = TrackerForm.pickKind(draft, kind, viewer: store.unitsViewer)
        } else if let filled = AppSuggestions.draft(draft, with: idea, before: before) {
            draft = filled
        }
    }
}

// MARK: - Where it counts from

private struct FixedSource: View {
    let name: String

    var body: some View {
        FormTight {
            ReadRow(title: ConnectionWords.source, value: name)
            LockLine(ConnectionWords.sourceFixed)
        }
    }
}

private struct SourcePicker: View {
    let form: ConnectionFormViewModel
    @Binding var connection: ConnectionDraft
    let tries: Int
    let onSource: (String) -> Void
    @State private var state: SourcePickerState
    @FocusState private var isNaming: Bool
    @AccessibilityFocusState private var isAtMissing: Bool
    @Environment(\.formScroll) private var scroll
    @Environment(\.layoutMode) private var layout

    init(form: ConnectionFormViewModel, connection: Binding<ConnectionDraft>, tries: Int, onSource: @escaping (String) -> Void) {
        self.form = form
        _connection = connection
        self.tries = tries
        self.onSource = onSource
        _state = State(initialValue: SourcePickerState(collection: connection.wrappedValue.collection))
    }

    private static let id = "connection-source"

    var body: some View {
        let list = state.shown(form.state.repo, collection: connection.collection, tried: tries > 0), isTyped = list.chosen == .typed
        ChoiceGroup(legend: ConnectionWords.source) {
            FormNote(ConnectionForm.honesty).frame(maxWidth: .infinity, alignment: .leading)
            if list.isMissing {
                FormError(ConnectionWords.pickSource)
                    .accessibilityFocused($isAtMissing)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if list.offersSearch {
                ConceptSearchField(label: ConnectionWords.search, text: $state.query, prompt: ConnectionWords.searchExample, size: .sm)
            }
            if list.isLoading {
                LoadingRegion(label: ConnectionWords.readingSources) {
                    SkeletonRow()
                    SkeletonRow()
                }
            }
            if let note = list.note {
                if list.retries {
                    FlowLayout(spacing: Space.s3, lineSpacing: Space.s2) {
                        FormError(note)
                        Button(MissingRecord.tryAgain, action: form.retryRepo).buttonStyle(.concept(.secondary, size: .sm))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    FormNote(note).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let none = list.noMatch { FormNote(none).frame(maxWidth: .infinity, alignment: .leading).saysOnAppear(none) }
            ForEach(list.cards) { choice in
                ConnectionCard(
                    title: choice.title, description: choice.description.isEmpty ? nil : choice.description, icon: Self.icon(choice.value),
                    isOn: list.chosen == .source(choice.value)
                ) {
                    if let collection = state.pick(.source(choice.value)) { onSource(collection) }
                }
            }
            if let all = list.more { more(all) { state.showAll() } }
            if list.isFolded { more(ConnectionWords.chooseAnother) { state.chooseAnother() } }
            if list.offersTyped {
                ConnectionCard(
                    title: ConnectionWords.typedTitle, description: ConnectionWords.typedDetail, icon: .edit, isOn: isTyped,
                    action: {
                        _ = state.pick(.typed)
                        isNaming = true
                    }
                ) {
                    ConceptField(
                        label: ConnectionWords.typedLabel, text: Binding { connection.collection ?? "" } set: { onSource(state.typed($0)) },
                        prompt: ConnectionWords.typedExample, hint: ConnectionWords.typedHint, error: list.typedError, kind: .url, focus: $isNaming)
                }
            }
        }
        .id(Self.id)
        .onChange(of: isNaming) { _, isNaming in if !isNaming, isTyped { state.leftField() } }
        .onChange(of: tries) {
            guard tries > 0, JSText.trim(connection.collection ?? "").isEmpty else { return }
            scroll?.reveal(Self.id)
            if isTyped { isNaming = true } else { isAtMissing = true }
        }
    }

    private func more(_ label: String, action: @escaping () -> Void) -> some View {
        Button(label, action: action)
            .buttonStyle(.concept(.text, size: .sm))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func icon(_ collection: String) -> ConceptIcon {
        switch collection {
        case "app.bsky.feed.post": .bubble
        case "app.bsky.feed.like": .heart
        case "app.bsky.feed.repost": .share
        case "app.bsky.graph.follow": .people
        case "fm.teal.feed.play", "fm.teal.alpha.feed.play": .play
        default: .plug
        }
    }
}

/// A choice of the form. On the iPad's canvas a sunken card barely shows: it is
/// the surface, with a line round it.
private struct ConnectionCard<Settings: View>: View {
    let title: String
    let description: String?
    var icon: ConceptIcon?
    let isOn: Bool
    let action: () -> Void
    @ViewBuilder var settings: Settings
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let isRaised = layout == .desktop
        ChoiceCard(title: title, description: description, icon: icon, outline: isRaised, isOn: isOn, action: action) { settings }
            .background(isRaised ? Palette.surface : .clear, in: .rounded(Radius.choice))
    }
}

extension ConnectionCard where Settings == EmptyView {
    init(title: String, description: String?, icon: ConceptIcon? = nil, isOn: Bool, action: @escaping () -> Void) {
        self.init(title: title, description: description, icon: icon, isOn: isOn, action: action) { EmptyView() }
    }
}

// MARK: - A field of its records

/// A dot path into a record, with the ones a sample found to pick from.
private struct PathField: View {
    let label: String
    @Binding var path: String
    let prompt: String
    var hint: String?
    var error: String?
    let form: ConnectionFormViewModel
    let source: KnownSource
    var focus: FocusState<Bool>.Binding?

    var body: some View {
        let sample = form.state.sample
        ConceptField(
            label: label, text: $path, prompt: prompt, hint: hint, error: error, kind: .url,
            trailing: {
                if sample.status == .ready, !sample.fields.isEmpty {
                    MoreMenu(
                        label: ConnectionWords.fields(source), icon: .chevronDown,
                        items: sample.fields.map { field in MenuItem(title: field.path) { path = field.path } })
                }
            }, focus: focus)
    }
}

/// "Suggest fields", then what it found, to pick from.
private struct Suggestions: View {
    let form: ConnectionFormViewModel
    let source: KnownSource
    let options: [FieldChoice]
    let value: String
    let label: String
    let none: String
    var onCard = false
    let onPick: (String) -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let sample = form.state.sample, online = form.state.online
        if sample.status == .ready {
            if options.isEmpty {
                FormNote(none)
            } else {
                VStack(alignment: .leading, spacing: Space.s2) {
                    MiniLabel(label).accessibilityHidden(true)
                    PickGroup(
                        label: label, options: options.map { PickOption(value: $0.value, title: $0.label, sub: $0.sub) },
                        selection: value, onChange: onPick, onCard: onCard, columns: textSize.isAccessibilitySize ? 1 : 2)
                }
                .trackerLabel(.grey)
            }
        } else {
            FlowLayout(spacing: Space.s3, lineSpacing: Space.s2) {
                Button(ConnectionWords.suggest, action: form.suggest)
                    .buttonStyle(
                        .concept(
                            .secondary, size: .sm, icon: .search, busy: sample.status == .loading,
                            busyLabel: ConnectionWords.suggesting(source)))
                    .disabled(!online)
                if !online { FormNote(ConnectionWords.suggestOffline) }
                if sample.status == .failed { FormError(ConnectionWords.suggestFailed(source)) }
            }
        }
    }
}

// MARK: - What it counts

private struct MetricPicker: View {
    let form: ConnectionFormViewModel
    @Binding var connection: ConnectionDraft
    let source: KnownSource
    let tried: Bool
    let onMetric: (ConnectionMetric) -> Void

    var body: some View {
        ChoiceGroup(legend: ConnectionWords.counts) {
            ForEach(ConnectionForm.metricOptions(source)) { option in
                let isOn = option.value == connection.metric
                ConnectionCard(title: option.title, description: option.description, isOn: isOn, action: { onMetric(option.value) }) {
                    if isOn, ConnectionForm.needsField(option.value) { field(option.value) }
                }
            }
        }
    }

    private func field(_ metric: ConnectionMetric) -> some View {
        let path = connection.field ?? ""
        return VStack(alignment: .leading, spacing: Space.s3) {
            PathField(
                label: ConnectionWords.field,
                path: Binding { connection.field ?? "" } set: { connection.field = $0 },
                prompt: ConnectionWords.fieldExample(metric, source),
                hint: ConnectionWords.fieldHint, error: ConnectionWords.fieldError(path, tried: tried),
                form: form, source: source)
            Suggestions(
                form: form, source: source, options: ConnectionForm.fieldChoices(form.state.sample.fields, metric), value: path,
                label: ConnectionWords.fields(source), none: ConnectionWords.noFields(metric, source),
                onCard: true, onPick: { connection.field = $0 })
        }
    }
}

// MARK: - Conditions and dates

private struct RefineFields: View {
    let form: ConnectionFormViewModel
    @Binding var connection: ConnectionDraft
    let source: KnownSource
    let tried: Bool
    let headingLevel: Int
    @State private var isOpen: Bool
    @State private var added: String?
    @AccessibilityFocusState private var isAtAdd: Bool

    init(form: ConnectionFormViewModel, connection: Binding<ConnectionDraft>, source: KnownSource, tried: Bool, headingLevel: Int) {
        self.form = form
        _connection = connection
        self.source = source
        self.tried = tried
        self.headingLevel = headingLevel
        _isOpen = State(initialValue: ConnectionWords.opensRefined(connection.wrappedValue))
    }

    var body: some View {
        let filters = connection.filters, usual = ConnectionWords.usualDate(source)
        let hasError = ConnectionWords.mustRefine(connection, tried: tried)
        ConceptDisclosure(
            title: ConnectionWords.refine, meta: ConnectionForm.refineMeta(connection, source), headingLevel: headingLevel,
            isExpanded: Binding { isOpen || hasError } set: { isOpen = $0 }
        ) {
            VStack(alignment: .leading, spacing: Space.s4) {
                FormTight {
                    PartTitle(ConnectionWords.onlyWhen(source), headingLevel: headingLevel + 1)
                    ForEach(Array(filters.enumerated()), id: \.element.id) { index, condition in
                        ConditionCard(
                            condition: condition, index: index, connection: $connection, form: form, source: source, tried: tried,
                            takesFocus: condition.id == added, headingLevel: headingLevel + 2
                        ) { isAtAdd = true }
                    }
                    if let note = ConnectionWords.conditionsNote(filters.count, source) { FormNote(note) }
                    AddRowButton(label: ConnectionWords.addCondition) {
                        let next = ConnectionForm.addCondition(connection)
                        added = next.filters.last?.id
                        connection = next
                    }
                    .accessibilityFocused($isAtAdd)
                }
                PathField(
                    label: ConnectionWords.date, path: Binding { connection.dateField ?? "" } set: { connection.dateField = $0 }, prompt: usual,
                    hint: ConnectionWords.dateHint(source), form: form, source: source)
                Suggestions(
                    form: form, source: source, options: ConnectionForm.dateChoices(form.state.sample.fields),
                    value: connection.dateField.flatMap { $0.isEmpty ? nil : $0 } ?? usual, label: ConnectionWords.dates(source),
                    none: ConnectionWords.noDates(source), onPick: { connection.dateField = $0 })
            }
            .padding(.top, Space.s2)
        }
    }
}

private struct ConditionCard: View {
    let condition: ConditionRow
    let index: Int
    @Binding var connection: ConnectionDraft
    let form: ConnectionFormViewModel
    let source: KnownSource
    let tried: Bool
    let takesFocus: Bool
    let headingLevel: Int
    let onRemoved: () -> Void
    @FocusState private var isAtPath: Bool

    var body: some View {
        let errors = ConnectionWords.conditionErrors(condition, tried: tried), edited = $connection.filters.row(condition)
        ItemCard(title: ConnectionWords.condition(index), headingLevel: headingLevel) {
            PathField(
                label: ConnectionWords.conditionField, path: edited.path, prompt: ConnectionWords.conditionFieldExample, error: errors.field,
                form: form, source: source, focus: $isAtPath)
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(ConnectionWords.conditionTest).accessibilityHidden(true)
                SelectMenu(
                    label: ConnectionWords.conditionTest, look: .field, options: ConnectionFilterOp.allCases.map { SelectItem(value: $0, title: $0.label) },
                    selection: edited.op)
            }
            if condition.op.needsValue {
                let more = ConnectionForm.moreValuesWords(condition)
                ConceptField(
                    label: ConnectionWords.conditionValue,
                    text: Binding { edited.wrappedValue.equals ?? "" } set: { edited.wrappedValue.equals = $0 },
                    prompt: ConnectionWords.conditionValueExample, hint: more.isEmpty ? nil : more, error: errors.value, kind: .url)
            }
        } actions: {
            Button("Remove") {
                connection = ConnectionForm.removeCondition(connection, id: condition.id)
                onRemoved()
            }
            .buttonStyle(.concept(.text, size: .sm))
            .accessibilityLabel(Text(verbatim: ConnectionWords.removeCondition(index)))
        }
        .onAppear { if takesFocus { isAtPath = true } }
    }
}

/// A heading over a part of the form, where a legend would be.
private struct PartTitle: View {
    let text: String
    let headingLevel: Int

    init(_ text: String, headingLevel: Int) {
        self.text = text
        self.headingLevel = headingLevel
    }

    var body: some View {
        Text(verbatim: text).type(.secondary, weight: .heavy, face: .display).foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.s1)
            .heading(min(6, headingLevel))
    }
}

// MARK: - The preview

private struct ConnectionPreviewPanel: View {
    let form: ConnectionFormViewModel
    let connection: ConnectionDraft
    let source: KnownSource
    let unit: String
    let color: TrackerLabel
    let standing: ConnectionPast
    let headingLevel: Int
    @Environment(\.storeClock) private var clock
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let preview = form.state.preview
        if preview.status != .idle {
            let isRaised = layout == .desktop
            VStack(alignment: .leading, spacing: Space.s3) {
                PartTitle(ConnectionWords.preview, headingLevel: headingLevel).padding(.horizontal, -Space.s1).padding(.bottom, -Space.s1)
                switch preview.status {
                case .offline: line(ConnectionWords.previewOffline)
                case .failed:
                    FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) {
                        FormError(ConnectionWords.previewFailed(source))
                        Button(MissingRecord.tryAgain, action: form.retryPreview).buttonStyle(.concept(.secondary, size: .sm))
                    }
                case .loading where preview.facts == nil: waiting
                default: EmptyView()
                }
                if let facts = preview.facts { figures(facts) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.s4)
            .background(isRaised ? Palette.surface : Palette.sunken, in: .rounded(Radius.card))
            .innerRing(isRaised ? Palette.line : .clear, in: .rounded(Radius.card))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: ConnectionWords.preview))
        }
    }

    private var waiting: some View {
        LoadingRegion(label: ConnectionWords.previewReading(source)) {
            VStack(alignment: .leading, spacing: Space.s3) {
                SkeletonText(lines: 2, widths: [.share(0.7), .share(0.45)])
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array([40, 70, 30, 90, 55, 20, 65].enumerated()), id: \.offset) { _, share in
                        SkeletonBlock(height: 48 * CGFloat(share) / 100, radius: 6)
                    }
                }
                .frame(height: 48, alignment: .bottom)
            }
        }
    }

    @ViewBuilder private func figures(_ facts: PreviewFacts) -> some View {
        let words = ConnectionForm.previewWords(
            facts, connection: connection, unit: unit, connectedAt: standing.connectedAt, backfilledAt: standing.backfilledAt,
            changed: standing.isChanged, counted: standing.isCounted, cal: clock.cal, locale: clock.locale)
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: words.headline).type(.section, weight: .heavy).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !words.today.isEmpty { line(words.today) }
        }
        .accessibilityElement(children: .combine)
        .onChange(of: words.headline + " " + words.today, initial: true) { _, said in AccessibilityNotification.Announcement(said).post() }
        if !words.empty {
            let dates = Dates(cal: clock.cal, words: DateWords(locale: clock.locale, cal: clock.cal))
            VStack(alignment: .leading, spacing: Space.s1) {
                Text(verbatim: ConnectionWords.lastWeek).type(.caption, weight: .bold).foregroundStyle(Palette.dim).accessibilityHidden(true)
                MiniBars(
                    values: facts.last7, labels: facts.dates.map { day in dates.parseDayKey(day).map { letter($0) } ?? "" }, todayIndex: 6,
                    height: 48, tone: .tint,
                    label: ConnectionForm.last7Label(
                        facts, dayName: { dates.dayName($0) }, connection: connection, unit: unit, locale: clock.locale))
            }
            .trackerLabel(color)
        }
        if !words.past.isEmpty { FormNote(words.past).padding(.horizontal, -Space.s1) }
        if !words.capped.isEmpty { FormNote(words.capped).padding(.horizontal, -Space.s1) }
    }

    private func letter(_ day: Date) -> String { ["S", "M", "T", "W", "T", "F", "S"][clock.cal.parts(of: day).weekday0] }

    private func line(_ text: String) -> some View {
        Text(verbatim: text).type(.secondary, weight: .semibold).foregroundStyle(Palette.ink3).fixedSize(horizontal: false, vertical: true)
    }
}
