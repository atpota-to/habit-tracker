// A group's rules in their order, and the editor of one, in the same sheet
// (docs/ios/port/13-screens-social-you.md §6.10;
// `GroupAdminSheets.jsx#RulesSheet`).

import Observation

@MainActor @Observable public final class AtGroupRulesModel: AtGroupSheetModel {
    /// Which of the two the sheet shows.
    public enum Page: Sendable, Hashable {
        case list
        /// nil: a new one.
        case editor(rule: String?)
    }

    /// Which button is busy.
    public enum Busy: Sendable, Hashable {
        case save, up(String), down(String), remove(String)
    }

    public let desk: AtGroupDesk
    public private(set) var busy: Busy?
    private var asked: Page = .list
    private var draft = AtGroupRuleDraft()
    /// The draft as its editor opened.
    @ObservationIgnored private var opened = AtGroupRuleDraft()
    private var tried = false
    /// Counts the editors opened: a save closes only the one it was made in.
    @ObservationIgnored private var turn = 0

    public init(_ cx: SocialContext, group: String) {
        desk = AtGroupDesk(cx, group, offers: { $1.editRules })
    }

    // MARK: The list

    /// As they are in order, each named by its `rkey`.
    public var rules: [AtGroupRule] { desk.roster?.rules ?? [] }

    /// The editor, while its rule is there.
    public var page: Page {
        guard case .editor(let rkey?) = asked else { return asked }
        return place(of: rkey) == nil ? .list : asked
    }

    private func place(of rkey: String) -> Int? { rules.firstIndex { $0.rkey == rkey } }

    public var words: AtGroupSheet {
        page == .list ? AtGroupAdmin.rules : AtGroupAdmin.ruleEditor(isNew: page == .editor(rule: nil))
    }

    public func canMoveUp(_ rule: AtGroupRule) -> Bool { (place(of: rule.rkey) ?? 0) > 0 }
    public func canMoveDown(_ rule: AtGroupRule) -> Bool { place(of: rule.rkey).map { $0 < rules.count - 1 } ?? false }

    /// "2 of 5"; "" once it is gone.
    public func place(of rule: AtGroupRule) -> String {
        place(of: rule.rkey).map { AtGroupAdmin.place($0 + 1, of: rules.count) } ?? ""
    }

    // The list shows where it went, so nothing is toasted: what they answer is
    // for VoiceOver, nil where it stayed.

    @discardableResult public func moveUp(_ rule: AtGroupRule) async -> String? { await move(rule, by: -1, .up(rule.rkey)) }
    @discardableResult public func moveDown(_ rule: AtGroupRule) async -> String? { await move(rule, by: 1, .down(rule.rkey)) }

    private func move(_ rule: AtGroupRule, by step: Int, _ busy: Busy) async -> String? {
        guard let from = place(of: rule.rkey), rules.indices.contains(from + step),
              await send(busy, { await desk.cx.groups.moveRule(desk.group, from: from, to: from + step) }),
              let to = place(of: rule.rkey) else { return nil }
        return AtGroupAdmin.moved(rule.title, to: AtGroupAdmin.place(to + 1, of: rules.count))
    }

    public func remove(_ rule: AtGroupRule) async {
        if await send(.remove(rule.rkey), { await desk.cx.groups.removeRule(desk.group, rkey: rule.rkey) }) {
            desk.say(AtGroupAdmin.gone(rule.title), .success)
        }
    }

    private func send(_ button: Busy, _ write: () async -> Bool) async -> Bool {
        guard !isSaving else { return false }
        busy = button
        defer { busy = nil }
        return await desk.send(write) == true
    }

    // MARK: The editor

    /// Opens it: nil for a new rule.
    public func open(_ rule: AtGroupRule?) {
        turn += 1
        draft = AtGroupAdmin.ruleDraft(rule)
        opened = draft
        tried = false
        asked = .editor(rule: rule?.rkey)
    }

    /// To the list, with nothing kept.
    public func back() { asked = .list }

    public var title: String {
        get { draft.title }
        set { if newValue != draft.title { draft.title = newValue } }
    }
    public var text: String {
        get { draft.text }
        set { if newValue != draft.text { draft.text = newValue } }
    }

    private var problem: AtGroupProblem? { AtGroups.ruleProblem(draft) }
    /// Under the title, once Save was pressed.
    public var titleError: String? { tried ? problem?.message : nil }

    /// Adds the rule, or saves it, and is back at the list, which shows it.
    public func save() async -> AtGroupSheetNext {
        guard case .editor(let rkey) = page, !isSaving else { return .stay }
        if let problem {
            tried = true
            return .fix(problem.field)
        }
        let draft = draft, opened = opened, turn = turn
        if await send(.save, { await desk.cx.groups.saveRule(desk.group, draft, rkey: rkey, from: opened) }), turn == self.turn { back() }
        return .stay
    }
}
