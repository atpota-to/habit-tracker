// The app-wide sheets, opened from any code (docs/ios/port/11-screens-home-checkin.md
// §2.8; `src/app/overlays.js`): the log sheet, the one behind the tab bar's
// plus, the Bluesky composer, a report, a moderator's confirm,
// a workout's import, the accounts, a book or a film, who can see a health
// tracker about to be copied. The rules are TrackerKit's
// `OverlayQueue`; this holds the stack and says which is up. `OverlayHost`
// draws it.
//
// The composer waits: a request for it is held while a check-in's cards are up
// or anything else is open, and the oldest comes out once nothing is in its way.

import Observation
import SwiftUI
import TrackerKit

/// What an overlay was opened with.
nonisolated enum OverlayPayload: Sendable {
    case compose(SharePayload)
    /// No tracker: the picker first. `rkey` with `edit`: History's Edit.
    case log(trackerUri: String?, date: String?, rkey: String?, edit: Bool)
    /// The tab bar's plus: log or start something (web D-71).
    case add
    case report(ReportTarget)
    /// A moderator's confirm before an account is kept off feeds or no longer
    /// shown (web D-66): what it is done to, and the choice.
    case moderate(ReportTarget, ModeratorChoice)
    case importFile(trackerUri: String)
    case accounts(intent: AccountsIntent?)
    /// `uri`: the book or film log to edit; `film`: a watchlist row's work.
    case library(trackerUri: String, uri: String?, film: FilmWork?)
    /// Who can see a health tracker about to be copied; the copy is made with
    /// the answer.
    case who(WhoCanSeeAsk, answer: @MainActor @Sendable (WhoCanSeeAsk.Answer) -> Void)

    var kind: OverlayQueue.Kind {
        switch self {
        case .compose: .compose
        case .log: .log
        case .add: .add
        case .report: .report
        case .moderate: .moderate
        case .importFile: .import
        case .accounts: .accounts
        case .library: .library
        case .who: .who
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

    /// The sheet behind the tab bar's plus. Pressed twice it is still one sheet.
    @discardableResult
    func openAddSheet() -> String { open.last { $0.kind == .add }?.id ?? open(.add) }

    @discardableResult
    func openReport(_ target: ReportTarget) -> String { open(.report(target)) }

    /// A moderator's confirm (`overlays.js#openModerate`).
    @discardableResult
    func openModerate(_ target: ReportTarget, _ choice: ModeratorChoice) -> String { open(.moderate(target, choice)) }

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

    /// Before a health tracker is copied (D-35): `answer` runs once who can see
    /// the copy is picked, and never when the sheet is put away.
    @discardableResult
    func askWhoCanSee(_ ask: WhoCanSeeAsk, answer: @escaping @MainActor @Sendable (WhoCanSeeAsk.Answer) -> Void) -> String {
        open(.who(ask, answer: answer))
    }

    /// The composer's requests (`ComposeRequests.setHandler`).
    func openCompose(_ payload: SharePayload) {
        stack.hold(.compose(payload))
        settle()
    }

    // MARK: Standing aside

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
        settle()
    }

    /// A sign-out and every change of account: a request held for one account
    /// never opens as the next.
    func closeAll() {
        stack.closeAll()
        aside = nil
        kept = [:]
    }

    /// After a change of page, or of what is open: lets out the oldest held
    /// request once nothing is in its way.
    func settle() {
        if isSignedOut() {
            stack.closeSignedOut()
        } else {
            while !stack.held.isEmpty, !stack.holdsCompose(route: route()) {
                stack.release()
                guard let next = stack.open.last, case .compose(let payload) = next.payload, refuses(payload) else { break }
                stack.close(next.id)
            }
        }
        kept = kept.filter { id, _ in open.contains { $0.id == id } }
        if let aside, !open.contains(where: { $0.id == aside }) { self.aside = nil }
    }

    // MARK: What a sheet holds

    @ObservationIgnored private(set) var kept: [String: AnyObject] = [:]

    /// The model of the sheet for the overlay `id`, the same one until it closes.
    fileprivate func keep<Model: AnyObject>(_ id: String, _ make: () -> Model) -> Model {
        if let model = kept[id] as? Model { return model }
        let model = make()
        if open.contains(where: { $0.id == id }) { kept[id] = model }
        return model
    }
}

/// The overlay a sheet draws. A flow that comes up under it, or goes, has it
/// drawn again over what is in front now, so what was typed stays with the
/// overlay and not with the drawing.
struct OverlayHold {
    let id: String
    let center: OverlayCenter

    /// False once it was closed or swiped away.
    var isOpen: Bool { center.open.contains { $0.id == id } }
}

extension OverlayHold? {
    /// The sheet's model, the overlay's own where there is one.
    func keep<Model: AnyObject>(_ make: () -> Model) -> Model {
        if let self { self.center.keep(self.id, make) } else { make() }
    }
}

extension EnvironmentValues {
    /// nil in a sheet that isn't one of the app-wide ones.
    @Entry var overlayHold: OverlayHold?
}
