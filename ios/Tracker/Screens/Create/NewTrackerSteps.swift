// New tracker's four steps, and the one page that holds them all
// (docs/ios/port/12-screens-trackers.md §11.3 to §11.5; the web's `Steps.jsx`
// and `OnePage.jsx`; D7 to D10). `NewTrackerFlow` draws the frame round them;
// the fields are a tracker's settings' own.

import SwiftUI
import TrackerKit

struct NewTrackerStepView: View {
    let model: NewTrackerViewModel
    let step: NewTrackerStep
    let go: @MainActor (NewTrackerViewModel.Move) -> Void
    @Environment(\.layoutMode) private var layout

    var body: some View {
        Group {
            switch step {
            case .kind: KindStep(model: model, go: go)
            case .details: DetailsStep(model: model)
            case .goal: GoalStep(model: model)
            case .who: WhoStep(model: model)
            case .all: OnePage(model: model)
            }
        }
        .environment(\.leastChoiceColumns, layout == .phone ? 1 : 3)
    }
}

// MARK: - What kind

private struct KindStep: View {
    @Bindable var model: NewTrackerViewModel
    let go: @MainActor (NewTrackerViewModel.Move) -> Void
    @FocusState private var isSearching: Bool
    @Environment(\.searchFocus) private var searchFocus

    var body: some View {
        let search = model.search
        ConceptSearchField(
            label: IdeaSearch.label, text: $model.query, prompt: IdeaSearch.example, focus: $isSearching, onClear: { model.query = "" }
        )
        .shortcutSearch($isSearching)
        .submitLabel(.go)
        // Return starts the first idea, or shapes what found none, and never
        // submits the step. It goes by what is typed now: a quick hand's
        // Return comes before the page is drawn with its last letters.
        .onSubmit {
            let search = model.search
            if let first = search.ideas.first, let idea = model.idea(first) { go(.idea(idea.draft)) } else if search.isShown { model.shape(go) }
        }
        .submitScope()
        .shortcuts([Shortcut("/", "Search") { searchFocus() ? .handled : .ignored }])
        .onChange(of: search.said) { _, said in if !said.isEmpty { AccessibilityNotification.Announcement(said).post() } }
        .onChange(of: isSearching) { if isSearching { model.shaper?.prepare() } }
        if search.isShown { Ideas(model: model, search: search, go: go) }
        KindGrid(model: model)
        if let found = model.kindIdeas { KindIdeas(model: model, kind: found.kind, title: found.title, ideas: found.ideas, go: go) }
    }
}

/// An idea as a row: the tracker it makes, and what it starts as.
private struct IdeaRow: View {
    let model: NewTrackerViewModel
    let preset: OnboardingPreset
    var underKind = false
    let go: @MainActor (NewTrackerViewModel.Move) -> Void

    var body: some View {
        if let idea = model.idea(preset, underKind: underKind) {
            ListRow(title: preset.name, subtitle: idea.words.isEmpty ? nil : idea.words, target: .perform { go(.idea(idea.draft)) }) {
                RowIcon(
                    emoji: TrackerGlyph.emoji(for: TrackerGlyph.draftAsTracker(idea.draft)),
                    color: TrackerLabels.colorIdOf(preset.color), size: .s40)
            }
        }
    }
}

/// The ideas of the kind picked (D-60), under the kinds: each with the goal it
/// starts with, or with none what it is for. The first few, then the rest
/// behind one button; another kind starts from the first few again.
private struct KindIdeas: View {
    let model: NewTrackerViewModel
    let kind: KindID
    let title: String
    let ideas: [OnboardingPreset]
    let go: @MainActor (NewTrackerViewModel.Move) -> Void
    @State private var all: KindID?

    var body: some View {
        let isOpen = all == kind
        let shown = isOpen ? ideas : Array(ideas.prefix(TrackerForm.ideasShown))
        VStack(alignment: .leading, spacing: Space.s2) {
            Text(verbatim: title).type(.secondary, weight: .heavy, face: .display).heading(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.s1)
            ConceptList(label: title) {
                ForEach(shown, id: \.id) { preset in IdeaRow(model: model, preset: preset, underKind: true, go: go) }
            }
            if !isOpen, ideas.count > shown.count {
                Button(TrackerForm.moreIdeasWords(ideas.count - shown.count)) { all = kind }.buttonStyle(.concept(.text, size: .sm))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title))
    }
}

