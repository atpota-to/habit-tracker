// Counting a number tracker from another app's records, in its settings
// (docs/ios/port/12-screens-trackers.md §10.9; the web's
// `ConnectionSection.jsx`): what it counts now, the form that changes it, and
// the way to stop. It is written at once, not with the page's Save.

import SwiftUI
import TrackerKit

struct ConnectionSection: View {
    let model: TrackerSettingsViewModel
    /// The page's own Save is showing, so this one's steps down: one ink
    /// button to a page.
    let pageIsDirty: Bool
    let bare: Bool
    @State private var isDisconnecting = false
    @AccessibilityFocusState private var isAtAction: Bool
    @Environment(SyncStatus.self) private var sync
    @Environment(TrackerStore.self) private var store
    @Environment(\.storeClock) private var clock

    var body: some View {
        MinuteClock { now in
            let tracker = model.tracker, editor = model.connection
            let at = editor.standing(tracker, entries: model.entries, now: now)
            SettingsSection(.connection, bare: bare) {
                if editor.state.isEditing, let draft = editor.state.draft {
                    form(at, draft)
                } else if at.isConnected {
                    connected(at)
                } else {
                    notConnected(at)
                }
            }
        }
        .sheet(isPresented: $isDisconnecting) {
            let ask = ConnectionWords.confirmDisconnect(SettingsWords.name(model.tracker))
            ConfirmSheet(
                title: ask.title, message: ask.detail, keep: ConfirmAnswer(ask.keep) { isDisconnecting = false },
                confirm: ConfirmAnswer(ask.go) {
                    isDisconnecting = false
                    model.connection.disconnect()
                    isAtAction = true
                })
        }
    }

    // MARK: The form

    @ViewBuilder private func form(_ at: ConnectionStanding, _ draft: ConnectionDraft) -> some View {
        let editor = model.connection, state = editor.state, shapes = state.shapes(at)
        // Another source starts again from today, as a first connection does.
        let isSettings = at.isConnected && !ConnectionForm.changesSource(at.connection, draft)
        ConnectionFields(
            connection: Binding { editor.state.draft ?? draft } set: { editor.edit($0) }, onSource: editor.pickSource, onMetric: editor.pickMetric,
            scale: shapes ? state.saveScale(at) : at.storedScale, unit: shapes ? state.unit : at.tracker.tracker.unit ?? "",
            color: TrackerLabels.colorIdOf(at.tracker), standing: ConnectionPast(
                connectedAt: isSettings ? at.connection?.connectedAt : nil, backfilledAt: isSettings ? at.connection?.backfilledAt : nil,
                isChanged: state.isChanged(at), isCounted: at.isAgain),
            past: { ConnectionWords.bringInPast(at, state, $0, online: sync.online, dates: dates) }, onPast: { editor.importsPast = $0 },
            isLocked: at.isLocked, tries: editor.tries, headingLevel: bare ? 2 : 3, shape: { if shapes { shape(at, draft) } })
        let notes = ConnectionWords.notes(
            at, state, checkins: store.checkinList, device: model.health, cal: clock.cal, locale: clock.locale)
        ForEach(notes, id: \.self) { FormNote($0) }
        if editor.tries > 0, !state.blocker.isEmpty { FormNote("\(state.blocker).").saysOnAppear("\(state.blocker).") }
        FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) {
            Button("Cancel") {
                editor.cancel()
                isAtAction = true
            }
            .buttonStyle(.concept(.secondary, size: .sm))
            .disabled(state.isSaving)
            Button(ConnectionWords.save(at)) {
                Task { if await editor.save(at) { isAtAction = true } }
            }
            .buttonStyle(.concept(
                pageIsDirty ? .secondary : .primary, size: .sm, busy: state.isSaving, busyLabel: ConnectionWords.saving(at)))
        }
        if !sync.online, !at.isConnected { FormNote(ConnectionWords.startsOnline) }
    }

    /// The unit, and how precise where there is a choice or one that was made.
    private func shape(_ at: ConnectionStanding, _ draft: ConnectionDraft) -> some View {
        let editor = model.connection, saved = editor.state.saveScale(at)
        return FormPair {
            ConceptField(
                label: "Unit", text: Binding { editor.unit } set: { editor.unit = $0 }, prompt: ConnectionForm.autoUnitHint(draft),
                maxLength: ColumnEditor.unitMax
            )
            .formShare(least: 96)
            .accessibilitySortPriority(1)
            if ConnectionWords.asksPrecision(at, editor.state) {
                Group {
                    if let lock = ConnectionWords.precisionLock(at, dates: dates) {
                        PrecisionField(scale: saved, isLocked: true, note: lock) { _ in }
                    } else {
                        PrecisionField(scale: editor.scale, note: nil) { editor.scale = $0 }
                    }
                }
                .formShare(least: 200, weight: 2)
            }
        }
    }

    private var dates: Dates { Dates(cal: clock.cal, words: DateWords(locale: clock.locale, cal: clock.cal)) }

    // MARK: Connected, or not

    @ViewBuilder private func connected(_ at: ConnectionStanding) -> some View {
        let editor = model.connection, online = sync.online
        // The web's to count, and to change (00's I-171): here it can be read, and stopped.
        let isOnWeb = Connections.isLinked(at.connection?.raw)
        let rows = ConnectionForm.summaryRows(
            at.connection, pastFrom: ConnectionForm.pastFrom(at.connection, model.entries), cal: clock.cal, locale: clock.locale)
        VStack(spacing: 0) {
            ForEach(rows) { ReadRow(title: $0.title, value: $0.value, isLast: $0.id == rows.last?.id) }
        }
        FormNote(isOnWeb ? ConnectionWords.connectedOnWeb : ConnectionWords.connected(online: online))
        FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) {
            if !isOnWeb {
                Button(ConnectionWords.change) { editor.begin(at) }
                    .buttonStyle(.concept(.secondary, size: .sm))
                    .accessibilityFocused($isAtAction)
                Button(ConnectionWords.bringIn, action: editor.bringInPast)
                    .buttonStyle(.concept(.secondary, size: .sm, busy: editor.isBackfilling, busyLabel: ConnectionWords.bringingIn))
                    .disabled(!online)
            }
            Button(ConnectionWords.disconnect) { isDisconnecting = true }
                .buttonStyle(.concept(.secondary, size: .sm))
        }
    }

    @ViewBuilder private func notConnected(_ at: ConnectionStanding) -> some View {
        ReadRow(title: ConnectionWords.row, value: ConnectionWords.standing(at), isLast: true)
        Group {
            if let connect = ConnectionWords.connect(at) {
                Button(connect) { model.connection.begin(at) }
            } else {
                Button(ConnectionWords.newTracker) { model.tools.router.openCreate(kind: .auto) }
            }
        }
        .buttonStyle(.concept(.secondary, size: .sm))
        .accessibilityFocused($isAtAction)
    }
}
