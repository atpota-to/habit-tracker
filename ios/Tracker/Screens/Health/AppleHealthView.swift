// Apple Health (docs/ios/port/25-health-opt-in.md §6): which trackers use it,
// on this device and on others, what Apple Health allows and how the app uses
// it, and the way to stop it all. `AppleHealthModel` has the rows.

import SwiftUI
import TrackerKit

struct AppleHealthView: View {
    @Environment(TrackerStore.self) private var store
    @Environment(SpaceStore.self) private var spaces
    @Environment(AtGroupStore.self) private var groups
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.storeClock) private var clock
    @Environment(\.healthEngine) private var engine

    var body: some View {
        ScreenScaffold(HealthWords.name, isRoot: false) {
            AppleHealth(model: AppleHealthModel(
                HealthTools(store: store, spaces: spaces, groups: groups, toasts: toasts, clock: clock, engine: engine)))
        }
        .environment(\.pageColumn, SettingsMeasure.column)
    }
}

private struct AppleHealth: View {
    @State private var model: AppleHealthModel
    @State private var readsFacts = false
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    init(model: AppleHealthModel) { _model = State(initialValue: model) }

    var body: some View {
        let rows = model.rows, device = store.healthDeviceWord, isEmpty = rows.here.isEmpty && rows.elsewhere.isEmpty
        VStack(alignment: .leading, spacing: Space.s6) {
            if isEmpty {
                if store.status == .loading || store.status == .idle {
                    LoadingRegion(label: "Loading your trackers") { SkeletonRow().settingsPanel() }
                } else {
                    EmptyState(title: HealthWords.emptyScreen.title, message: HealthWords.emptyScreen.description, icon: .health) {
                        if store.healthIsAvailable {
                            Button(HealthWords.actionLabel(.newTracker, device)) { router.openCreate(kind: .health) }
                                .buttonStyle(.concept(.secondary, size: .sm))
                        }
                    }
                }
            } else {
                list(HealthWords.hereHeading(device), rows.here)
                list(HealthWords.elsewhereHeading, rows.elsewhere)
            }
            SectionBlock(title: HealthWords.allowsHeading) { SectionLine(HealthWords.allowsText) }
                .settingsPanel(foot: Space.s4)
            facts
            if !isEmpty {
                Button(HealthWords.stopEverything) { model.askToStopAll() }
                    .buttonStyle(.concept(.secondary, size: .sm, busy: model.isCounting))
                    .padding(.horizontal, 6)
            }
        }
        // Whatever is linked, allowed or read since is asked about again.
        .task(id: Question(device: store.healthDevice.state, links: store.healthTrackers.map(\.value["health"]), isActive: scenePhase == .active)) {
            await model.ask()
        }
        .sheet(item: Bindable(model).sheet) { HealthLinkSheet(model: $0) }
        .sheet(item: Bindable(model).stopAll) { StopEverythingSheet(model: model, ask: $0) }
    }

    private struct Question: Hashable {
        var device: HealthDeviceState
        var links: [JSONValue?]
        var isActive: Bool
    }

    // MARK: The trackers

    @ViewBuilder private func list(_ title: String, _ rows: [HealthReview.Row]) -> some View {
        if !rows.isEmpty {
            SectionBlock(title: title) {
                ConceptList(label: title) { ForEach(rows, content: row) }
            }
            .settingsPanel()
        }
    }

    @ViewBuilder private func row(_ row: HealthReview.Row) -> some View {
        let device = store.healthDeviceWord, stop = HealthWords.actionLabel(.stop, device)
        let mark = model.tracker(row).map { LeadMark.emoji(TrackerGlyph.emoji(for: $0)) } ?? .icon(.health), color = row.label ?? .grey
        let open: @MainActor () -> Void = { router.openTrackerSettings(row.id, section: .health) }
        if row.here {
            ListRow(title: row.name, subtitle: row.line, target: .perform(open)) { RowIcon(mark: mark, color: color) }
                .opens(.trackerSettings(uri: row.id, section: .health))
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(HealthWords.stopSwipe) { model.open(.stop, row.id) }.swipeTint().accessibilityLabel(Text(verbatim: stop))
                }
                .accessibilityAction(named: Text(verbatim: stop)) { model.open(.stop, row.id) }
        } else {
            ListRow(title: row.name, subtitle: row.line, target: .perform(open)) {
                RowIcon(mark: mark, color: color)
            } trailing: {
                if store.healthIsAvailable {
                    Button(HealthWords.useHereShort) { model.open(.useHere, row.id) }
                        .buttonStyle(.concept(.secondary, size: .sm))
                        .accessibilityLabel(Text(verbatim: HealthWords.useHereLabel(row.name, device)))
                }
            }
            .opens(.trackerSettings(uri: row.id, section: .health))
        }
    }

    // MARK: How the app uses it

    private var facts: some View {
        ConceptDisclosure(title: HealthWords.factsTitle, isExpanded: $readsFacts) {
            VStack(alignment: .leading, spacing: Space.s2) {
                ForEach(HealthWords.facts(model.tools.words), id: \.self) { fact in
                    Text(verbatim: fact.namesSpace ? "\(fact.text) \(SpaceCopy.notEncrypted)" : fact.text)
                        .type(.secondary, weight: .medium).foregroundStyle(Palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 6)
        }
    }
}

// MARK: - Stop everything

private struct StopEverythingSheet: View {
    let model: AppleHealthModel
    let ask: AppleHealthModel.StopAll
    @State private var isShown = false
    @Environment(\.storeClock) private var clock

    var body: some View {
        let words = HealthWords.stopEverythingConfirm(trackers: ask.trackers)
        ConfirmSheet(
            title: words.title, message: words.message, keep: ConfirmAnswer(HealthWords.keepUsing) { model.stopAll = nil },
            confirm: ConfirmAnswer(HealthWords.stopEverything) { model.stopEverything() },
            body: {
                VStack(alignment: .leading, spacing: Space.s5) {
                    HealthStopChoices(
                        copied: ask.copied > 0
                            ? (HealthWords.copiedLegend(ask.copied, trackers: ask.copiedInto, locale: clock.locale),
                               HealthWords.deleteCopied(others: ask.others, locale: clock.locale)) : nil,
                        saved: ask.saved == 0 ? nil : (HealthWords.removeSaved(count: ask.saved, allowed: ask.canRemove, locale: clock.locale), ask.canRemove),
                        keepsCopied: Bindable(model).keepsCopied, removesSaved: Bindable(model).removesSaved)
                    FormNote(HealthWords.elsewhereStays)
                }
            }
        )
        .haptic(.warning, trigger: isShown)
        .onAppear { isShown = true }
    }
}
