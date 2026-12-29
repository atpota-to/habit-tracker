// Rules, over an Atmosphere Group's page (docs/ios/port/
// 13-screens-social-you.md §6.10; `GroupAdminSheets.jsx#RulesSheet`): the list
// of them in their order, and in its place the editor of one.

import SwiftUI
import TrackerKit

/// Its rules.
struct GroupRulesSheet: View {
    @State private var model: AtGroupRulesModel

    init(_ social: SocialContext, group: String) {
        _model = State(initialValue: AtGroupRulesModel(social, group: group))
    }

    var body: some View {
        GroupSheetPages(model: model, page: model.page) {
            switch model.page {
            case .list: RuleList(model: model)
            case .editor: RuleEditor(model: model)
            }
        }
    }
}

private struct RuleList: View {
    let model: AtGroupRulesModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let words = model.words, rules = model.rules
        SheetScaffold(title: words.title, description: words.line) {
            if rules.isEmpty {
                SheetLine(AtGroupAdmin.noRules)
            } else {
                GroupSheetBody {
                    VStack(spacing: 0) {
                        ForEach(rules) { rule in
                            RuleRow(model: model, rule: rule)
                                .padding(.top, rule.id == rules.first?.id ? 0 : Space.s1)
                                .padding(.bottom, Space.s3)
                                .hairline(.bottom, rule.id == rules.last?.id ? .clear : Palette.rule)
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(verbatim: words.title))
                }
            }
        } footer: {
            Button(AtGroupAdmin.done) { dismiss() }.buttonStyle(.concept(.secondary))
            Button(words.go) { model.open(nil) }.buttonStyle(.concept(.primary, full: true))
        }
    }
}

/// A rule, which opens its editor. What moves and removes it goes under it, so
/// its words keep the row's width. VoiceOver hears its place among them, and
/// moves it from the row too.
private struct RuleRow: View {
    let model: AtGroupRulesModel
    let rule: AtGroupRule
    /// How often VoiceOver was handed to each move.
    @State private var turns: [Move: Int] = [:]
    @Environment(SyncStatus.self) private var sync
    @Environment(SheetTitleFocus.self) private var title: SheetTitleFocus?

    private enum Move { case up, down }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ListRow(title: rule.title, subtitle: rule.text.isEmpty ? nil : rule.text, target: .perform { model.open(rule) })
                .placed(model.place(of: rule))
                .accessibilityActions {
                    if model.canMoveUp(rule) { Button(AtGroupAdmin.moveUp) { move(.up, stays: true) } }
                    if model.canMoveDown(rule) { Button(AtGroupAdmin.moveDown) { move(.down, stays: true) } }
                }
            FlowLayout(spacing: Space.s2) {
                if model.canMoveUp(rule) {
                    button(AtGroupAdmin.moveUp, busy: .up(rule.rkey), AtGroupAdmin.moving) { move(.up) }
                        .takesVoiceOver(turns[.up] ?? 0)
                }
                if model.canMoveDown(rule) {
                    button(AtGroupAdmin.moveDown, busy: .down(rule.rkey), AtGroupAdmin.moving) { move(.down) }
                        .takesVoiceOver(turns[.down] ?? 0)
                }
                button(AtGroupAdmin.removeRule.label, busy: .remove(rule.rkey), AtGroupAdmin.removeRule.busy, action: remove)
            }
            .padding(.horizontal, 6)
        }
    }

    private func button(_ label: String, busy: AtGroupRulesModel.Busy, _ busyLabel: String, action: @escaping () -> Void) -> some View {
        Button(label, action: action)
            .buttonStyle(.concept(.text, size: .sm, busy: model.busy == busy, busyLabel: busyLabel, waits: !sync.online))
            .accessibilityLabel(Text(verbatim: AtGroupAdmin.ruleSpoken(label, rule.title)))
            .accessibilityHint(Text(verbatim: sync.online ? "" : AtGroupPage.needsConnection))
    }

    /// The rule goes from under VoiceOver, which stays with the button that moved
    /// it, or at either end, where that goes, with the other one; `stays` where it
    /// was the row that moved it.
    private func move(_ way: Move, stays: Bool = false) {
        Task {
            guard let words = way == .up ? await model.moveUp(rule) : await model.moveDown(rule) else { return }
            var said = AttributedString(words)
            said.accessibilitySpeechAnnouncementPriority = .high
            AccessibilityNotification.Announcement(said).post()
            guard !stays else { return }
            // Once the rows are where they go.
            try? await Task.sleep(for: .milliseconds(50))
            let next: Move = way == .up ? (model.canMoveUp(rule) ? .up : .down) : (model.canMoveDown(rule) ? .down : .up)
            turns[next, default: 0] += 1
        }
    }

    /// The rule takes its buttons with it: VoiceOver starts again at the title.
    private func remove() {
        Task {
            await model.remove(rule)
            if !model.rules.contains(where: { $0.id == rule.id }) { title?.take() }
        }
    }
}

private struct RuleEditor: View {
    @Bindable var model: AtGroupRulesModel
    /// `AtGroupProblem.field`.
    @FocusState private var focus: String?
    @Environment(\.hardwareKeyboard) private var hasKeyboard

    var body: some View {
        SheetScaffold(title: model.words.title, closeDisabled: model.isSaving) {
            GroupSheetBody {
                ConceptField(label: AtGroupAdmin.ruleTitleLabel, text: $model.title, error: model.titleError, maxLength: AtGrp.nameMax)
                    .focused($focus, equals: "title")
                ConceptTextArea(label: AtGroupAdmin.ruleTextLabel, text: $model.text, minLines: 3, maxLength: AtGrp.descriptionMax)
            }
        } footer: {
            Button(AtGroupAdmin.back) { model.back() }.buttonStyle(.concept(.secondary))
            GroupSheetGo(words: model.words, isBusy: model.isSaving) {
                Task { if case .fix(let field) = await model.save() { focus = field } }
            }
        }
        .onAppear { if hasKeyboard { focus = "title" } }
    }
}