/// What the search found, each a whole draft to start from.
private struct Ideas: View {
    let model: NewTrackerViewModel
    let search: IdeaSearch
    let go: @MainActor (NewTrackerViewModel.Move) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text(verbatim: search.heading).type(.secondary, weight: .heavy, face: .display).heading(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.s1)
            if !search.ideas.isEmpty {
                ConceptList(label: "Ideas") {
                    ForEach(search.ideas, id: \.id) { preset in IdeaRow(model: model, preset: preset, go: go) }
                }
            }
            if let shaper = model.shaper, shaper.isOffered {
                ShapeItButton(model: shaper) { model.shape(go) }.padding(.top, Space.s1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: search.heading))
    }
}

/// The kinds as cards, From another app and From Apple Health across them, and
/// under them a workout's sport once that is chosen.
private struct KindGrid: View {
    let model: NewTrackerViewModel
    var legend = "Kind of tracker"
    @Environment(TrackerStore.self) private var store
    @AccessibilityFocusState private var isAtFirst: Bool
    @Environment(\.formScroll) private var scroll

    var body: some View {
        let kinds = TrackerForm.kinds, auto = TrackerForm.autoKind
        ChoiceGroup(legend: legend, hideLegend: true, selection: selection) {
            VStack(spacing: 10) {
                ChoiceGrid {
                    ForEach(kinds) { kind in
                        if kind.id == kinds.first?.id {
                            card(kind, .tile).accessibilityFocused($isAtFirst).id(FirstKind())
                        } else {
                            card(kind, .tile)
                        }
                    }
                }
                card(auto, .wide, outline: true)
                if store.healthIsAvailable { card(TrackerForm.healthKind, .wide, outline: true) }
            }
        }
        .accessibilityHint(Text(verbatim: model.state.hasDraft ? "" : model.reason))
        .onChange(of: model.stop) { _, stop in
            guard stop.missing == .kind else { return }
            scroll?.reveal(FirstKind())
            isAtFirst = true
        }
        if TrackerForm.pickedKind(model.draft) == .workout { SportGrid(model: model) }
    }

    private struct FirstKind: Hashable {}

    private var selection: Binding<KindID?> {
        Binding { TrackerForm.pickedKind(model.draft) } set: { if let kind = $0 { model.pickKind(kind) } }
    }

    private func card(_ kind: KindDef, _ layout: ChoiceLayout, outline: Bool = false) -> some View {
        ChoiceCard(
            value: kind.id, layout: layout, title: kind.title, description: kind.sub, icon: ConceptIcon(rawValue: kind.icon),
            outline: outline)
    }
}

/// A workout's sport: six words, each a row high. It comes in under the kinds,
/// so while none is chosen it is brought into view.
private struct SportGrid: View {
    let model: NewTrackerViewModel
    @AccessibilityFocusState private var isAtFirst: Bool
    @Environment(\.formScroll) private var scroll
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let sports = Workout.sports
        ChoiceGroup(legend: "Sport", layout: .grid, selection: selection) {
            ForEach(sports, id: \.label) { sport in
                let card = ChoiceCard(value: sport.id?.rawValue ?? "", layout: .word, title: sport.label)
                if sport.id == sports.first?.id { card.accessibilityFocused($isAtFirst) } else { card }
            }
        }
        .accessibilityHint(Text(verbatim: model.state.needsSport ? model.reason : ""))
        .id(Self.place)
        .task {
            guard model.state.needsSport else { return }
            // Once it has been laid out.
            try? await Task.sleep(for: .milliseconds(50))
            withAnimation(Motion.step.unless(reduceMotion)) { scroll?.reveal(Self.place) }
        }
        .onChange(of: model.stop) { _, stop in
            guard stop.missing == .sport else { return }
            scroll?.reveal(Self.place)
            isAtFirst = true
        }
    }

    private static var place: String { "sport-grid" }

    private var selection: Binding<String?> {
        Binding { model.draft.config.sport } set: { if let sport = $0 { model.pickSport(sport) } }
    }
}

