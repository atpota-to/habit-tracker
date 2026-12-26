// New group (docs/ios/port/13-screens-social-you.md §6.7;
// `src/screens/groups/NewGroup.jsx`; not drawn: Start something together's
// language): its name, the people in it, and who can read what it keeps, on one
// page. Making it is several writes over the network at once, so where they stop
// part way a page says what is missing, and where an answer was lost it looks
// again before a second group can be made.

import SwiftUI
import TrackerKit

struct NewGroupFlow: View {
    @Environment(\.social) private var social

    var body: some View {
        if let social { NewGroupPage(social) }
    }
}

private struct NewGroupPage: View {
    @State private var model: NewGroupModel
    @State private var question = LeaveQuestion<Void>()
    @Environment(AppRouter.self) private var router
    @Environment(SyncStatus.self) private var sync

    init(_ social: SocialContext) {
        _model = State(initialValue: NewGroupModel(social))
    }

    var body: some View {
        let page = model.page
        FocusScreen(NewGroupState.title, exit: exit(page), title: NewGroupState.title) {
            switch page {
            case .form: NewGroupForm(model: model, make: make)
            case .checking:
                NewGroupColumns {
                    VStack(alignment: .leading, spacing: 14) {
                        NewGroupTitle(NewGroupState.heading)
                        LoadingRegion(label: NewGroupState.checking) { SkeletonText(lines: 3) }
                    }
                }
            case .half(let words):
                NewGroupStatePage(words: words, isBusy: model.state.busy, isOnline: sync.online) { await make(model.finish) } beside: {
                    Button(NewGroupState.asIsLabel) { go(model.openAsIs()) }
                        .buttonStyle(.concept(.secondary))
                        .disabled(model.state.busy)
                }
            case .unsure(let words):
                NewGroupStatePage(words: words, isBusy: model.state.busy, isOnline: sync.online) { await model.checkMade() }
            case .noAnswer(let words):
                NewGroupStatePage(words: words, isBusy: model.state.busy, isOnline: sync.online) { await model.checkSupport() }
            case .off(let words):
                NewGroupStatePage(words: words, isBusy: false, isOnline: sync.online) { router.openSpaces() }
            }
        }
        .asksBeforeLeaving(when: { [model] in model.state.hasDraft }, ask: { [question] in await question.ask() })
        .sheet(isPresented: Binding(get: { question.isUp }, set: { if !$0 { question.settle(false) } })) {
            ConfirmSheet(
                title: model.state.leaveTitle, message: NewChallengeState.leaveLine,
                keep: ConfirmAnswer(NewChallengeState.leaveKeep) { question.settle(false) },
                confirm: ConfirmAnswer(NewChallengeState.leaveGo) { question.settle(true) }, closeLabel: NewChallengeState.leaveClose)
        }
    }

    private func exit(_ page: NewGroupState.Page) -> FocusExit {
        switch page {
        case .form, .checking: FocusExit(NewGroupState.cancel, accessibilityLabel: NewGroupState.cancelLabel) { leave() }
        case .half(let words), .unsure(let words), .noAnswer(let words), .off(let words):
            FocusExit(words.exit, accessibilityLabel: words.exitLabel) { leave() }
        }
    }

    private func leave() { router.goBack() }

    /// One left while it was being made isn't opened over where you went: it
    /// only says it is ready.
    @discardableResult
    private func make(_ press: () async -> NewGroupModel.Next) async -> NewGroupModel.Next {
        let here = router.pageHere()
        let next = await press()
        if here() { go(next) }
        return next
    }

    private func go(_ next: NewGroupModel.Next) {
        guard case .open(let uri, let waiting, let name) = next else { return }
        router.openGroup(uri, handoff: waiting.isEmpty && name == nil ? nil : GroupHandoff(people: waiting, name: name), replace: true)
    }
}

// MARK: - The form

