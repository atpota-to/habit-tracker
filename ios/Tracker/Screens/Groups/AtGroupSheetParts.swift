// What the sheets that run an Atmosphere Group share (docs/ios/port/
// 13-screens-social-you.md §6.10; `GroupAdminSheets.jsx`): what they open on
// while it is read or couldn't be, the one press at their foot, and roles to
// tick. Each has an `AtGroupSheetModel`, which says the words.

import SwiftUI
import TrackerKit

/// A sheet that changes one thing: Cancel, and the press that sends it.
///
///     GroupSettingSheet(model: model, canGo: model.canSave) { await model.save() } content: { … }
struct GroupSettingSheet<Model: AtGroupSheetModel, Content: View>: View {
    private let model: Model
    private let reading: String
    private let failed: ReadFailure
    private let canGo: Bool
    private let go: () async -> AtGroupSheetNext
    private let fix: (_ field: String) -> Void
    private let content: Content
    @Environment(\.dismiss) private var dismiss

    /// - Parameters:
    ///   - reading: Said while what it opens on is read.
    ///   - failed: Said where that couldn't be read.
    ///   - canGo: There is something to send.
    ///   - go: Sends it.
    ///   - fix: Takes the keyboard to a field that is wrong.
    init(
        model: Model, reading: String = AtGroupAdmin.settingsLoading, failed: ReadFailure = AtGroupAdmin.settingsFailed,
        canGo: Bool, go: @escaping () async -> AtGroupSheetNext, fix: @escaping (_ field: String) -> Void = { _ in },
        @ViewBuilder content: () -> Content
    ) {
        self.model = model
        self.reading = reading
        self.failed = failed
        self.canGo = canGo
        self.go = go
        self.fix = fix
        self.content = content()
    }

    var body: some View {
        let words = model.words
        SheetScaffold(title: words.title, description: words.line.isEmpty ? nil : words.line, closeDisabled: model.isSaving) {
            switch model.phase {
            case .reading: LoadingRegion(label: reading) { SkeletonText(lines: 2) }.padding(.horizontal, 6)
            case .failed(let busy): GroupReadFailed(failed, busy: busy) { model.retry() }
            case .ready: GroupSheetBody { content }
            }
        } footer: {
            Button(AtGroupAdmin.cancel) { dismiss() }.buttonStyle(.concept(.secondary))
            GroupSheetGo(words: words, isBusy: model.isSaving, action: send).disabled(!canGo)
        }
        .runs(model)
    }

    private func send() {
        Task {
            switch await go() {
            case .stay: break
            case .fix(let field): fix(field)
            case .close: dismiss()
            }
        }
    }
}

/// A sheet with two pages, a list and the editor of one thing in it, which take
/// each other's place.
struct GroupSheetPages<Model: AtGroupSheetModel, Page: Equatable, Content: View>: View {
    let model: Model
    let page: Page
    @ViewBuilder let content: Content
    @State private var title = SheetTitleFocus()

    var body: some View {
        // In a stack, so that a page coming or going isn't the sheet doing so.
        VStack(spacing: 0) { content }
            .runs(model)
            // VoiceOver starts again at the new page's title.
            .onChange(of: page) { title.take() }
            .environment(title)
    }
}

/// What a sheet holds, and offline that it needs a connection.
struct GroupSheetBody<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            content
            if !sync.online { SheetLine(AtGroupPage.needsConnection) }
        }
    }
}

/// The press that sends it. Offline it stays in reach, and says why it waits.
struct GroupSheetGo: View {
    let words: AtGroupSheet
    let isBusy: Bool
    let action: () -> Void
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        Button(words.go, action: action)
            .buttonStyle(.concept(.primary, full: true, busy: isBusy, busyLabel: words.busy, waits: !sync.online))
            .accessibilityHint(Text(verbatim: sync.online ? "" : AtGroupPage.needsConnection))
    }
}

/// Takes away what an editor is open on, under its fields. `problem`: why it
/// can't go yet, under the button, which stays in reach.
struct GroupSheetRemove: View {
    let words: (label: String, busy: String)
    let isBusy: Bool
    var problem: String?
    let action: () -> Void
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            Button(words.label, action: action)
                .buttonStyle(.concept(.secondary, size: .sm, busy: isBusy, busyLabel: words.busy, waits: problem != nil || !sync.online))
                .accessibilityHint(Text(verbatim: problem ?? (sync.online ? "" : AtGroupPage.needsConnection)))
                .padding(.horizontal, 6)
            if let problem { AtGroupSmall(problem) }
        }
    }
}

/// Roles to tick, one under another.
struct RoleBoxes: View {
    private let legend: String
    private let hideLegend: Bool
    private let hint: String?
    private let boxes: [AtGroupRoleBox]
    private let set: (_ role: String, _ isOn: Bool) -> Void

    init(
        legend: String = AtGroupAdmin.rolesTitle, hideLegend: Bool = false, hint: String? = nil, _ boxes: [AtGroupRoleBox],
        set: @escaping (_ role: String, _ isOn: Bool) -> Void
    ) {
        self.legend = legend
        self.hideLegend = hideLegend
        self.hint = hint
        self.boxes = boxes
        self.set = set
    }

    var body: some View {
        CheckboxList(legend: legend, hideLegend: hideLegend, hint: hint) {
            ForEach(boxes) { box in
                Toggle(isOn: Binding { box.isOn } set: { set(box.id, $0) }) {
                    CheckboxLabel(box.label, description: box.note.isEmpty ? nil : box.note)
                }
                .toggleStyle(.conceptCheckbox(row: true))
                .disabled(!box.isOpen)
            }
        }
    }
}

extension View {
    /// Runs a sheet's model while it is up. The sheet goes with what it is for:
    /// your roles there, the group, or your account.
    func runs(_ model: some AtGroupSheetModel) -> some View { modifier(RunsGroupSheet(model: model)) }
}

private struct RunsGroupSheet<Model: AtGroupSheetModel>: ViewModifier {
    let model: Model
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .onAppear { model.start() }
            .onDisappear { model.stop() }
            .onChange(of: model.isOver, initial: true) { _, isOver in if isOver { dismiss() } }
    }
}
