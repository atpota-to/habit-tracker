// A tracker's settings, at its address and `/edit`
// (docs/ios/port/12-screens-trackers.md §10; the web's `TrackerSettings.jsx`):
// every section in one page, or one alone at `/edit/<section>`, over one draft
// and one Save. Your own trackers only. iPad has "How it will look" beside it.

import Observation
import SwiftUI
import TrackerKit

struct TrackerSettingsView: View {
    private let record: RecordUriState
    private let section: TrackerSettingsSection?
    /// The form that is up, kept while its tracker is on its way out.
    @State private var shown: TrackerSettingsViewModel?
    @Environment(TrackerStore.self) private var store
    @Environment(SpaceStore.self) private var spaces
    @Environment(AtGroupStore.self) private var groups
    @Environment(SyncStatus.self) private var sync
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppRouter.self) private var router
    @Environment(HealthDeviceStore.self) private var health: HealthDeviceStore?
    @Environment(\.storeClock) private var clock

    init(record: RecordUriState, section: TrackerSettingsSection?) {
        self.record = record
        self.section = section
    }

    var body: some View {
        if let model {
            TrackerSettingsForm(model: model, asked: section).onAppear { shown = model }
        } else {
            absent
        }
    }

    private var model: TrackerSettingsViewModel? {
        guard let uri = record.uri else { return nil }
        if let tracker = store.tracker(byUri: uri) {
            return router.settingsDrafts.model(for: tracker, tools: TrackerSettingsTools(
                store: store, spaces: spaces, groups: groups, sync: sync, toasts: toasts, router: router, clock: clock, health: health))
        }
        return shown.flatMap { $0.isGoing && $0.uri == uri ? $0 : nil }
    }

    // MARK: Not here

    private var absent: some View {
        let missing = missing, isMine = MissingRecord.isMine(record.uri, did: store.did)
        return ScreenScaffold(section.map { SettingsWords.title($0) } ?? "Settings", isRoot: false) {
            if let missing {
                MissingRecordView(missing, onRetry: record.status == .failed ? { record.retry() } : nil) { wayOn(missing) }
            } else {
                LoadingRegion(label: "Loading the settings") { SkeletonText(lines: 6) }
            }
        }
        .saysLoadError(isMine && store.status == .error)
        .refusedCard(uri: record.uri, active: missing?.why == .refused)
    }

    /// Why there is nothing to set; nil while it may still come.
    private var missing: MissingRecord? {
        guard let uri = record.uri else {
            return switch record.status {
            case .resolving, .ready: nil
            case .missing: .unresolved(.missing, .settings)
            case .offline: .unresolved(.offline, .settings)
            case .failed: .unresolved(.failed, .settings)
            }
        }
        guard MissingRecord.isMine(uri, did: store.did) else {
            // Your own trackers are read first, whoever's this one is.
            return store.status == .loading || store.status == .idle ? nil : .settingsNotHere(yours: false)
        }
        return .yours(TrackerPage.missingState(store.loadFacts, online: sync.online), .settings, refused: store.wasRefused(uri))
    }

    @ViewBuilder private func wayOn(_ missing: MissingRecord) -> some View {
        switch missing.why {
        case .refused: Button("New tracker") { router.openCreate() }.buttonStyle(.concept(.secondary, size: .sm))
        case .gone: trackersButton
        case .offline: if record.uri != nil { trackersButton }
        case .failed: EmptyView()
        }
    }

    private var trackersButton: some View {
        Button("Your trackers") { router.openTrackers() }.buttonStyle(.concept(.secondary, size: .sm))
    }
}

// MARK: - The form

private struct TrackerSettingsForm: View {
    let model: TrackerSettingsViewModel
    /// The section its address asks for.
    let asked: TrackerSettingsSection?
    /// What Save would remove, while it asks.
    @State private var removing: RemovedParts?
    @State private var leaving = LeaveQuestion<TrackerSettingsDraft.Leaving>()
    /// The tracker's page asked for a goal with a checkpoint added.
    @State private var addsCheckpoint = false
    /// What Apple Health has to ask or tell after a Save.
    @State private var health: HealthLinkModel?
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router
    @Environment(\.storeClock) private var clock
    @Environment(\.layoutMode) private var layout
    @Environment(\.healthEngine) private var engine

    /// One this tracker has no part for shows them all.
    private func section(_ health: HealthStanding) -> TrackerSettingsSection? {
        guard asked == .health || asked == .connection else { return asked }
        let tracker = model.tracker
        return asked == .health && !health.hasSection || asked == .connection && !offersConnection(tracker, health) ? nil : asked
    }

    /// A record never holds a connection beside a link to Apple Health: one
    /// that has the link is counted from another app only once that is stopped.
    private func offersConnection(_ tracker: TrackerRef, _ health: HealthStanding) -> Bool {
        Connections.hasConnection(tracker) || health.link == nil
    }