private struct NewGroupForm: View {
    @Bindable var model: NewGroupModel
    let make: (() async -> NewGroupModel.Next) async -> NewGroupModel.Next
    @FocusState private var isNaming: Bool
    @Environment(\.layoutMode) private var layout
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        NewGroupColumns {
            VStack(alignment: .leading, spacing: layout == .phone ? 14 : 18) {
                NewGroupTitle(NewGroupState.heading)
                ConceptField(label: "Name", text: $model.name, prompt: "", error: model.nameError, maxLength: SpacesView.groupNameMax, focus: $isNaming)
                    .submitLabel(.done)
                    .onSubmit(create)
                PeoplePicker(label: "Who’s in it", hint: NewGroupState.peopleHint, model: model.picker)
                PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) { Text(verbatim: NewGroupState.membersNote) }
                    .padding(.horizontal, Space.s1)
            }
        } foot: {
            let why = model.why
            NewGroupFoot(status: why) {
                Button(model.state.buttonLabel, action: create)
                    .buttonStyle(.concept(
                        .primary, full: true, kbd: layout == .phone ? nil : "Return", busy: model.state.busy, busyLabel: NewGroupState.busyLabel))
                    .disabled(!sync.online)
                    .accessibilityHint(Text(verbatim: why))
                    .keyboardShortcut(.defaultAction)
            }
        } beside: {
            NewGroupPreview(row: model.state.preview)
        }
        .onChange(of: model.picker.state.chosen) { model.peopleChanged() }
    }

    private func create() {
        Task {
            if await make(model.create) == .name { isNaming = true }
        }
    }
}

/// On iPad: its row, as Groups and challenges will show it.
private struct NewGroupPreview: View {
    let row: (title: String, line: String)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: "How it will look").type(.secondary, weight: .heavy).foregroundStyle(Palette.ink)
                .heading(2)
                .padding(EdgeInsets(top: 6, leading: Space.s1, bottom: Space.s1, trailing: Space.s1))
            ConceptCard(pad: .list) {
                if let row {
                    ConceptList(label: "Preview") {
                        ListRow(title: row.title, subtitle: row.line) { RowIcon(icon: .lock, tone: .neutral) }
                    }
                } else {
                    Text(verbatim: NewGroupState.previewEmpty).type(.caption).foregroundStyle(Palette.dim).padding(.bottom, Space.s3)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "How it will look"))
    }
}

// MARK: - The pages in its place

/// A title, a line and what to do about it.
private struct NewGroupStatePage<Beside: View>: View {
    let words: NewGroupState.StatePage
    let isBusy: Bool
    let isOnline: Bool
    let act: () async -> Void
    @ViewBuilder let beside: Beside
    @Environment(\.layoutMode) private var layout

    init(words: NewGroupState.StatePage, isBusy: Bool, isOnline: Bool, act: @escaping () async -> Void,
         @ViewBuilder beside: () -> Beside = { EmptyView() }) {
        self.words = words
        self.isBusy = isBusy
        self.isOnline = isOnline
        self.act = act
        self.beside = beside()
    }

    var body: some View {
        NewGroupColumns {
            VStack(alignment: .leading, spacing: 14) {
                NewGroupTitle(words.title)
                Text(verbatim: words.line).type(.body, weight: .medium).foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, layout == .phone ? 6 : 0)
            }
        } foot: {
            NewGroupFoot(status: words.status) {
                beside
                Button(words.action) { Task { await act() } }
                    .buttonStyle(.concept(.primary, full: true, busy: isBusy, busyLabel: words.busyLabel))
                    .disabled(words.needsConnection && !isOnline)
                    .accessibilityHint(Text(verbatim: words.status))
            }
        }
        // It took the form's place.
        .id(words.title)
    }
}

// MARK: - Its frame

private struct NewGroupTitle: View {
    private let words: String
    @Environment(\.layoutMode) private var layout
    @AccessibilityFocusState private var isRead: Bool

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words).type(layout == .phone ? .flowTitle : .flowTitlePad).foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .heading(1)
            .accessibilityFocused($isRead)
            .padding(.horizontal, layout == .phone ? 6 : 0)
            .pageTitle()
            // A page of it took another's place.
            .onAppear { isRead = true }
    }
}

extension GroupHandoff {
    /// What New group couldn't finish, for the group's page.
    nonisolated init(people: [PickedPerson], name: String?) {
        self.init(add: people.map { PersonRef(did: $0.did, handle: $0.handle, name: $0.displayName) }, name: name)
    }

    nonisolated var people: [PickedPerson] {
        add.compactMap { person in
            person.did.map { PickedPerson(did: $0, handle: person.handle ?? "", displayName: person.name ?? "") }
        }
    }
}

/// The line over the buttons, and the buttons.
private struct NewGroupFoot<Buttons: View>: View {
    let status: String
    @ViewBuilder let buttons: Buttons
    @Environment(\.layoutMode) private var layout

