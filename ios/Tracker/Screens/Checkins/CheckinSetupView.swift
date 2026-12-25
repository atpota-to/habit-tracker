// One check-in's setup, or a new one's (docs/ios/port/
// 11-screens-home-checkin.md §7; `src/screens/checkins/CheckinSetup.jsx`): its
// name, the trackers it asks about, when, this device's reminders, and pausing
// or deleting it. One Save writes all of it; leaving with something unsaved
// asks first.

import SwiftUI
import TrackerIntelligence
import TrackerKit

struct CheckinSetupView: View {
    /// `"new"` makes one.
    let id: String
    @Environment(TrackerStore.self) private var store
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(HealthDeviceStore.self) private var health: HealthDeviceStore?
    @Environment(SyncStatus.self) private var sync
    @Environment(ToastCenter.self) private var toasts
    @Environment(ReminderCenter.self) private var reminders
    @Environment(LoadErrorCenter.self) private var loadErrors
    @Environment(IntelligenceService.self) private var intelligence: IntelligenceService?
    @Environment(AppRouter.self) private var router
    @Environment(\.appRoute) private var route
    @Environment(\.storeClock) private var clock

    var body: some View {
        CheckinSetupPage(
            model: router.keep(route) {
                CheckinSetupViewModel(
                    id: id, store: store, device: device, health: health, sync: sync, toasts: toasts, reminders: reminders, clock: clock,
                    intelligence: intelligence)
            },
            retry: LoadRetry(center: loadErrors, store: store))
    }
}

private struct CheckinSetupPage: View {
    @State private var model: CheckinSetupViewModel
    @State private var retry: LoadRetry
    @State private var question = LeaveQuestion<Void>()
    /// The page goes by its own button: it has nothing to ask.
    @State private var isLeaving = false
    @FocusState private var isNaming: Bool
    @AccessibilityFocusState private var stoppedAt: String?
    @Environment(AppRouter.self) private var router
    @Environment(\.appRoute) private var route
    @Environment(\.layoutMode) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: CheckinSetupViewModel, retry: LoadRetry) {
        _model = State(initialValue: model)
        _retry = State(initialValue: retry)
    }

    var body: some View {
        ScrollViewReader { scroller in
            ScreenScaffold(model.title, isRoot: false) { content }
                .scrollDismissesKeyboard(.interactively)
                .scrollFoot(
                    background: layout == .phone ? Palette.page : Palette.canvas, endPadding: Space.s10, isShown: canSave, yieldsToTyping: true
                ) {
                    CheckinSaveBar(model: model, cancel: cancel, save: save)
                }
                .environment(\.pageColumn, checkinsMeasure)
                .environment(\.pageScroller, scroller)
                .onChange(of: model.stop) { if !question.isUp { show(model.stop, scroller) } }
                .sheet(isPresented: Binding { question.isUp } set: { if !$0 { question.settle(false) } }, onDismiss: {
                    // Its Save was refused: the page is back to say why.
                    show(model.stop, scroller)
                }) { CheckinLeaveSheet(model: model, question: question) }
        }
        .onAppear { model.read() }
        .onDisappear {
            question.settle(false)
            model.suggestions?.stop()
        }
        .task { await model.keepUp() }
#if DEBUG
        .task { await PreviewIntelligence.press(model) }
#endif
        .asksBeforeLeaving(when: { model.state.dirty && !isLeaving }, onTabChange: true, ask: ask)
        .guardsBack(when: model.state.dirty && !isLeaving)
    }

    private var canSave: Bool { model.state.status == .ready && (model.state.isNew || model.state.dirty) }

    // MARK: Leaving

    private func ask() async -> Bool {
        let goes = await question.ask()
        if goes, model.state.isNew, let route {
            // A change of tab would leave it on its stack, made or thrown away.
            Task { router.drop(route) }
        }
        return goes
    }

    private func leave() {
        isLeaving = true
        router.goBack(fallback: Paths.checkinsPath)
    }

    private func cancel() {
        if model.state.isNew { return leave() }
        // The bar goes with what was unsaved, and VoiceOver was on it.
        router.focus.focusTitle()
        model.discard()
    }

    private func save() {
        Task {
            await Typing.end()
            if await model.save() { leave() }
        }
    }

    private func delete() {
        // The page goes first, so it never says the check-in is missing.
        leave()
        Task { await model.delete() }
    }

    /// To the first thing that stops it saving, its words in view.
    private func show(_ stop: CheckinSetupViewModel.Stop?, _ scroller: ScrollViewProxy) {
        guard let field = stop?.field, model.state.errors[field] != nil else { return }
        withAnimation(Motion.step.unless(reduceMotion)) { scroller.scrollTo(CheckinErrorLine.id(field), anchor: .center) }
        if field == "name" { isNaming = true } else { stoppedAt = field }
    }

    // MARK: What it shows

    @ViewBuilder private var content: some View {
        switch model.state.status {
        case .loading:
            LoadingRegion(label: "Loading the check-in") { SkeletonText(lines: 6) }
        case .unloaded:
            CheckinsUnloadedCard(retry: retry)
        case .missing:
            EmptyState(
                title: "This check-in isn’t here", message: "It may have been deleted, on this device or another.", icon: .alert
            ) { toList }
        case .full:
            EmptyState(
                title: "You have \(CheckinSetup.maxCheckins) check-ins",
                message: "That’s the most there can be. Delete one to make another.", icon: .alert
            ) { toList }
        case .ready:
            if let draft = model.state.draft { form(draft) }
        }
    }

    private var toList: some View {
        Button("Your check-ins") { router.openCheckins() }.buttonStyle(.concept(.secondary, size: .sm))
    }

    private func form(_ draft: CheckinDraft) -> some View {
        VStack(alignment: .leading, spacing: Space.s8) {
            CheckinsPanel {
                ConceptField(
                    label: "Name", text: model.binding(\.name, in: draft), prompt: model.state.nameHint,
                    error: model.state.errors["name"], maxLength: CheckinSetup.nameMax, focus: $isNaming)
            }
            .id(CheckinErrorLine.id("name"))
            CheckinTrackersSection(model: model, draft: draft, stoppedAt: $stoppedAt)
            CheckinScheduleSection(model: model, draft: draft, stoppedAt: $stoppedAt)
            RemindersSection(model: model)
            if !model.state.isNew { CheckinEndSection(model: model, draft: draft, delete: delete) }
        }
        .disabled(model.state.saving)
    }
}

