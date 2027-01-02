// New group's other kind (docs/ios/port/13-screens-social-you.md §6.7;
// `src/screens/groups/NewGroup.jsx`, `NewAtGroupForm.jsx`): which kinds there
// are to choose from, which the app's group host decides, and starting a group
// of its own on it. The private kind is `NewGroupModel`'s, and its page's gate
// comes before both; each keeps its own draft while the other is chosen.

import Observation

@MainActor @Observable public final class NewAtGroupModel {
    public enum Page: Sendable, Hashable {
        /// The form of this kind.
        case form(AtGroupKind)
        /// A group of its own was asked for, and the host it would live on
        /// hasn't answered (`NewAtGroupState.hostLoading`). The other form isn't
        /// shown meanwhile: it would be swapped under whoever had begun to fill
        /// it in (C-294).
        case checking
        /// It couldn't be asked (`NewAtGroupState.hostFailed`). `busy`: Try
        /// again is running.
        case failed(busy: Bool)
    }

    /// What the page does after a press.
    public enum Next: Sendable, Hashable {
        case stay
        case fix(NewAtGroupState.Field)
        /// On to its page.
        case open(did: String)
    }

    public private(set) var state = NewAtGroupState()
    /// The kind chosen, or asked for by whoever opened the page.
    private var kind: AtGroupKind
    private var isAsking = false
    private var hasFailed = false
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()

    public init(_ cx: SocialContext, kind: AtGroupKind = .private) {
        self.cx = cx
        self.kind = kind
    }

    /// Asks which host, once it is known that groups work here and there is a
    /// connection.
    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] in self?.wantsHost ?? false }) { [weak self] in
            if $0 { self?.askHost() }
        }
    }

    public func stop() { watch.stop() }

    // MARK: Which kinds there are

    private var online: Bool { cx.sync.online }

    private var isOff: Bool { cx.groups.status == .off }
    /// `idle`: whether groups work here isn't known yet.
    private var wantsHost: Bool { online && !isOff && cx.groups.status != .idle && cx.groups.host == .unread }

    private func askHost() {
        guard !isAsking else { return }
        isAsking = true
        let ticket = cx.ticket
        Task {
            await cx.groups.loadHost()
            isAsking = false
            if cx.holds(ticket) { hasFailed = cx.groups.host == .unread }
        }
    }

    /// Try again.
    public func retry() {
        if wantsHost { askHost() }
    }

    /// The host a group of its own can be started on.
    private var host: AtGroupHost? {
        guard !isOff, cx.groups.status != .idle, case .at(let host) = cx.groups.host, !domain(of: host).isEmpty else { return nil }
        return host
    }

    private func domain(of host: AtGroupHost) -> String { NewAtGroupState.domain(of: host.domains) }

    /// A group of its own can be started here, as far as the session says: the
    /// page's name doesn't wait for the host.
    public var canOwn: Bool { cx.groups.canStart }

    /// There is a choice of kind.
    public var hasKinds: Bool { host != nil }

    public var page: Page {
        guard kind == .own else { return .form(.private) }
        if host != nil { return .form(.own) }
        // There is none, or groups are off: only the other kind is left.
        guard !isOff, cx.groups.host == .unread else { return .form(.private) }
        return hasFailed || !online ? .failed(busy: isAsking) : .checking
    }

    public func pick(_ kind: AtGroupKind) {
        if !state.busy { self.kind = kind }
    }

    // MARK: The form

    public var name: String {
        get { state.name }
        set { if newValue != state.name { state.edit(name: newValue) } }
    }
    public var address: String {
        get { state.address }
        set { if newValue != state.address { state.edit(address: newValue) } }
    }
    public var about: String {
        get { state.description }
        set { if newValue != state.description { state.edit(description: newValue) } }
    }
    public var isPublic: Bool {
        get { state.isPublic }
        set { if newValue != state.isPublic { state.setPublic(newValue) } }
    }
    public func pick(_ policy: AtGroupJoinPolicy) {
        if policy != state.joinPolicy { state.pick(policy) }
    }

    public var addressHint: String? { host.flatMap { state.addressHint(domain: domain(of: $0)) } }
    /// Where it lives.
    public var note: String { NewAtGroupState.note(host: host?.host) }
    /// The line over the button, "" for none.
    public var why: String { state.why(online: online) }

    // MARK: Making it

    public func create() async -> Next {
        guard page == .form(.own), let host else { return .stay }
        switch state.create(domain: domain(of: host), online: online) {
        case .ignored: return .stay
        case .fix(let field): return .fix(field)
        case .create(let plan):
            let ticket = cx.ticket
            let result = await cx.groups.startGroup(address: plan.address, domain: plan.domain, name: plan.name, description: plan.description,
                                                    joinPolicy: plan.joinPolicy, isProfilePublic: plan.isPublic)
            return went(state.landed(cx.holds(ticket) ? .init(result) : .stale))
        }
    }

    private func went(_ landing: NewAtGroupState.Landing) -> Next {
        switch landing {
        case .nothing: return .stay
        case .refused(let field): return field.map { .fix($0) } ?? .stay
        case .made(let did, _, let toast):
            cx.toasts.push(toast, .success)
            return .open(did: did)
        }
    }
}

private extension NewAtGroupState.Answer {
    init(_ result: AtGroupStore.StartResult) {
        switch result {
        case .made(let did): self = .made(did: did)
        // No words: the account went while it was being made.
        case .failed(let words, let code): self = words.isEmpty && code == nil ? .stale : .refused(words, code: code)
        }
    }
}