// MARK: - The details

private struct DetailsStep: View {
    let model: NewTrackerViewModel
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let at = model.standing, form = model.form(at), kind = form.kind
        switch kind {
        // What it reads settles the rest, so it comes first.
        case _ where model.draft.health != nil:
            HealthPresetPicker(form: form, asked: model.askedForPreset)
            if TrackerForm.healthPreset(model.draft) != nil {
                HealthSaveField(form: form)
                HealthMeasureField(form: form)
                MissingName(model: model) { NameField(form: form, focus: $0) }
                ColourField(form: form)
            }
        // It logs itself: its name, its colour, and what is already there.
        case .books, .films:
            MissingName(model: model) { NameField(form: form, focus: $0) }
            ColourField(form: form)
            LibraryFields(model: model)
        // Where it counts from names it, so it comes first.
        case .auto:
            KindConfig(form: form)
            MissingName(model: model) { NameField(form: form, focus: $0) }
            UnitPrecision(form: form)
            ColourField(form: form)
        default:
            BesidePreview {
                if layout == .phone, model.state.checkinsBlocked(at) == nil { CardPreview(draft: model.draft) }
            } fields: {
                MissingName(model: model) { NameField(form: form, focus: $0) }
                PromptField(form: form)
            }
            UnitPrecision(form: form)
            ColourField(form: form)
            if kind == .amount || kind == .count { PicksEditor(form: form) }
            KindConfig(form: form)
        }
    }
}

/// The name's focus: Next or Create stopped for want of one goes to it.
private struct MissingName<Name: View>: View {
    let model: NewTrackerViewModel
    @ViewBuilder let field: (FocusState<Bool>.Binding) -> Name
    @FocusState private var isNaming: Bool

    var body: some View {
        field($isNaming).onChange(of: model.stop) { _, stop in if stop.missing == .name { isNaming = true } }
    }
}

/// The preview over the name and the question it is made of; beside them on a
/// phone's side, where over them it leaves neither in sight.
private struct BesidePreview<Preview: View, Fields: View>: View {
    @ViewBuilder let preview: Preview
    @ViewBuilder let fields: Fields
    @Environment(\.layoutMode) private var mode
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let isBeside = height == .compact && !textSize.isAccessibilitySize
        let layout = isBeside ? AnyLayout(HStackLayout(alignment: .top, spacing: Space.s5))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: mode == .desktop ? 18 : 14))
        layout {
            preview.frame(maxWidth: isBeside ? 320 : nil)
            FormStack { fields }
        }
    }
}

/// D8: the check-in's card as it will be asked, on a phone, which has no room
/// for the rest of "How it will look".
private struct CardPreview: View {
    let draft: TrackerDraft
    @Environment(TrackerStore.self) private var store
    @Environment(\.storeClock) private var clock

    var body: some View {
        let model = TrackerForm.previewModel(draft, subtitle: "", viewer: store.unitsViewer, locale: clock.locale)
        PreviewCheckinCard(model: model, glyph: TrackerGlyph.draftAsTracker(draft), hasBadge: true)
            .allowsHitTesting(false)
            // Its words are read one by one, in a group of this name.
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: "Preview of the check-in card"))
    }
}

/// Books' or Films' own fields.
private struct LibraryFields: View {
    @Bindable var model: NewTrackerViewModel

    var body: some View {
        if let library = Library.libraryOf(
            substrate: model.draft.substrate?.rawValue, connection: (model.draft.connection?.raw).map(JSONValue.object)) {
            LibraryDraftFields(library: library, backfill: $model.draft.connectionBackfill)
        }
    }
}

// MARK: - The goal

private struct GoalStep: View {
    let model: NewTrackerViewModel

    var body: some View {
        GoalFields(draft: model.draft, goal: model.draft.goal) { goal in model.draft.goal = goal }
    }
}

// MARK: - When, and who sees it

private struct WhoStep: View {
    @Bindable var model: NewTrackerViewModel
    @Environment(TrackerStore.self) private var store

