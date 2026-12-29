// A group's rules in their order, that order as it is changed, and the editor
// of one, in the same sheet (docs/ios/port/13-screens-social-you.md §6.10;
// `GroupAdminSheets.jsx#RulesSheet`).

import Observation

@MainActor @Observable public final class AtGroupRulesModel: AtGroupSheetModel {
    /// Which of the three the sheet shows.
    public enum Page: Sendable, Hashable {
        case list, order
        /// nil: a new one.
        case editor(rule: String?)
    }

    public let desk: AtGroupDesk
    /// The write on its way takes the rule away.
    public private(set) var isRemoving = false
    private var asked: Page = .list
    /// The order as it was left here, by `rkey`; empty until one is moved.
    private var order: [String] = []
    /// Its save was refused, and some of it may have been written.
    private var isRefused = false
    private var draft = AtGroupRuleDraft()
    /// The draft as its editor opened.
    @ObservationIgnored private var opened = AtGroupRuleDraft()
    private var tried = false
    /// Counts the pages opened: a save closes only the one it was made in.
    @ObservationIgnored private var turn = 0

    public init(_ cx: SocialContext, group: String) {
        desk = AtGroupDesk(cx, group, offers: { $1.editRules })
    }

    // MARK: The list

    /// As members see them, each named by its `rkey`.
    public var rules: [AtGroupRule] { desk.roster?.rules ?? [] }

    /// The editor while its rule is there, and the order while there is one to
    /// change.
    public var page: Page {
        switch asked {
        case .list, .editor(nil): asked
        case .order: hasOrder ? asked : .list
        case .editor(let rkey?): rule(rkey) == nil ? .list : asked
        }
    }

    private func rule(_ rkey: String) -> AtGroupRule? { rules.first { $0.rkey == rkey } }

    public var words: AtGroupSheet {
        switch page {
        case .list: AtGroupAdmin.rules
        case .order: AtGroupAdmin.ruleOrder
        case .editor(let rkey): AtGroupAdmin.ruleEditor(isNew: rkey == nil)
        }
    }

    /// There is an order to change.
    public var hasOrder: Bool { rules.count > 1 }

    /// To the list, with nothing kept.
    public func back() {
        asked = .list
        order = []
        isRefused = false
    }

    // MARK: Their order

    public func openOrder() {
        back()
        turn += 1
        asked = .order
    }

    /// The rules as they were left here. One that has gone since leaves them,
    /// and a new one comes after the others.
    public var ordered: [AtGroupRule] { AtGroups.inOrder(rules, by: order) }

    /// "2 of 5"; "" once it is gone.
    public func place(of rule: AtGroupRule) -> String {
        let ordered = ordered
        return ordered.firstIndex { $0.rkey == rule.rkey }.map { AtGroupAdmin.place($0 + 1, of: ordered.count) } ?? ""
    }

    /// One place up (-1) or down (1). It goes no further than here until Save.
    ///
    /// - Returns: what to say to VoiceOver; nil where it stays.
    public func move(_ rkey: String, by delta: Int) -> String? {
        take(CheckinSetup.moveIn(ordered.map(\.rkey), uri: rkey, delta: delta)?.list, rkey)
    }

    /// Dragged to stand before `next`, or last.
    public func drop(_ rkey: String, before next: String?) -> String? {
        take(CheckinSetup.dropIn(ordered.map(\.rkey), uri: rkey, before: next)?.list, rkey)
    }

    /// What is on its way is what will be shown.
    private func take(_ next: [String]?, _ rkey: String) -> String? {
        guard page == .order, !isSaving, let next, let rule = rule(rkey) else { return nil }
        order = next
        return AtGroupAdmin.moved(rule.title, to: place(of: rule))
    }

    /// It isn't the order the list shows. Nor is one that was refused done, though
    /// what was written of it may have put the list so.
    public var canSaveOrder: Bool { isRefused || ordered.map(\.rkey) != rules.map(\.rkey) }

    /// Saves it, and is back at the list, which shows it.
    public func saveOrder() async {
        guard page == .order, canSaveOrder else { return }
        let rkeys = ordered.map(\.rkey), turn = turn
        let isSaved = await desk.send { await desk.cx.groups.setRuleOrder(desk.group, rkeys) }
        guard turn == self.turn, let isSaved else { return }
        if isSaved { back() } else { isRefused = page == .order }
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
        if await desk.send({ await desk.cx.groups.saveRule(desk.group, draft, rkey: rkey, from: opened) }) == true, turn == self.turn { back() }
        return .stay
    }

    /// Remove this rule shows: never for a new one.
    public var hasRemove: Bool {
        if case .editor(_?) = page { true } else { false }
    }

    /// Takes the rule away, and is back at the list.
    public func remove() async {
        guard case .editor(let rkey?) = page, let rule = rule(rkey), !isSaving else { return }
        isRemoving = true
        defer { isRemoving = false }
        let turn = turn
        let isGone = await desk.save(AtGroupAdmin.gone(rule.title)) { await desk.cx.groups.removeRule(desk.group, rkey: rkey) }
        if isGone, turn == self.turn { back() }
    }
}
