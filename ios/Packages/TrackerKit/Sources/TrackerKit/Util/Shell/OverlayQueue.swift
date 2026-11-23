// app/overlays.js and the two effects of app/OverlayHost.jsx (11 §2.8): the
// sheets that can open over any screen, as one value. The app's
// `OverlayCenter` holds one of these and draws the first open overlay.
//
// The Bluesky composer must never interrupt a check-in: a request that
// arrives while the check-in's cards are on screen, or while another
// overlay is open, is held, and opens once the cards are gone (the summary
// counts as the end) and nothing else is open.
//
// The web's `busy` flag only puts off a reload for a new build. It is kept
// so the queue reads as the web's does; nothing native asks for it.

/// What an overlay draws: the Bluesky composer, the log sheet, the report
/// sheet.
public enum OverlayKind: String, Sendable, Hashable, CaseIterable {
    case compose, log, report

    /// OverlayHost.jsx#NEEDS_ACCOUNT: every kind drawn today writes or acts
    /// as the account, so none opens for a visitor who is not signed in.
    public var needsAccount: Bool { true }
}

/// The rule that holds the composer back (overlays.js#holdsCompose). It
/// reads no queue, so it stands outside `OverlayQueue<Payload>`: a caller
/// with no payload type in hand can ask it.
public enum OverlayRules {
    /// holdsCompose: whether a composer request should wait. True while the
    /// check-in's cards are on screen (the check-in, not its summary) and
    /// while any other overlay is open.
    public static func holdsCompose(route: FlowKind?, openCount: Int) -> Bool {
        route == .checkin || openCount > 0
    }

    /// holdsCompose, from the address on screen: the cards are up at
    /// `/check-in/:id`, with or without a trailing slash, and not at
    /// `/check-in/:id/done`.
    public static func holdsCompose(path: String, openCount: Int) -> Bool {
        holdsCompose(route: RouteParser.flowOf(path), openCount: openCount)
    }
}

/// One overlay of an `OverlayQueue`, open or held.
public struct QueuedOverlay<Payload>: Identifiable {
    /// `ov1`, `ov2`, … from one counter that open and held overlays share,
    /// and that never starts again.
    public let id: String
    public let kind: OverlayKind
    public let payload: Payload
    /// The overlay holds a draft.
    public internal(set) var busy: Bool
}

/// The open overlays and the held ones, oldest first.
public struct OverlayQueue<Payload> {
    public private(set) var open: [QueuedOverlay<Payload>] = []
    public private(set) var held: [QueuedOverlay<Payload>] = []
    private var seq = 0

    public init() {}

    // MARK: The store

    /// openOverlay: open an overlay now. Returns its id.
    @discardableResult
    public mutating func open(_ kind: OverlayKind, _ payload: Payload) -> String {
        let id = nextID()
        open.append(QueuedOverlay(id: id, kind: kind, payload: payload, busy: false))
        return id
    }

    /// closeOverlay: close one overlay. Nothing happens when it is gone
    /// already, or only held.
    public mutating func close(_ id: String) {
        open.removeAll { $0.id == id }
    }

    /// closeAllOverlays: close everything, the held ones too (sign-out).
    public mutating func closeAll() {
        open.removeAll()
        held.removeAll()
    }

    /// setOverlayBusy.
    public mutating func setBusy(_ id: String, _ busy: Bool = true) {
        guard let index = open.firstIndex(where: { $0.id == id }) else { return }
        open[index].busy = busy
    }

    /// overlaysBusy: whether any open overlay holds a draft.
    public var isBusy: Bool {
        open.contains(where: \.busy)
    }

    /// holdOverlay: queue an overlay to open when nothing holds it. Returns
    /// its id. Every composer request comes in this way
    /// (overlays.js#composeHandler).
    @discardableResult
    public mutating func hold(_ kind: OverlayKind, _ payload: Payload) -> String {
        let id = nextID()
        held.append(QueuedOverlay(id: id, kind: kind, payload: payload, busy: false))
        return id
    }

    /// releaseHeld: move the oldest held overlay to open. Returns its id,
    /// or nil when none is held.
    @discardableResult
    public mutating func releaseHeld() -> String? {
        guard !held.isEmpty else { return nil }
        let first = held.removeFirst()
        open.append(first)
        return first.id
    }

    // MARK: The hold

    /// holdsCompose for this queue: `OverlayRules.holdsCompose` with what
    /// is open here.
    public func holdsCompose(route: FlowKind?) -> Bool {
        OverlayRules.holdsCompose(route: route, openCount: open.count)
    }

    /// OverlayHost's two effects, run until nothing changes. Call it after
    /// every change of route, of sign-in state and of the queue.
    ///
    /// The oldest held overlay opens at the first moment nothing holds it.
    /// Signed out, an open overlay that needs an account is closed at once,
    /// before it draws; the held ones are released into `open` and closed
    /// there too, so nothing holds the queue back.
    public mutating func settle(route: FlowKind?, signedOut: Bool) {
        while true {
            if !held.isEmpty, !holdsCompose(route: route) {
                releaseHeld()
                continue
            }
            if signedOut, open.contains(where: \.kind.needsAccount) {
                open.removeAll(where: \.kind.needsAccount)
                continue
            }
            return
        }
    }

    private mutating func nextID() -> String {
        seq += 1
        return "ov\(seq)"
    }
}

extension QueuedOverlay: Sendable where Payload: Sendable {}
extension OverlayQueue: Sendable where Payload: Sendable {}
extension QueuedOverlay: Equatable where Payload: Equatable {}
extension OverlayQueue: Equatable where Payload: Equatable {}