    var body: some View {
        let at = model.standing
        CheckinChoice(checkins: store.checkinList, blocked: model.state.checkinsBlocked(at), picked: $model.checkins)
        if let follows = model.state.columnsFollow(at) {
            FormTight {
                AudienceField(model: model, at: at)
                if !follows.isEmpty { FormNote(follows) }
            }
            .onChange(of: follows) { _, words in if !words.isEmpty { AccessibilityNotification.Announcement(words).post() } }
        } else {
            AudienceField(model: model, at: at)
        }
        HealthDraftDestination(form: model.form(at), repo: model.state.healthRepo(at))
        RepliesField(model: model, at: at)
        AreaPicker(model: model, at: at)
    }
}

/// Who can see it, the account's usual one marked. A health tracker's starts
/// with nothing chosen and no usual one, and Create stops here until it is
/// picked (D-35).
private struct AudienceField: View {
    let model: NewTrackerViewModel
    let at: CreateTrackerStanding
    var hideLegend = false
    @AccessibilityFocusState private var isAtFirst: Bool
    @Environment(\.formScroll) private var scroll

    private struct Place: Hashable {}

    var body: some View {
        let audience = model.state.audience(at)
        WhoCanSeeIt(
            value: audience, focus: $isAtFirst, usual: model.state.isHealth ? nil : at.defaultVisibility, spaces: model.state.spaces(at) ?? [],
            space: model.state.spaceURI, hideLegend: hideLegend, onChange: { model.choose($0) }, onSpace: { model.choose(space: $0) })
            .accessibilityHint(Text(verbatim: audience == nil ? model.reason : ""))
            .id(Place())
            .onChange(of: model.stop) { _, stop in
                guard stop.missing == .audience else { return }
                scroll?.reveal(Place())
                isAtFirst = true
            }
    }
}

/// Who can like and reply; nobody can in a space.
private struct RepliesField: View {
    let model: NewTrackerViewModel
    let at: CreateTrackerStanding

    var body: some View {
        EngagementChoice(
            value: model.draft.engagement, usual: at.defaultEngagement,
            blocked: model.state.inSpace(at) ? WhoWords.engagementInSpace : nil
        ) { model.draft.engagement = $0.rawValue }
    }
}

private struct AreaPicker: View {
    @Bindable var model: NewTrackerViewModel
    let at: CreateTrackerStanding

    var body: some View {
        FolderChoice(
            areas: model.areas(at), picked: $model.pickedAreas, newArea: $model.newArea, space: model.state.spaceKind(at),
            partWritable: model.state.partWritable(at))
    }
}

// MARK: - Everything on one page

/// Every setting the steps ask for, as a tracker's settings' sections. The
/// draft is the steps' own, so switching keeps what was typed.
private struct OnePage: View {
    @Bindable var model: NewTrackerViewModel
    @Environment(TrackerStore.self) private var store

    var body: some View {
        let at = model.standing, form = model.form(at), draft = model.draft, isProject = draft.substrate == .project
        VStack(alignment: .leading, spacing: Space.s8) {
            SettingsSection("What it tracks") {
                KindGrid(model: model, legend: "What it tracks")
                if draft.health != nil { HealthPresetPicker(form: form, asked: model.askedForPreset) }
            }
            if model.state.isReady {
                MissingName(model: model) { name in
                    DetailsSection(form: form, nameFocus: name) { AreaPicker(model: model, at: at) }
                }
                SettingsSection(.input, project: isProject, bare: false) {
                    if draft.health != nil {
                        HowLogged(form: form)
                        HealthMeasureField(form: form)
                        HealthSaveField(form: form)
                    } else if form.kind == .books || form.kind == .films {
                        LibraryFields(model: model)
                    } else {
                        InputFields(form: form)
                    }
                }
                if !isProject {
                    SettingsSection(.goal, bare: false) { GoalStep(model: model) }
                }
                SettingsSection(.checkins, bare: false) {
                    CheckinChoice(checkins: store.checkinList, blocked: model.state.checkinsBlocked(at), picked: $model.checkins)
                }
                SettingsSection("Who can see it") {
                    AudienceField(model: model, at: at, hideLegend: true)
                    HealthDraftDestination(form: form, repo: model.state.healthRepo(at))
                    RepliesField(model: model, at: at)
                }
            }
        }
    }
}
