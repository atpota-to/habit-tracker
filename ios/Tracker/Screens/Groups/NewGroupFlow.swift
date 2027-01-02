// New group or circle (docs/ios/port/13-screens-social-you.md §6.7;
// `src/screens/groups/NewGroup.jsx`; not drawn: Start something together's
// language), on one page: which kind, where a group of its own can be started
// (`NewAtGroupForm` has that one's fields), or else a circle's name, the
// people in it, and who can read what it keeps. Making a circle is several
// writes over the network at once, so where they stop part way a page says what
// is missing, and where an answer was lost it looks again before a second one
// can be made. One of its own is a single call to its host.

import SwiftUI
import TrackerKit

struct NewGroupFlow: View {
    /// Made once: the kind asked for is handed over the once.
    private struct Models { let made: NewGroupModel, own: NewAtGroupModel }
    @State private var models: Models?
    @Environment(\.social) private var social
    @Environment(AppRouter.self) private var router

    var body: some View {
        Group { if let models { NewGroupPage(model: models.made, own: models.own) } else { Palette.canvas.ignoresSafeArea() } }
            .onAppear {
                guard models == nil, let social else { return }
                models = Models(made: NewGroupModel(social), own: NewAtGroupModel(social, kind: router.hints.takeNewGroupKind() ?? .private))
            }
    }
}