    var body: some View {
        let at = model.standing, changes = model.changes(at), spec = model.spec(at, changes)
        let name = SettingsWords.name(at.tracker), project = model.draft.substrate == .project
        // Once for the page: ten years of days are in it.
        let health = store.healthStanding(at.tracker), section = section(health)
        let title = section.map { SettingsWords.title($0, project: project) } ?? "Settings"
        FormPage {
            ScreenScaffold(
                title, kicker: section == nil ? nil : name, isRoot: false, sceneTitle: "\(title), \(name)", spoken: "\(title), \(name)"
            ) {
                PageColumns {
                    MainColumn {
                        VStack(alignment: .leading, spacing: 0) {
                            LoadNoticeView(notice: stale)
                                .padding(.leading, 6).padding(.bottom, stale == nil ? 0 : Space.s4)
                            sections(at, changes, spec: spec, project: project, only: section, health: health)
                                .accessibilityElement(children: .contain)
                                .accessibilityLabel(Text(verbatim: SettingsWords.form(name)))
                        }
                    }
                    .frame(maxWidth: layout == .phone ? nil : Self.measure, alignment: .leading)
                    Rail(label: "How it will look", hideOnPhone: true) { preview(at, changes) }
                }
            }
            // As a form's: a number pad has no key to put it away with.
            .scrollDismissesKeyboard(.immediately)
            .scrollFoot(background: layout == .phone ? Palette.page : Palette.canvas, endPadding: Space.s10) {
                if changes.any, !model.isGoing {
                    SaveBar(blocker: model.blocker(at), isSaving: model.state.isSaving, discard: discard) { save() }
                }
            }
        }
        .guardsBack(when: model.hasUnsaved)
        .asksBeforeLeaving(when: { model.hasUnsaved }) { await ask() }
        .onDisappear { leaving.settle(false) }
        .onAppear {
            model.follow()
            if asked == .goal, router.hints.addCheckpoint.remove(model.uri) != nil { addsCheckpoint = true }
        }
        .onChange(of: at.tracker) { model.follow() }
        .sheet(isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } }) {
            if let removing {
                let ask = SettingsWords.confirmRemoval(removing)
                ConfirmSheet(
                    title: ask.title, message: ask.detail, keep: ConfirmAnswer(ask.keep) { self.removing = nil },
                    confirm: ConfirmAnswer(ask.go) {
                        await save(confirmed: true)
                        self.removing = nil
                    }, busyLabel: "Saving")
            }
        }
        .sheet(item: $health) { HealthLinkSheet(model: $0) }
        .sheet(isPresented: Binding { leaving.asked != nil } set: { if !$0 { leaving.settle(false) } }) {
            if let asked = leaving.asked { LeaveSheet(model: model, asked: asked, question: leaving) }
        }
    }

    private static let measure: CGFloat = 640

    /// Only a refresh that failed: a failed first load is the app's toast.
    private var stale: LoadNotice? {
        store.status == .ready ? .make(store.loadFacts, total: 1, online: sync.online, stale: SettingsWords.stale) : nil
    }

    // MARK: The sections

    /// - Parameter section: the one this page is; nil for them all.
    @ViewBuilder private func sections(
        _ at: TrackerSettingsStanding, _ changes: TrackerSettingsDraft.Changes, spec: TrackerRef, project: Bool,
        only section: TrackerSettingsSection?, health: HealthStanding
    ) -> some View {
        let bare = section != nil, tracker = at.tracker
        let shows = { (id: TrackerSettingsSection) in section == nil || section == id }
        VStack(alignment: .leading, spacing: Space.s8) {
            if shows(.details) {
                DetailsSection(form: form(at), bare: bare) {
                    FolderChoice(
                        areas: at.areas, picked: model.areas(at), newArea: Binding { model.newArea } set: { model.newArea = $0 },
                        space: TrackerForm.areaSpaceKind(tracker.spaceURI),
                        partWritable: Areas.canJoinArea(tracker, partSpace: store.privatePartSpace))
                }
            }
            if shows(.input) { InputSection(form: form(at), bare: bare) }
            if shows(.goal), !project {
                GoalSection(
                    model: model, standing: at, goalChanged: changes.goal, bare: bare,
                    addCheckpoint: addsCheckpoint ? { addsCheckpoint = false } : nil)
            }
            if section == .goal, project { FormNote(SettingsWords.projectGoal) }
            let offersMetrics = MetricForm.metricsSectionOffered(spec, metrics: model.draft.metrics ?? [])
            if shows(.metrics), offersMetrics { MetricsSection(model: model, spec: spec, bare: bare) }
            if section == .metrics, !offersMetrics { FormNote(SettingsWords.noMetrics) }
            // One that logs itself is never asked: on the whole page its From
            // another app says so.
            if shows(.checkins), bare || !Connections.hasConnection(tracker) { CheckinsSection(model: model, standing: at, bare: bare) }
            if shows(.sharing) { SharingSection(model: model, standing: at, bare: bare) }
            if shows(.connection), tracker.substrate?.isConnectable == true {
                // Books and Films keep the connection they were made with.
                if Library.libraryOf(tracker) != nil {
                    LibrarySectionView(tracker: tracker, bare: bare)
                } else if offersConnection(tracker, health) {
                    ConnectionSection(model: model, pageIsDirty: changes.any, bare: bare)
                }
            }
            if shows(.health), health.hasSection {
                HealthSettingsSection(standing: health, tools: model.healthTools(engine), bare: bare)
            }
            if shows(.more) { MoreSection(model: model, bare: bare) }
        }
    }

    private func form(_ at: TrackerSettingsStanding) -> DraftForm {
        DraftForm(
            draft: Binding { model.draft } set: { model.draft = $0 }, standing: at, visibility: model.draft.visibility,
            isInSpace: at.tracker.spaceURI != nil, privateOffered: at.privateOffered,
            healthLocks: TrackerForm.healthLocks(at.tracker, device: model.health),
            categoryNote: SettingsWords.categoryNote(at.tracker, entries: model.entries, now: clock.now(), cal: clock.cal))
    }

    private func preview(_ at: TrackerSettingsStanding, _ changes: TrackerSettingsDraft.Changes) -> some View {
        MinuteClock { now in
            TrackerPreview(
                draft: model.draft, offProfile: at.tracker.spaceURI == nil && model.draft.visibility != .public,
                isAsked: SettingsWords.checkinsBlocked(at.tracker, device: model.health) == nil, live: model.live(at, changes, now: now))
        }
    }

    // MARK: Saving and leaving

    private func save() {
        Task {
            await FirstResponder.endTyping()
            await save(confirmed: false)
        }
    }

    private func discard() {
        Task {
            await FirstResponder.endTyping()
            model.discard()
        }
    }

    private func save(confirmed: Bool) async {
        let before = store.healthStanding(model.tracker).facts
        switch await model.save(confirmed: confirmed) {
        case .asks(let removed): removing = removed
        case .stopped: break
        case .done: health = await HealthLinkModel.widened(model.tracker, from: before, tools: model.healthTools(engine))
        }
    }

    private func ask() async -> Bool {
        await FirstResponder.endTyping()
        guard let kind = model.leaving else { return true }
        return await leaving.ask(kind)
    }
}

