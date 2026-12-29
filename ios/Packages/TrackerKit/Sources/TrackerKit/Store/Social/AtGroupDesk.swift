// What the sheets over a group's page share (docs/ios/port/
// 13-screens-social-you.md §6.10): the group as it is held now, what this
// account's roles let it do there, the read a sheet opens on, and one write at
// a time. Each sheet has a model of its own over one of these.
//
//     model.start()                       // as it opens; stop() as it goes
//     if model.isOver { close it }        // the ability, the group or the account went
//     switch model.phase { … }            // .reading, .failed(busy:), .ready
//     if await model.save() == .close { … }

import Observation

/// What a sheet does once its button was pressed.
public enum AtGroupSheetNext: Sendable, Hashable {
    case stay
    /// This field is wrong (`AtGroupProblem.field`): focus goes to it.
    case fix(String)
    case close
}

/// Whether what a sheet opens on is in.
public enum AtGroupSheetPhase: Sendable, Hashable {
    case reading
    /// It couldn't be read. `busy`: Try again is running.
    case failed(busy: Bool)
    case ready
}

/// A sheet over a group's page.
@MainActor public protocol AtGroupSheetModel: AnyObject {
    var desk: AtGroupDesk { get }
    /// Its title, the line under it, and its button.
    var words: AtGroupSheet { get }
    /// As it opens: reads what it shows, where that isn't in yet.
    func start()
    func stop()
}

extension AtGroupSheetModel {
    public func start() { desk.start() }
    public func stop() { desk.stop() }

    public var phase: AtGroupSheetPhase { desk.phase }
    /// Try again.
    public func retry() { desk.read() }

    /// It has nothing left to offer, so it closes: the account can't do this in
    /// the group any more, the group is gone, or another account is in.
    public var isOver: Bool { !desk.isOpen }
    /// A write is on its way: the button is busy, and a press does nothing.
    public var isSaving: Bool { desk.isBusy }
    /// Offline: the button waits, and a press says why.
    public var waits: Bool { !desk.cx.sync.online }
}

@MainActor @Observable public final class AtGroupDesk {
    public let group: String
    private(set) var isBusy = false
    private(set) var isReading = false
    /// The last read of what it opens on came to nothing.
    private(set) var hasFailed = false

    @ObservationIgnored let cx: SocialContext
    @ObservationIgnored private let ticket: SocialContext.Ticket
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let offers: @MainActor (AtGroupEntry, AtGroupAbilities) -> Bool
    @ObservationIgnored private let holds: @MainActor (AtGroupEntry) -> Bool
    @ObservationIgnored private let ask: @MainActor () async -> Bool

    /// - Parameters:
    ///   - offers: Whether this account may do what the sheet is for.
    ///   - holds: Whether what it opens on is in.
    ///   - ask: Reads that; false when it couldn't.
    init(_ cx: SocialContext, _ group: String, offers: @escaping @MainActor (AtGroupEntry, AtGroupAbilities) -> Bool,
         holds: @escaping @MainActor (AtGroupEntry) -> Bool = { _ in true }, ask: @escaping @MainActor () async -> Bool = { true }) {
        self.cx = cx
        self.group = group
        self.offers = offers
        self.holds = holds
        self.ask = ask
        ticket = cx.ticket
    }

    // MARK: The group

    var entry: AtGroupEntry? { cx.groups.groups[group] }
    var roster: AtGroupRoster? { entry?.roster }
    var abilities: AtGroupAbilities { AtGroupAbilities(roster: roster, did: cx.store.did, group: group) }
    var name: String { AtGroups.name(entry?.profile, handle: entry?.handle) }

    var isOpen: Bool {
        guard let entry, isMine, offers(entry, abilities) else { return false }
        // Nothing here can be read until they sign in as the group again.
        return phase == .ready || entry.session?.isSignedIn != false
    }

    /// The account that opened it is still the one here.
    var isMine: Bool { cx.holds(ticket) }

    // MARK: What it opens on

    var phase: AtGroupSheetPhase {
        if let entry, holds(entry) { return .ready }
        return hasFailed ? .failed(busy: isReading) : .reading
    }

    func start() {
        guard !watch.isRunning else { return }
        watch.whenBackOnline(cx.sync) { [weak self] in
            if self?.hasFailed == true { self?.read() }
        }
        if phase != .ready { read() }
    }

    func stop() { watch.stop() }

    func read() {
        guard !isReading, isMine else { return }
        isReading = true
        Task {
            let isRead = await ask()
            isReading = false
            guard isMine else { return }
            hasFailed = !isRead
            // Its page asks them to; the sheet has nothing to show, and goes.
            if !isRead, entry?.session?.isSignedIn == false { say(AtGroups.errorWords(code: "GROUP_SESSION_MISSING")) }
        }
    }

    // MARK: Writing

    func say(_ words: String, _ kind: ToastKind = .info) { cx.toasts.push(words, kind) }

    /// Makes one write. nil where nothing was sent, as another is still out or
    /// the device is offline, which it says; and where the account went
    /// meanwhile, whose answer isn't anyone's here. What fails, the store says.
    func send<Answer: Sendable>(_ write: () async -> Answer) async -> Answer? {
        guard !isBusy, isOpen else { return nil }
        guard cx.sync.online else {
            say(AtGroupPage.needsConnection)
            return nil
        }
        isBusy = true
        defer { isBusy = false }
        let answer = await write()
        return isMine ? answer : nil
    }

    /// `send`, for a write that either lands, which `words` say, or doesn't.
    func save(_ words: String, _ write: () async -> Bool) async -> Bool {
        guard await send(write) == true else { return false }
        say(words, .success)
        return true
    }
}