/// Pause this one, or delete it.
private struct CheckinEndSection: View {
    let model: CheckinSetupViewModel
    let draft: CheckinDraft
    let delete: () -> Void
    @State private var isAsking = false
    @Environment(\.layoutMode) private var layout

    var body: some View {
        CheckinsPanel(title: "Pause or delete") {
            VStack(alignment: .leading, spacing: Space.s3) {
                Toggle(isOn: model.binding(\.paused, in: draft)) {
                    CheckboxLabel(
                        "Pause this check-in", description: "It won’t ask, and paused days don’t count against its streak.")
                }
                .toggleStyle(.conceptCheckbox(top: true))
                .padding(.horizontal, 6)
                Button("Delete this check-in") { isAsking = true }
                    .buttonStyle(.concept(.secondary, size: .sm, full: layout == .phone))
            }
        }
        .sheet(isPresented: $isAsking) {
            ConfirmSheet(
                title: "Delete the \(model.name) check-in?",
                message: "Its past check-ins stay in your history, and your trackers keep everything they logged. This device forgets its times.",
                keep: ConfirmAnswer("Keep it") { isAsking = false },
                confirm: ConfirmAnswer("Delete") {
                    isAsking = false
                    delete()
                })
        }
    }
}

/// "Save your changes?"
private struct CheckinLeaveSheet: View {
    let model: CheckinSetupViewModel
    let question: LeaveQuestion<Void>

    var body: some View {
        let isNew = model.state.isNew
        ConfirmSheet(
            title: isNew ? "Create this check-in?" : "Save your changes?",
            message: isNew ? "It isn’t made yet. Leaving now throws it away."
                : "Your changes to the \(model.name) check-in aren’t saved yet.",
            keep: ConfirmAnswer("Discard") {
                model.discard()
                question.settle(true)
            },
            confirm: ConfirmAnswer(isNew ? "Create" : "Save") { question.settle(await model.save()) },
            busyLabel: "Saving", closeLabel: "Keep editing", onClose: { question.settle(false) })
    }
}

/// Save, at the page's foot while there is something to save.
private struct CheckinSaveBar: View {
    let model: CheckinSetupViewModel
    let cancel: () -> Void
    let save: () -> Void
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let state = model.state
        PageBody {
            VStack(alignment: .leading, spacing: Space.s2) {
                if !state.formError.isEmpty {
                    FieldMessages(error: state.formError).saysOnAppear(state.formError)
                }
                ButtonRow(spacing: Space.s2) {
                    Button(state.isNew ? "Cancel" : "Discard", action: cancel)
                        .buttonStyle(.concept(.secondary))
                        .disabled(state.saving)
                    Button(state.isNew ? "Create check-in" : "Save changes", action: save)
                        .buttonStyle(.concept(.primary, full: true, busy: state.saving, busyLabel: "Saving"))
                }
            }
            .padding(.vertical, layout == .phone ? Space.s3 : Space.s4)
        }
        .hairline(.top, Palette.line)
    }
}

extension CheckinSetupViewModel {
    /// A control's hold on one field of the draft.
    func binding<Value>(_ path: WritableKeyPath<CheckinDraft, Value> & Sendable, in draft: CheckinDraft) -> Binding<Value> {
        Binding { self.state.draft?[keyPath: path] ?? draft[keyPath: path] } set: { value in
            self.edit { $0[keyPath: path] = value }
        }
    }
}

/// What stops a group's fields from saving. A refused Save scrolls to it and
/// puts VoiceOver on it.
struct CheckinErrorLine: View {
    /// One of `CheckinSetup.errorOrder`.
    let field: String
    let error: String?
    let stoppedAt: AccessibilityFocusState<String?>.Binding

    nonisolated static func id(_ field: String) -> String { "error-\(field)" }

    var body: some View {
        if let error {
            FieldMessages(error: error)
                .accessibilityElement(children: .combine)
                .accessibilityFocused(stoppedAt, equals: field)
                .id(Self.id(field))
        }
    }
}

@MainActor private enum Typing {
    /// Ends it before a save reads the draft: a stepper keeps a typed number
    /// only as its focus goes.
    static func end() async {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        try? await Task.sleep(for: .milliseconds(50))
    }
}
