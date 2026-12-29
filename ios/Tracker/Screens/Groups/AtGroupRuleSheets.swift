// Rules, over an Atmosphere Group's page (docs/ios/port/
// 13-screens-social-you.md §6.10; `GroupAdminSheets.jsx#RulesSheet`): the list
// of them, and in its place the order they stand in or the editor of one.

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
            case .order: RuleOrder(model: model)
            case .editor: RuleEditor(model: model)
            }
        }
        // A page whose rules went doesn't come back by itself with new ones.
        .onChange(of: model.page) { if $1 == .list { model.back() } }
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
                VStack(alignment: .leading, spacing: Space.s4) {
                    ConceptList(label: words.title) {
                        ForEach(rules) { rule in
                            ListRow(title: rule.title, subtitle: rule.text.isEmpty ? nil : rule.text, target: .perform { model.open(rule) })
                                .placed(model.place(of: rule))
                        }
                    }
                    if model.hasOrder {
                        Button(AtGroupAdmin.ruleOrder.title) { model.openOrder() }
                            .buttonStyle(.concept(.secondary, size: .sm))
                            .padding(.horizontal, 6)
                    }
                }
            }
        } footer: {
            Button(AtGroupAdmin.done) { dismiss() }.buttonStyle(.concept(.secondary))
            Button(words.go) { model.open(nil) }.buttonStyle(.concept(.primary, full: true))
        }
    }
}

/// Their order: a press or a drag moves a rule here, and Save sends it.
private struct RuleOrder: View {
    let model: AtGroupRulesModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let words = model.words, rules = model.ordered
        SheetScaffold(title: words.title, closeDisabled: model.isSaving) {
            GroupSheetBody {
                ConceptList(label: AtGroupAdmin.rules.title) {
                    ForEach(rules) { rule in
                        RuleOrderRow(
                            title: rule.title, place: model.place(of: rule), isFirst: rule.id == rules.first?.id, isLast: rule.id == rules.last?.id
                        ) { say(model.move(rule.rkey, by: $0)) }
                    }
                    .reorderable()
                }
                .reorderContainer(for: AtGroupRule.self) { change in
                    guard let moved = change.sources.first else { return }
                    say(model.drop(moved, before: change.destination.position.next))
                }
                .animation(Motion.card.unless(reduceMotion), value: rules.map(\.id))
            }
        } footer: {
            Button(AtGroupAdmin.back) { model.back() }.buttonStyle(.concept(.secondary))
            GroupSheetGo(words: words, isBusy: model.isSaving) { Task { await model.saveOrder() } }.disabled(!model.canSaveOrder)
        }
    }

    /// Over what VoiceOver says of the button pressed.
    private func say(_ words: String?) {
        guard let words else { return }
        var said = AttributedString(words)
        said.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(said).post()
    }
}

/// A rule's title, then up and down. Holding it drags it, and VoiceOver hears
/// its place and moves it from the row too.
private struct RuleOrderRow: View {
    let title: String
    let place: String
    let isFirst: Bool
    let isLast: Bool
    /// -1 is up, 1 down.
    let move: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // At the largest text the buttons go under the title.
        let isLarge = textSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Space.s2))
        layout {
            // As tall as a check-in's, with room round the buttons.
            ListRow(title: title, size: .lg).placed(place)
                .accessibilityActions {
                    if !isFirst { Button("Move up") { move(-1) } }
                    if !isLast { Button("Move down") { move(1) } }
                }
                // Before its buttons, which are as tall as it.
                .accessibilitySortPriority(1)
            MoveButtons(name: title, isFirst: isFirst, isLast: isLast, place: place, move: move)
                .padding(isLarge ? EdgeInsets(top: 0, leading: 6, bottom: 10, trailing: 0) : EdgeInsets())
        }
        .accessibilityElement(children: .contain)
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
                if model.hasRemove {
                    GroupSheetRemove(words: AtGroupAdmin.removeRule, isBusy: model.isRemoving) { Task { await model.remove() } }
                }
            }
        } footer: {
            Button(AtGroupAdmin.back) { model.back() }.buttonStyle(.concept(.secondary))
            GroupSheetGo(words: model.words, isBusy: model.isSaving && !model.isRemoving) {
                Task { if case .fix(let field) = await model.save() { focus = field } }
            }
        }
        .onAppear { if hasKeyboard { focus = "title" } }
    }
}