// MARK: - Save

/// Under the page while something is unsaved: why it can't be saved, and the
/// two ways out.
private struct SaveBar: View {
    let blocker: String?
    let isSaving: Bool
    let discard: () -> Void
    let save: () -> Void
    @Environment(\.layoutMode) private var layout
    @Environment(\.mainColumnFrame) private var column

    var body: some View {
        let isPhone = layout == .phone
        let bar = VStack(alignment: isPhone ? .center : .leading, spacing: Space.s2) {
            if let blocker {
                Text(verbatim: blocker).type(.caption, weight: .semibold).foregroundStyle(Palette.ink3)
                    .multilineTextAlignment(isPhone ? .center : .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .saysOnAppear(blocker)
            }
            ButtonRow(spacing: Space.s2) {
                Button(SettingsWords.discard, action: discard).buttonStyle(.concept(.secondary)).disabled(isSaving)
                Button("Save changes", action: save)
                    .buttonStyle(.concept(.primary, full: true, busy: isSaving, busyLabel: "Saving"))
                    .disabled(blocker != nil)
                    .keyboardShortcut("s", modifiers: .command)
            }
        }
        .frame(maxWidth: .infinity, alignment: isPhone ? .center : .leading)
        .padding(.top, isPhone ? Space.s3 : Space.s4)
        .padding(.bottom, isPhone ? Space.s3 : Space.s4)
        if isPhone {
            bar.padding(.horizontal, Space.gutter).footHairline()
        } else {
            PageBody {
                bar.footHairline()
                    // As wide as the form, which the preview beside it narrows.
                    .frame(maxWidth: column?.frame?.width ?? 640)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: - Leaving

private struct LeaveSheet: View {
    let model: TrackerSettingsViewModel
    let asked: TrackerSettingsDraft.Leaving
    let question: LeaveQuestion<TrackerSettingsDraft.Leaving>

    var body: some View {
        let at = model.standing, name = SettingsWords.name(at.tracker)
        switch asked {
        case .page:
            let blocker = model.blocker(at), words = SettingsWords.leaving(name, blocker: blocker, removed: model.removed(at))
            ConfirmSheet(
                title: words.title, message: words.detail,
                keep: ConfirmAnswer(SettingsWords.discard) {
                    model.dropEdits()
                    question.settle(true)
                },
                confirm: ConfirmAnswer(words.go, isDisabled: blocker != nil) {
                    if case .done = await model.save(confirmed: true) { question.settle(true) }
                }, busyLabel: "Saving", closeLabel: words.keep, onClose: { question.settle(false) })
        case .connection:
            let words = SettingsWords.leavingConnection(name)
            ConfirmSheet(
                title: words.title, message: words.detail, keep: ConfirmAnswer(words.keep) { question.settle(false) },
                confirm: ConfirmAnswer(words.go) {
                    model.dropEdits()
                    question.settle(true)
                })
        }
    }
}