    var body: some View {
        VStack(alignment: layout == .phone ? .center : .leading, spacing: Space.s2) {
            if !status.isEmpty {
                Text(verbatim: status).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                    .multilineTextAlignment(layout == .phone ? .center : .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ButtonRow(spacing: Space.s2) { buttons }
        }
        .frame(maxWidth: .infinity)
        .saysOnAppear(status.isEmpty ? nil : status)
    }
}

/// A phone's page with its foot under the thumb; on iPad the form and what is
/// beside it, centred, the foot under the form.
private struct NewGroupColumns<Content: View, Foot: View, Beside: View>: View {
    @ViewBuilder let content: Content
    @ViewBuilder let foot: Foot
    @ViewBuilder let beside: Beside
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

    /// Side by side, or at the largest text sizes, where half the page holds a
    /// word or two to the line, one under the other. A phone has the form alone.
    private var columns: AnyLayout {
        isPhone || textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s4)) : AnyLayout(FormBesideLayout())
    }

    private var isPhone: Bool { layout == .phone }

    init(@ViewBuilder content: () -> Content, @ViewBuilder foot: () -> Foot = { EmptyView() },
         @ViewBuilder beside: () -> Beside = { EmptyView() }) {
        self.content = content()
        self.foot = foot()
        self.beside = beside()
    }

    var body: some View {
        let hasFoot = Foot.self != EmptyView.self
        ScrollView {
            columns {
                VStack(alignment: .leading, spacing: 0) {
                    content
                    if !isPhone { foot.padding(.top, 28).padding(.bottom, Space.s6) }
                }
                .frame(maxWidth: isPhone ? .infinity : nil, alignment: .leading)
                // A field's label is in line with the words beside the form.
                .environment(\.controlsShareALine, !isPhone && Beside.self != EmptyView.self && !textSize.isAccessibilitySize)
                // Read whole before what stands beside it, whose top is higher
                // than the first field's.
                .accessibilityElement(children: .contain)
                .accessibilitySortPriority(1)
                if !isPhone { beside }
            }
            .padding(isPhone
                ? EdgeInsets(top: 18, leading: Space.gutter, bottom: Space.s6, trailing: Space.gutter)
                : EdgeInsets(top: Space.s10, leading: Space.s8, bottom: Space.s12, trailing: Space.s8))
        }
        .scrollDismissesKeyboard(isPhone ? .interactively : .automatic)
        .scrollFoot(endPadding: isPhone && hasFoot ? Space.s6 : 0, isShown: isPhone && hasFoot) {
            foot.padding(.horizontal, Space.gutter).padding(.vertical, Space.s3).footHairline()
        }
    }
}

/// The form, at most 520 wide, and what is beside it, at most 360, together in
/// the middle; in a window too narrow for both, one under the other.
nonisolated struct FormBesideLayout: Layout {
    struct Columns: Equatable { var form: CGFloat, beside: CGFloat, gap: CGFloat, wraps = false }

    func columns(in width: CGFloat, count: Int) -> Columns {
        guard count > 1 else { return Columns(form: min(width, 520), beside: 0, gap: 0) }
        let gap = min(max(width * 0.05 - 24, 24), 40), spare = (width - gap - 660) / 2
        guard spare >= 0 else {
            let form = min(width, 520)
            return Columns(form: form, beside: min(form, 360), gap: gap, wraps: true)
        }
        return Columns(form: min(360 + spare, 520), beside: min(300 + spare, 360), gap: gap)
    }

    private func width(_ proposal: ProposedViewSize) -> CGFloat {
        proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 920
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = width(proposal), columns = columns(in: width, count: subviews.count)
        let heights = zip(subviews, [columns.form, columns.beside]).map {
            $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height
        }
        return CGSize(width: width, height: columns.wraps ? heights.reduce(columns.gap, +) : heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let columns = columns(in: bounds.width, count: subviews.count)
        var x = bounds.midX - (columns.wraps ? columns.form : columns.form + columns.gap + columns.beside) / 2, y = bounds.minY
        for (subview, width) in zip(subviews, [columns.form, columns.beside]) {
            let size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: width, height: size.height))
            if columns.wraps { y += size.height + columns.gap } else { x += width + columns.gap }
        }
    }
}