private struct NewGroupPage: View {
    let model: NewGroupModel
    let own: NewAtGroupModel
    @State private var question = LeaveQuestion<Void>()
    @Environment(AppRouter.self) private var router
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        let page = model.page
        FocusScreen(NewGroupState.title(own: own.canOwn), exit: exit(page), title: NewGroupState.title(own: own.canOwn)) {
            switch page {
            case .form: form
            case .checking: NewGroupChecking(title: isOwn ? NewAtGroupState.heading : NewGroupState.heading, words: NewGroupState.checking)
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
        .onAppear { own.start() }
        .onDisappear { own.stop() }
        .asksBeforeLeaving(
            when: { [model, own] in Self.isOwn(model, own) ? own.state.hasDraft : model.state.hasDraft },
            ask: { [question] in await question.ask() })
        .sheet(isPresented: Binding(get: { question.isUp }, set: { if !$0 { question.settle(false) } })) {
            ConfirmSheet(
                title: isOwn ? own.state.leaveTitle : model.state.leaveTitle, message: NewChallengeState.leaveLine,
                keep: ConfirmAnswer(NewChallengeState.leaveKeep) { question.settle(false) },
                confirm: ConfirmAnswer(NewChallengeState.leaveGo) { question.settle(true) }, closeLabel: NewChallengeState.leaveClose)
        }
    }

    /// A group of its own is what is being made, or was asked for. A private
    /// one that stopped part way comes before it.
    private static func isOwn(_ model: NewGroupModel, _ own: NewAtGroupModel) -> Bool {
        switch model.page {
        case .form, .checking: own.page != .form(.private)
        case .half, .unsure, .noAnswer, .off: false
        }
    }

    private var isOwn: Bool { Self.isOwn(model, own) }

    @ViewBuilder private var form: some View {
        switch own.page {
        case .form(let kind): NewGroupForm(model: model, own: own, kind: kind, make: make, makeOwn: makeOwn)
        case .checking: NewGroupChecking(title: NewAtGroupState.heading, words: NewAtGroupState.hostLoading)
        case .failed(let busy):
            NewGroupColumns {
                VStack(alignment: .leading, spacing: 14) {
                    NewGroupTitle(NewAtGroupState.heading)
                    GroupReadFailed(NewAtGroupState.hostFailed, busy: busy) { own.retry() }
                }
            }
        }
    }

    private func exit(_ page: NewGroupState.Page) -> FocusExit {
        switch page {
        case .form, .checking: FocusExit(NewGroupState.cancel, accessibilityLabel: NewGroupState.cancelLabel(own: own.canOwn)) { leave() }
        case .half(let words), .unsure(let words), .noAnswer(let words), .off(let words):
            FocusExit(words.exit, accessibilityLabel: words.exitLabel(own: own.canOwn)) { leave() }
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

    private func makeOwn() async -> NewAtGroupModel.Next {
        let here = router.pageHere()
        let next = await own.create()
        if case .open(let did) = next, here() { router.openGroup(did, replace: true) }
        return next
    }

    private func go(_ next: NewGroupModel.Next) {
        guard case .open(let uri, let waiting, let name) = next else { return }
        router.openGroup(uri, handoff: waiting.isEmpty && name == nil ? nil : GroupHandoff(people: waiting, name: name), replace: true)
    }
}

// MARK: - The form

/// Either kind's: one page, so the choice between them stays put as the rest
/// changes under it.
private struct NewGroupForm: View {
    let model: NewGroupModel
    let own: NewAtGroupModel
    let kind: AtGroupKind
    let make: (() async -> NewGroupModel.Next) async -> NewGroupModel.Next
    let makeOwn: () async -> NewAtGroupModel.Next
    @FocusState private var isNaming: Bool
    @FocusState private var ownField: NewAtGroupState.Field?
    @Environment(\.layoutMode) private var layout
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        NewGroupColumns(hasBeside: kind == .private) {
            VStack(alignment: .leading, spacing: layout == .phone ? 14 : 18) {
                NewGroupTitle(own.hasKinds ? NewAtGroupState.heading : NewGroupState.heading)
                if own.hasKinds { NewGroupKinds(model: own, kind: kind).disabled(model.state.busy || own.state.busy) }
                switch kind {
                case .own: NewAtGroupFields(model: own, focus: $ownField)
                case .private: NewPrivateGroupFields(model: model, isNaming: $isNaming, create: create)
                }
            }
        } foot: {
            switch kind {
            case .own: foot(own.why, own.state.buttonLabel, NewAtGroupState.busyLabel, busy: own.state.busy)
            case .private: foot(model.why, model.state.buttonLabel, NewGroupState.busyLabel, busy: model.state.busy)
            }
        } beside: {
            if kind == .private { NewGroupPreview(row: model.state.preview) }
        }
    }

    private func foot(_ why: String, _ label: String, _ busyLabel: String, busy: Bool) -> some View {
        NewGroupFoot(status: why) {
            Button(label, action: create)
                .buttonStyle(.concept(.primary, full: true, kbd: layout == .phone ? nil : "Return", busy: busy, busyLabel: busyLabel))
                .disabled(!sync.online)
                .accessibilityHint(Text(verbatim: why))
                .keyboardShortcut(.defaultAction)
        }
    }

    private func create() {
        Task {
            switch kind {
            case .own: if case .fix(let field) = await makeOwn() { ownField = field }
            case .private: if await make(model.create) == .name { isNaming = true }
            }
        }
    }
}

private struct NewPrivateGroupFields: View {
    @Bindable var model: NewGroupModel
    let isNaming: FocusState<Bool>.Binding
    let create: () -> Void

    var body: some View {
        ConceptField(label: "Name", text: $model.name, prompt: "", error: model.nameError, maxLength: SpacesView.groupNameMax, focus: isNaming)
            .keptOverFoot(while: isNaming.wrappedValue, saying: model.nameError)
            .submitLabel(.done)
            .onSubmit(create)
            .onChange(of: model.picker.state.chosen) { model.peopleChanged() }
        PeoplePicker(label: "Who’s in it", hint: NewGroupState.peopleHint, model: model.picker)
        PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) { Text(verbatim: NewGroupState.membersNote) }
            .padding(.horizontal, Space.s1)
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

/// Whether it can be made here is being asked.
private struct NewGroupChecking: View {
    let title: String
    let words: String

    var body: some View {
        NewGroupColumns {
            VStack(alignment: .leading, spacing: 14) {
                NewGroupTitle(title)
                LoadingRegion(label: words) { SkeletonText(lines: 3) }
            }
        }
    }
}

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
    let hasBeside: Bool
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

    init(hasBeside: Bool = false, @ViewBuilder content: () -> Content, @ViewBuilder foot: () -> Foot = { EmptyView() },
         @ViewBuilder beside: () -> Beside = { EmptyView() }) {
        self.hasBeside = hasBeside
        self.content = content()
        self.foot = foot()
        self.beside = beside()
    }

    var body: some View {
        ScrollViewReader { scroller in page.environment(\.pageScroller, scroller) }
    }

    private var page: some View {
        let hasFoot = Foot.self != EmptyView.self
        return ScrollView {
            columns {
                VStack(alignment: .leading, spacing: 0) {
                    content
                    if !isPhone { foot.padding(.top, 28).padding(.bottom, Space.s6) }
                }
                .frame(maxWidth: isPhone ? .infinity : nil, alignment: .leading)
                // A field's label is in line with the words beside the form.
                .environment(\.controlsShareALine, !isPhone && hasBeside && !textSize.isAccessibilitySize)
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
