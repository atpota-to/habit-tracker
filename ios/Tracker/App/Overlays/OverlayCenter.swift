// The app-wide sheets, opened from any code (docs/ios/port/11-screens-home-checkin.md
// §2.8; `src/app/overlays.js`): the log sheet, the Bluesky composer, a report,
// a workout's import, the accounts, a book or a film. The rules are TrackerKit's
// `OverlayQueue`; this holds the stack and says which is up. `OverlayHost`
// draws it.
//
// The composer waits: a request for it is held while a check-in's cards are up
// or anything else is open, and the oldest comes out once nothing is in its way.

import Observation
import TrackerKit

/// What an overlay was opened with.
nonisolated enum OverlayPayload: Sendable {
    case compose(SharePayload)
    /// No tracker: the picker first. `rkey` with `edit`: History's Edit.
    case log(trackerUri: String?, date: String?, rkey: String?, edit: Bool)
    case report(ReportTarget)
    case importFile(trackerUri: String)
    case accounts(intent: AccountsIntent?)
    /// `uri`: the book or film log to edit; `film`: a watchlist row's work.
    case library(trackerUri: String, uri: String?, film: FilmWork?)

    var kind: OverlayQueue.Kind {
        switch self {
        case .compose: .compose
        case .log: .log
        case .report: .report
        case .importFile: .import
        case .accounts: .accounts
        case .library: .library
        }
    }
}

typealias AppOverlay = OverlayQueue.Overlay<OverlayPayload>

@MainActor @Observable final class OverlayCenter {
    private var stack = OverlayQueue.Stack<OverlayPayload>()
    /// The page showing, as a web path (`AppRouter.currentPath`).
    @ObservationIgnored var route: () -> String? = { nil }
    /// Nobody is signed in: every overlay acts as the account, so none is drawn.
    @ObservationIgnored var isSignedOut: () -> Bool = { false }
    /// A post the composer won't take (nothing in it, or something in a private
    /// space): it never comes up, and this says why.
    @ObservationIgnored var refuses: (SharePayload) -> Bool = { _ in false }

    /// The sheet that is down while a page behind it asks something.
    private var aside: String?
    /// What the open sheets keep, by their ids.
    @ObservationIgnored private var kept: [String: AnyObject] = [:]

    var open: [AppOverlay] { stack.open }
    var held: [AppOverlay] { stack.held }

    /// The one drawn: the newest open, and none while one stands aside.
    var presented: AppOverlay? { aside == nil ? stack.open.last : nil }

    @discardableResult
    private func open(_ payload: OverlayPayload) -> String {
        let id = stack.open(payload.kind, payload: payload)
        settle()
        return id
    }

    // MARK: Opening

    /// The log sheet: a tracker's, or the picker with none; `date` is the day
    /// it starts on, and `rkey` with `edit` the entry History edits.
    @discardableResult
    func openLogSheet(trackerUri: String? = nil, date: String? = nil, rkey: String? = nil, edit: Bool = false) -> String {
        open(.log(trackerUri: trackerUri, date: date, rkey: rkey, edit: edit))
    }

    @discardableResult
    func openReport(_ target: ReportTarget) -> String { open(.report(target)) }

    /// A workout's Import from a file.
    @discardableResult
    func openImportSheet(_ trackerUri: String) -> String { open(.importFile(trackerUri: trackerUri)) }

    /// The Accounts sheet; `.add` opens it on Add an account.
    @discardableResult
    func openAccounts(intent: AccountsIntent? = nil) -> String { open(.accounts(intent: intent)) }

    /// A Books or Films tracker's sheet.
    @discardableResult
    func openLibrarySheet(_ trackerUri: String, uri: String? = nil, film: FilmWork? = nil) -> String {
        open(.library(trackerUri: trackerUri, uri: uri, film: film))
    }

    /// The composer's requests (`ComposeRequests.setHandler`).
    func openCompose(_ payload: SharePayload) {
        stack.hold(.compose(payload))
        settle()
    }

    /// The web's `setOverlayBusy`, which holds off an update of the app while a
    /// sheet has work in it. An App Store update never reloads a running app, so
    /// this does nothing; it stays a no-op so a screen can be ported line by
    /// line (C-186).
    func setOverlayBusy(_ id: String?, _ isBusy: Bool) {}

    // MARK: Standing aside

    /// What a sheet keeps while it is open, drawn or not: made once.
    func state<State: AnyObject>(of id: String, _ make: () -> State) -> State {
        if let state = kept[id] as? State { return state }
        let state = make()
        kept[id] = state
        return state
    }

    /// Takes a sheet down for a page behind it to ask something, which it
    /// couldn't under one. It is still open: a held post waits for it.
    func standAside(_ id: String) {
        if stack.open.contains(where: { $0.id == id }) { aside = id }
    }

    /// Puts it up again as it was, unless it has been closed.
    func comeBack(_ id: String) {
        if aside == id { aside = nil }
    }

    // MARK: Closing

    func close(_ id: String) {
        stack.close(id)
        forget { $0 == id }
        settle()
    }

    private func forget(_ gone: (String) -> Bool) {
        kept = kept.filter { !gone($0.key) }
        if let aside, gone(aside) { self.aside = nil }
    }

    /// What a sheet was to show couldn't be made: it goes, and a toast says so
    /// (`OverlayBoundary`).
    func closeUnopened(_ id: String, online: Bool, toasts: ToastCenter) {
        close(id)
        let words = online ? "Couldn’t open that. Try again."
            : "That needs a connection the first time. Try again when you’re back online."
        toasts.push(words, .error, ttl: .seconds(5))
    }

    /// A sign-out and every change of account: a request held for one account
    /// never opens as the next.
    func closeAll() {
        stack.closeAll()
        forget { _ in true }
    }

    /// After a change of page, or of what is open: lets out the oldest held
    /// request once nothing is in its way.
    func settle() {
        if isSignedOut() {
            stack.closeSignedOut()
            forget { id in !stack.open.contains { $0.id == id } }
        } else {
            while !stack.held.isEmpty, !stack.holdsCompose(route: route()) {
                stack.release()
                guard let next = stack.open.last, case .compose(let payload) = next.payload, refuses(payload) else { return }
                stack.close(next.id)
            }
        }
    }
}
