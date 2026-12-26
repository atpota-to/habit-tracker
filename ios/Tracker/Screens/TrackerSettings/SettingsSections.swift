// The sections of a tracker's settings (docs/ios/port/12-screens-trackers.md
// §10.4 to §10.7; the web's `Sections.jsx`): each a heading over its fields, or
// its fields alone where it is the page's only one and the page's title names
// it. New tracker's one page draws Details and How you log it from here too.

import SwiftUI
import TrackerKit

/// A section, or just its rows.
struct SettingsSection<Fields: View>: View {
    private let title: String
    private let meta: String?
    private let bare: Bool
    private let fields: Fields

    /// - Parameter bare: The page's only section, whose title says it already.
    init(_ title: String, meta: String? = nil, bare: Bool = false, @ViewBuilder fields: () -> Fields) {
        self.title = title
        self.meta = meta
        self.bare = bare
        self.fields = fields()
    }

    var body: some View {
        if bare {
            FormStack { fields }
        } else {
            SectionBlock(title: title, meta: meta) { FormStack { fields } }
        }
    }
}

extension SettingsSection {
    /// One of a tracker's own sections, "Optional" after those it may leave
    /// alone.
    init(_ section: TrackerSettingsSection, project: Bool = false, bare: Bool, @ViewBuilder fields: () -> Fields) {
        self.init(
            SettingsWords.title(section, project: project), meta: SettingsWords.isOptional(section) ? "Optional" : nil, bare: bare, fields: fields)
    }
}

// MARK: - Details

struct DetailsSection<Areas: View>: View {
    private let form: DraftForm
    private let bare: Bool
    private let nameFocus: FocusState<Bool>.Binding?
    private let areas: Areas

    /// - Parameter areas: The areas it is in, last, where they are chosen here.
    init(form: DraftForm, bare: Bool = false, nameFocus: FocusState<Bool>.Binding? = nil, @ViewBuilder areas: () -> Areas = { EmptyView() }) {
        self.form = form
        self.bare = bare
        self.nameFocus = nameFocus
        self.areas = areas()
    }

    var body: some View {
        SettingsSection(.details, bare: bare) {
            NameField(form: form, focus: nameFocus)
            if form.isSettings, form.kind == .workout { SportField(form: form) }
            PromptField(form: form)
            DescriptionField(form: form)
            ColourField(form: form)
            EmojiField(form: form)
            areas
        }
    }
}

// MARK: - How you log it

struct InputSection: View {
    let form: DraftForm
    var bare = false

    var body: some View {
        let project = form.draft.substrate == .project
        SettingsSection(.input, project: project, bare: bare) {
            if !project { HowLogged(form: form) }
            InputFields(form: form)
        }
    }
}

// MARK: - Goal

struct GoalSection: View {
    let model: TrackerSettingsViewModel
    let standing: TrackerSettingsStanding
    let goalChanged: Bool
    let bare: Bool
    /// Asked for from the tracker's page: one checkpoint, once.
    var addCheckpoint: (() -> Void)?
    @Environment(TrackerStore.self) private var store
    @Environment(\.storeClock) private var clock

    var body: some View {
        let entries = model.entries
        // Round the whole: a clock with no words to show would still be a row.
        MinuteClock { now in
            SettingsSection(.goal, bare: bare) {
                GoalFields(
                    draft: model.draft, goal: model.draft.goal, onNormalize: model.normalizeGoal, entries: entries,
                    createdAt: standing.tracker.value["createdAt"]?.stringValue, addCheckpoint: addCheckpoint
                ) { goal in model.draft.goal = goal }
                    // The goal form keeps its own figures: another goal starts it over.
                    .id(model.state.goalKey)
                if let note = SettingsWords.goalNote(
                    standing.tracker, entries: entries, goalChanged: goalChanged, viewer: store.unitsViewer, now: now, cal: clock.cal,
                    locale: clock.locale) {
                    FormNote(note)
                }
            }
        }
    }
}

// MARK: - Metrics

struct MetricsSection: View {
    let model: TrackerSettingsViewModel
    /// The tracker as Save would leave it.
    let spec: TrackerRef
    let bare: Bool

    var body: some View {
        let model = model
        SettingsSection(.metrics, bare: bare) {
            MetricsEditor(
                metrics: Binding { model.draft.metrics ?? [] } set: { model.draft.metrics = $0 }, spec: spec, entries: model.entries,
                headingLevel: bare ? 2 : 3)
        }
    }
}

// MARK: - Check-ins

struct CheckinsSection: View {
    let model: TrackerSettingsViewModel
    let standing: TrackerSettingsStanding
    let bare: Bool
    @Environment(TrackerStore.self) private var store

    var body: some View {
        SettingsSection(.checkins, bare: bare) {
            CheckinChoice(
                checkins: store.checkinList, blocked: SettingsWords.checkinsBlocked(standing.tracker, device: model.health),
                picked: model.checkins(standing))
        }
    }
}
