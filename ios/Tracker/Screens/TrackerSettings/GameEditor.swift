// A game's scorecard settings (docs/ios/port/12-screens-trackers.md §10.5.5;
// the web's `GameEditor.jsx`): what to start from, whether it is played against
// someone, the score columns, which one adds up to the score, who wins, and who
// decides a match's result. TrackerKit's `GameEditor` holds the rules.

import SwiftUI
import TrackerKit

struct GameFields: View {
    let form: DraftForm

    /// The scorecard as it is now.
    private var editor: GameEditor {
        GameEditor(
            form.draft.config, matches: form.locks?.game == true ? form.locks?.count ?? 0 : 0,
            storedKeys: form.standing?.storedKeys ?? [])
    }

    var body: some View {
        let editor = editor
        FormStack {
            if !editor.lock.format {
                SelectMenu(
                    label: "Start from", lead: "Start from", look: .outline, options: GameEditor.templates,
                    selection: Binding { editor.template } set: { id in
                        if let config = GameEditor.start(from: id, makeId: generateRkey) { set(config) }
                    })
            }
            played(editor)
            if editor.cricket {
                FormNote(GameEditor.cricketNote)
            } else {
                columns(editor)
                scoreRow(editor)
                if editor.asksWhoWins {
                    radios(GameEditor.winnerTitle, GameEditor.winners, value: editor.winner.rawValue) { value in
                        if let direction = ScoringDirection(rawValue: value) { set(editor.wins(direction)) }
                    }
                }
            }
            FormGroup(label: GameEditor.deciderTitle) {
                segmented(GameEditor.deciderTitle, editor.deciders, value: editor.decider) { value in
                    form.edit { $0.with(\.config.resultMode, GameResultMode(rawValue: value)) }
                }
                if editor.lock.format { FormNote(GameEditor.pastResults) }
            }
        }
    }

    private func set(_ config: DraftConfig) { form.edit { $0.with(\.config, config) } }

    @ViewBuilder private func played(_ editor: GameEditor) -> some View {
        if editor.lock.format {
            FormTight {
                ReadRow(title: "Played", value: editor.playedWords)
                LockLine(editor.lock.words)
            }
        } else {
            radios("Played", GameEditor.formats, value: editor.format.rawValue) { value in
                if let format = GameFormat(rawValue: value) { set(editor.played(format)) }
            }
        }
    }

    private func columns(_ editor: GameEditor) -> some View {
        let rows = Binding { form.draft.config.roundFields ?? [] } set: { set(self.editor.columns($0)) }
        return FormStack {
            ColumnList(
                noun: .score, rows: rows, lockedKeys: form.locks?.game == true ? form.locks?.fieldKeys ?? [] : [],
                storedKeys: form.standing?.storedKeys ?? [], keptKey: editor.keptKey
            ) { edited, index, isLocked in
                let row = edited.wrappedValue, change = { (next: FieldDraftRow) in edited.wrappedValue = next }
                ColumnType(row: row, noun: .score, isLocked: isLocked, onChange: change)
                if row.type.isEmpty || row.type == "number" || row.type == "duration" {
                    FormPair {
                        if row.type != "duration" {
                            ConceptField(
                                label: "Unit", text: edited.unit, prompt: ColumnEditor.unitExample(row, index: index, noun: .score),
                                maxLength: ColumnEditor.unitMax
                            )
                            .formShare(least: 96)
                            .accessibilitySortPriority(1)
                        }
                        ColumnPrecision(row: row, isLocked: isLocked, onChange: change).formShare(least: 200, weight: 2)
                    }
                }
                ColumnAnswers(row: row, isLocked: isLocked, onChange: change)
                RequiredCheckbox(row: row, onChange: change)
            }
        }
    }

    @ViewBuilder private func scoreRow(_ editor: GameEditor) -> some View {
        switch editor.scoreRow {
        case .fixed(let name, let note)?:
            FormTight {
                ReadRow(title: GameEditor.scoreTitle, value: name)
                LockLine(note)
            }
        case .choose(let value, let options)?:
            SelectMenu(
                label: GameEditor.scoreTitle, lead: GameEditor.scoreTitle, look: .outline, options: options,
                selection: Binding { value } set: { set(editor.scores(with: $0)) })
        case nil: EmptyView()
        }
    }

    private func radios(_ title: String, _ options: [SelectOption], value: String, onChange: @escaping (String) -> Void) -> some View {
        FormGroup(label: title) { segmented(title, options, value: value, onChange: onChange) }
    }

    private func segmented(_ title: String, _ options: [SelectOption], value: String, onChange: @escaping (String) -> Void) -> some View {
        Segmented(
            kind: .radio, items: options.map { SegmentItem(value: $0.value, title: $0.label) }, selection: value,
            onChange: onChange, label: title)
    }
}
