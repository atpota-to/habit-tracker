// The app-wide sheets, and when the Bluesky composer waits
// (docs/ios/port/11-screens-home-checkin.md §2.8; `src/app/overlays.js`,
// `OverlayHost.jsx`). `OverlayCenter` (the app) holds a `Stack` and presents
// its newest open overlay. Not ported (C-186): `findOverlay` and the busy
// flags, which defer a web app's reload.

import Foundation

public enum OverlayQueue {
    public enum Kind: String, Sendable, Hashable, CaseIterable {
        /// The Bluesky composer.
        case compose
        /// The log sheet.
        case log
        /// The sheet behind the tab bar's plus (web D-73).
        case add
        case report
        /// A moderator's confirm before an account is kept off feeds or no
        /// longer shown (web D-66).
        case moderate
        /// A workout's Import from a file (P8.6).
        case `import`
        /// Switching and adding accounts (P9.1).
        case accounts
        /// A book or a film (P10).
        case library
        /// Who can see a health tracker about to be copied (D-35).
        case who
    }

    /// `OVERLAY_NEEDS_ACCOUNT`: the kinds that act as the account, so none is
    /// drawn signed out (D-22). All of them, today.
    public static let needsAccount: [Kind] = [.compose, .log, .add, .report, .moderate, .import, .accounts, .library, .who]

    /// `holdsCompose`: whether the composer waits: while the check-in's cards
    /// are on screen (its summary counts as the end) or anything is open.
    public static func holdsCompose(route: String?, openCount: Int) -> Bool {
        if openCount > 0 { return true }
        let parts = PathText.segments(PathText.rooted(PathText.beforeQuery(route ?? "")))
        return parts.count == 3 && PathText.same(parts[1], "check-in") && !parts[2].isEmpty
    }

    /// One overlay: what it is and what it was opened with. The payloads are
    /// their screens' own (the log sheet's tracker and day, a report's
    /// target), so the app says what they are.
    public struct Overlay<Payload: Sendable>: Sendable, Identifiable {
        /// `ov{n}`.
        public let id: String
        public let kind: Kind
        public let payload: Payload
    }

    /// The open overlays, oldest first, and the composer requests held until
    /// nothing is in their way.
    public struct Stack<Payload: Sendable>: Sendable {
        public private(set) var open: [Overlay<Payload>] = []
        public private(set) var held: [Overlay<Payload>] = []
        /// Open and held overlays count together, and an id is never reused.
        private var count = 0

        public init() {}

        private mutating func make(_ kind: Kind, _ payload: Payload) -> Overlay<Payload> {
            count += 1
            return Overlay(id: "ov\(count)", kind: kind, payload: payload)
        }

        /// `openOverlay`: opens one now; its id.
        @discardableResult
        public mutating func open(_ kind: Kind, payload: Payload) -> String {
            let overlay = make(kind, payload)
            open.append(overlay)
            return overlay.id
        }

        /// `composeHandler`: a composer request always waits for `release`.
        @discardableResult
        public mutating func hold(_ payload: Payload) -> String {
            let overlay = make(.compose, payload)
            held.append(overlay)
            return overlay.id
        }

        /// `holdsCompose` over what is open here.
        public func holdsCompose(route: String?) -> Bool {
            OverlayQueue.holdsCompose(route: route, openCount: open.count)
        }

        /// `releaseHeld`: opens the oldest held request; its id, or nil when
        /// none waits.
        @discardableResult
        public mutating func release() -> String? {
            guard !held.isEmpty else { return nil }
            let overlay = held.removeFirst()
            open.append(overlay)
            return overlay.id
        }

        /// `closeOverlay`: an id not open closes nothing.
        public mutating func close(_ id: String) {
            open.removeAll { $0.id == id }
        }

        /// `closeAllOverlays`, on signing out and on every change of account:
        /// a request held for one account never opens as the next.
        public mutating func closeAll() {
            open = []
            held = []
        }

        /// Signed out (D-22): what is held comes out too, and every kind that
        /// needs an account closes before it draws, so nothing holds the
        /// queue back.
        public mutating func closeSignedOut() {
            open = (open + held).filter { !needsAccount.contains($0.kind) }
            held = []
        }
    }
}

/// What the Accounts sheet opens on.
public enum AccountsIntent: String, Sendable, Hashable {
    /// Add an account.
    case add
}
