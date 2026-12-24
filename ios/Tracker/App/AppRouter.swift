// Where the app is, and the calls that move it
// (docs/ios/port/00-conventions.md §3.14; 11-screens-home-checkin.md §1.2,
// §2.1, §2.18; `src/app/nav.js`): a stack for each place, the flow over them,
// and, signed out, the visitor's one stack. The movers keep the web's names, so
// a screen's port calls what its JSX calls. Each answers false before the app
// is up, as the web's do before its router is.
//
// A mover asks `PageTransition` how the app gets there: a page further in is
// pushed, a page it sits under is popped to, another place's page changes tab,
// a flow rises over everything.

import Observation
import SwiftUI
import TrackerKit

@MainActor @Observable final class AppRouter {
    /// The place showing. Views select through `select(_:)`, which asks a page
    /// that wants to be asked.
    private(set) var selectedTab: Place = .home
    // One stored path per tab: a computed one inside a dictionary can't be bound.
    var homePath: [AppRoute] = [] { didSet { changed(from: oldValue, to: homePath) } }
    var trackersPath: [AppRoute] = [] { didSet { changed(from: oldValue, to: trackersPath) } }
    var friendsPath: [AppRoute] = [] { didSet { changed(from: oldValue, to: friendsPath) } }
    var youPath: [AppRoute] = [] { didSet { changed(from: oldValue, to: youPath) } }

    /// The flow over the places.
    private(set) var flow: FlowRoute?
    /// Edit profile, a sheet over You.
    var isEditingProfile = false
    /// A legal page, in a sheet over whatever is showing.
    var legalPage: LegalPage?

    /// The Trackers tab: List or Board, how it groups, which board (12 §1.3).
    /// The screen binds to it, a link sets it, and the shell keeps it in the scene.
    var trackersView = TrackersViewState()

    /// Signed out: the visitor's pages, root first; never empty then.
    private(set) var visitor: [VisitorRoute] = [.landing(from: Paths.homePath)] {
        didSet {
            visitorNow = visitorNow.filter { at, _ in at < visitor.count && oldValue.indices.contains(at) && oldValue[at] == visitor[at] }
            if visitor.count < oldValue.count, case .page(let left)? = oldValue.last, oldValue.starts(with: visitor) { focus.left(left) }
        }
    }
    /// What a visitor's page became in place (a profile's tab), by where it is
    /// on the stack. The stack keeps the page as it was opened: one of its
    /// routes changed would be another page, read again.
    @ObservationIgnored private var visitorNow: [Int: AppRoute] = [:]

    /// Goes up as another account arrives: each place's own page is a new one
    /// then, as after the web's reload, with nothing typed or opened in it.
    private(set) var turn = 0
    /// What the gate shows; nil before the app's first frame.
    private(set) var phase: GatePhase?
    /// The address to open once the app is ready: the link it was launched by,
    /// or where a sign-in returns to.
    private(set) var address: String?
    /// The check-in first run finishes with, over the page it leaves to.
    @ObservationIgnored private var firstCheckin: String?

    @ObservationIgnored let hints = RouteHints()
    @ObservationIgnored let focus = RouteFocus()
    /// The tracker settings being edited, which its sections' pages share.
    @ObservationIgnored let settingsDrafts = TrackerSettingsDrafts()
    /// The Undo of a chart just taken off a board, which a sheet over it drops.
    @ObservationIgnored let boardUndo = BoardUndo()
    @ObservationIgnored let overlays: OverlayCenter
    /// The signed-in account, as a link may name it.
    @ObservationIgnored var me: () -> RouteParser.Me? = { nil }
    /// The unsaved-changes questions of the screens that are alive.
    @ObservationIgnored var guards: [GuardedScreen: LeaveGuard] = [:]
    /// A question that is up, so a second move doesn't put it twice.
    @ObservationIgnored private var asking: Task<Void, Never>?

    init(overlays: OverlayCenter) {
        self.overlays = overlays
        overlays.route = { [weak self] in self?.currentPath }
        overlays.isSignedOut = { [weak self] in self?.phase == .signedOut }
    }

    // MARK: Where the app is

    func path(of place: Place) -> [AppRoute] {
        switch place {
        case .home: homePath
        case .trackers: trackersPath
        case .friends: friendsPath
        case .you: youPath
        }
    }

    private func setPath(_ path: [AppRoute], of place: Place) {
        guard path != self.path(of: place) else { return }
        switch place {
        case .home: homePath = path
        case .trackers: trackersPath = path
        case .friends: friendsPath = path
        case .you: youPath = path
        }
    }

    /// The web address of a place's own page.
    func rootPath(of place: Place) -> String {
        switch place {
        case .home: Paths.homePath
        case .trackers: trackersView.mode == .board ? Paths.boardPath : Paths.trackersPath
        case .friends: Paths.friendsPath
        case .you: Paths.youPath
        }
    }

    /// The top of a place's stack, as a web path. A page the web has none for
    /// answers as the page under it.
    func path(showing place: Place) -> String {
        path(of: place).lazy.compactMap(\.path).last ?? rootPath(of: place)
    }

    /// The page showing, as the web's `location.pathname` (and a group page's query).
    var currentPath: String {
        if phase == .signedOut {
            return visitorPage?.path ?? Paths.homePath
        }
        return flow?.path ?? path(showing: selectedTab)
    }

    /// The address the gate draws for: the one the app was opened at while it
    /// waits, else the page showing.
    var gatePath: String { address ?? currentPath }

    /// Whether a page is still on a stack, or the flow up.
    func isAlive(_ screen: GuardedScreen) -> Bool {
        switch screen {
        case .flow: flow != nil
        case .editProfile: isEditingProfile
        case .page(let route): Place.allCases.contains { path(of: $0).contains(route) }
        }
    }

    private func changed(from old: [AppRoute], to new: [AppRoute]) {
        guard old != new else { return }
        // The page a Back left, once its stack is shorter by it.
        if new.count < old.count, let left = old.last, old.starts(with: new) { focus.left(left) }
        guards = guards.filter { isAlive($0.key) }
        overlays.settle()
    }

    // MARK: The gate

    /// The gate's phase moved (`AppRootView`).
    func gate(_ next: GatePhase) {
        let was = phase
        guard next != was else { return }
        phase = next
        // The page the sign-in was started from, whichever way it was done.
        if was == .signedOut, address == nil { address = visitorReturnPath }
        switch next {
        case .signedOut:
            visitor = DeepLink.visitor(address ?? Paths.homePath)
            legalPage = address.flatMap(LegalPage.of(path:)) ?? legalPage
            address = nil
        case .ready:
            guard let waiting = address else { break }
            address = nil
            apply(DeepLink.resolve(waiting, me: me()))
            if let checkin = firstCheckin { openCheckin(checkin) }
            firstCheckin = nil
        case .booting, .onboarding: break
        }
        overlays.settle()
    }

    /// Opens an address: a link, a tapped notification, where a sign-in
    /// returns to. It waits for the gate when the app isn't ready for it.
    func open(address next: String) {
        firstCheckin = nil
        switch phase {
        case .ready: asked(movingTo: nil) { self.apply(DeepLink.resolve(next, me: self.me())) }
        case .signedOut:
            // A legal page is a sheet over what is showing.
            if let legal = LegalPage.of(path: next) { legalPage = legal } else { visitor = DeepLink.visitor(next) }
        case nil, .booting, .onboarding: address = next
        }
    }

    /// First run is finished: the app opens at `landing`, and, with `checkin`,
    /// that check-in over it, so its way out goes there. Call it before the
    /// gate moves on.
    func leaveFirstRun(to landing: String, checkin: String? = nil) {
        open(address: landing)
        firstCheckin = checkin
    }

    /// Puts a link's page up over the page its Back goes to.
    private func apply(_ link: DeepLink) {
        if let legal = link.legal {
            legalPage = legal
            return
        }
        let place = link.place ?? selectedTab
        switch link.trackers {
        case .list(let grouping)?: trackersView.openList(grouping: grouping)
        case .board(let key, let grouping)?: trackersView.openBoard(key: key, grouping: grouping)
        case nil: break
        }
        if let uri = link.addCheckpoint { hints.addCheckpoint.insert(uri) }
        selectedTab = place
        setPath(link.stack, of: place)
        setFlow(link.flow)
        isEditingProfile = link.editsProfile
    }

    /// Another account, or nobody (C-197; the account-change hub's row 2): what
    /// the web's reload does. The visitor's pages stay: a sign-in may be what
    /// brought the change, and it returns to its page.
    func startOver() {
        asking?.cancel()
        asking = nil
        overlays.closeAll()
        guards = [:]
        flow = nil
        isEditingProfile = false
        legalPage = nil
        for place in Place.allCases { setPath([], of: place) }
        selectedTab = .home
        trackersView.reset()
        hints.clear()
        focus.clear()
        settingsDrafts.clear()
        boardUndo.letGo()
        address = nil
        firstCheckin = nil
    }

    /// The next account's stores are bound: its pages are drawn afresh.
    func beginTurn() { turn += 1 }

    // MARK: Asking first

    /// Runs `move`, or puts the unsaved-changes question of the screen it
    /// would take away and runs it once that lets go. A move to a page the web
    /// draws with the same screen (another settings section) never asks.
    private func asked(movingTo next: String?, _ move: @escaping () -> Void) {
        let place = selectedTab
        let screen: GuardedScreen? = isEditingProfile ? .editProfile : flow != nil ? .flow : path(of: place).last.map(GuardedScreen.page)
        let from = isEditingProfile ? Paths.editProfilePath : currentPath
        guard let screen, let ours = guards[screen], ours.isDirty(),
              next.map({ !PageTransition.sameScreen(from, $0) }) ?? true else { return move() }
        guard asking == nil else { return }
        asking = Task {
            let goes = await ours.ask()
            let isStillAsked = !Task.isCancelled
            asking = nil
            if goes, isStillAsked { move() }
        }
    }

    /// Each place's top screen with unsaved changes is shown and asks, until
    /// one of them says no.
    private func askEachPlace() async -> Bool {
        if isEditingProfile {
            if let ours = guards[.editProfile], ours.isDirty(), await !ours.ask() { return false }
            // Over every page, so none of theirs could be put.
            isEditingProfile = false
        }
        if flow != nil, let ours = guards[.flow], ours.isDirty(), await !ours.ask() { return false }
        for place in Place.allCases {
            guard let top = path(of: place).last, guards[.page(top)]?.isDirty() == true else { continue }
            setFlow(nil)
            selectedTab = place
            // Its question is a sheet, and so is what was over it.
            await PresentedSheets.areDown()
            if let ours = guards[.page(top)], ours.isDirty(), await !ours.ask() { return false }
        }
        return true
    }

    /// Whether any of them has something to ask.
    private var hasUnsaved: Bool {
        if isEditingProfile, guards[.editProfile]?.isDirty() == true { return true }
        if flow != nil, guards[.flow]?.isDirty() == true { return true }
        return Place.allCases.contains { path(of: $0).last.flatMap { guards[.page($0)] }?.isDirty() == true }
    }

    /// Before an account change empties every stack (I-79): the screens with
    /// unsaved changes ask, and false keeps the account. `sheet` is the id of
    /// the overlay the press was on: no page can ask under a sheet, so it
    /// stands aside. A yes comes back to where the press was; a no stays on the
    /// page that asked, and the sheet closes.
    func canLeave(under sheet: String? = nil) async -> Bool {
        guard hasUnsaved else { return true }
        let place = selectedTab
        if let sheet { overlays.standAside(sheet) }
        guard await askEachPlace() else {
            if let sheet { overlays.close(sheet) }
            return false
        }
        selectedTab = place
        if flow == nil { await PresentedSheets.areDown() }
        if let sheet {
            overlays.comeBack(sheet)
            // What follows may take it down again.
            await PresentedSheets.isUp()
        }
        return true
    }

    // MARK: Moving

    /// The tab bar and the sidebar. The current place pops to its own page.
    func select(_ place: Place) {
        guard place != selectedTab else {
            if !path(of: place).isEmpty { asked(movingTo: rootPath(of: place)) { self.setPath([], of: place) } }
            return
        }
        let change = {
            self.selectedTab = place
            self.overlays.settle()
        }
        // Only a page that asks for it is asked: the others stay alive behind.
        if let top = path(of: selectedTab).last, guards[.page(top)]?.onTabChange == true {
            asked(movingTo: rootPath(of: place), change)
        } else {
            change()
        }
    }

    /// Whether `select` would put the question of the page showing first. The
    /// place it is in, pressed again, takes it away; another leaves it alive.
    func asks(beforeSelecting place: Place) -> Bool {
        guard flow == nil, let top = path(of: selectedTab).last, let ours = guards[.page(top)], ours.isDirty() else { return false }
        return place == selectedTab || ours.onTabChange
    }

    /// Puts a page up. `replace` swaps the page showing for it.
    @discardableResult
    private func go(_ route: AppRoute, replace: Bool = false) -> Bool {
        guard let phase else { return false }
        if phase == .signedOut { return visit(route, replace: replace) }
        asked(movingTo: route.path) { self.move(to: route, replace: replace) }
        return true
    }

    private func move(to route: AppRoute, replace: Bool) {
        let place = route.place(me: me()) ?? selectedTab
        let kind = PageTransition.kind(from: currentPath, to: route.path ?? "/", action: replace ? .replace : .push, me: me())
        var stack = path(of: place)
        if replace, flow == nil {
            // The page showing goes, wherever it is.
            if place == selectedTab { _ = stack.popLast() } else { setPath(path(of: selectedTab).dropLast(), of: selectedTab) }
            // Under it already: the group it was opened from is gone.
            if stack.last != route { stack.append(route) }
        } else if kind == .back || kind == nil, let at = stack.lastIndex(of: route) {
            stack.removeSubrange((at + 1)...)
        } else if kind == nil, case .profile? = stack.last, case .profile = route {
            // A profile's views are one page.
            stack[stack.count - 1] = route
        } else if stack.last != route {
            stack.append(route)
        }
        selectedTab = place
        setPath(stack, of: place)
        setFlow(nil)
        isEditingProfile = false
    }

    /// A place's own page.
    @discardableResult
    private func show(_ place: Place, _ before: @escaping () -> Void = {}) -> Bool {
        guard let phase else { return false }
        if phase == .signedOut { return visitSignIn(rootPath(of: place)) }
        asked(movingTo: rootPath(of: place)) {
            before()
            self.selectedTab = place
            self.setPath([], of: place)
            self.setFlow(nil)
            self.isEditingProfile = false
        }
        return true
    }

    private func setFlow(_ next: FlowRoute?) {
        guard next != flow else { return }
        flow = next
        guards[.flow] = nil
        overlays.settle()
    }

    /// Puts a flow up over the places, or changes the one that is up.
    @discardableResult
    private func start(_ next: FlowRoute) -> Bool {
        guard let phase else { return false }
        if phase == .signedOut { return visitSignIn(next.path) }
        guard flow != nil else {
            setFlow(next)
            return true
        }
        asked(movingTo: next.path) { self.setFlow(next) }
        return true
    }

    /// Leaves the page: the flow goes, or the page is popped, or, where it is
    /// a place's own, `fallback` takes its place.
    @discardableResult
    func goBack(fallback: String = Paths.homePath) -> Bool {
        guard let phase else { return false }
        if phase == .signedOut {
            if visitor.count > 1 { visitor.removeLast() }
            return true
        }
        if flow != nil {
            asked(movingTo: nil) { self.setFlow(nil) }
        } else if isEditingProfile {
            asked(movingTo: nil) { self.isEditingProfile = false }
        } else if !path(of: selectedTab).isEmpty {
            let place = selectedTab, under = path(of: place).dropLast().last?.path ?? rootPath(of: place)
            asked(movingTo: under) { self.setPath(self.path(of: place).dropLast(), of: place) }
        } else {
            apply(DeepLink.resolve(fallback, me: me()))
        }
        return true
    }

    /// Leaves the flow without its question: it is finished, or has asked itself.
    func endFlow() { setFlow(nil) }

    /// The way out of a flow that is still booting (`BootScreen.jsx#FlowBoot`):
    /// the app opens at `path` instead, or, for nil, at the page the flow's own
    /// way out goes to.
    func leaveBoot(to path: String?) {
        guard let waiting = address else { return }
        let link = DeepLink.resolve(waiting, me: me())
        address = path ?? link.flow?.parent.last?.path ?? rootPath(of: link.place ?? .home)
    }

    /// Swaps the top page's route in place, for the same screen (`…/log`
    /// becoming the tracker's page once its sheet is open).
    func replaceTop(_ old: AppRoute, with new: AppRoute) {
        if phase == .signedOut {
            if visitorPage == old { visitorNow[visitor.count - 1] = new }
            return
        }
        for place in Place.allCases {
            var stack = path(of: place)
            guard stack.last == old else { continue }
            stack[stack.count - 1] = new
            setPath(stack, of: place)
        }
    }

    /// Takes a page off the top of its stack where a move left it there: it has
    /// asked already, and what it was for is done.
    func drop(_ route: AppRoute) {
        for place in Place.allCases where path(of: place).last == route { setPath(path(of: place).dropLast(), of: place) }
    }

    // MARK: Signed out

    /// A page a visitor may read, else the sign-in returning to it.
    private func visit(_ route: AppRoute, replace: Bool) -> Bool {
        guard route.isPublic else { return visitSignIn(route.path ?? Paths.homePath) }
        if replace, !visitor.isEmpty { visitor.removeLast() }
        visitor.append(.page(route))
        return true
    }

    private func visitSignIn(_ path: String) -> Bool {
        visitor.append(.signIn(from: AuthWords.returnPathFor(path)))
        return true
    }

    /// The public page a visitor is on, as it is now.
    private var visitorPage: AppRoute? {
        guard case .page(let route)? = visitor.last else { return nil }
        return visitorNow[visitor.count - 1] ?? route
    }

    /// The address a sign-in started on this page returns to.
    var visitorReturnPath: String {
        switch visitor.last {
        case .page?: AuthWords.returnPathFor(visitorPage?.path)
        case .landing(let from)?, .createAccount(let from)?, .signIn(let from)?: from
        case nil: Paths.homePath
        }
    }

    /// The landing, `from` kept so its own Sign in still returns there.
    func openLanding() { visitor.append(.landing(from: visitorReturnPath)) }
    func openSignIn() { visitor.append(.signIn(from: visitorReturnPath)) }
    func openCreateAccount() { visitor.append(.createAccount(from: visitorReturnPath)) }

    /// The visitor's stack above its root, for `NavigationStack`.
    var visitorPath: [VisitorRoute] {
        get { Array(visitor.dropFirst()) }
        set { visitor = Array(visitor.prefix(1)) + newValue }
    }

    // MARK: The movers (nav.js)

    @discardableResult func openHome() -> Bool { show(.home) }
    @discardableResult func openTrackers() -> Bool { show(.trackers) { self.trackersView.openList() } }
    /// The list with what was put away in view.
    @discardableResult func openArchivedTrackers() -> Bool { show(.trackers) { self.trackersView.seeArchived() } }
    /// Trackers grouped by area (`/trackers?group=folder`).
    @discardableResult func openAreas() -> Bool { show(.trackers) { self.trackersView.openList(grouping: .folder) } }
    @discardableResult func openBoard() -> Bool { show(.trackers) { self.trackersView.openBoard() } }
    @discardableResult func openFriends() -> Bool { show(.friends) }
    @discardableResult func openYou() -> Bool { show(.you) }

    @discardableResult func openGroups(replace: Bool = false) -> Bool { go(.groups, replace: replace) }
    @discardableResult func openCheckins() -> Bool { go(.checkins) }
    @discardableResult func openCheckinSetup(_ id: String = "new") -> Bool { go(.checkinSetup(id: id)) }
    @discardableResult func openNotifications() -> Bool { go(.notifications) }
    @discardableResult func openAchievements() -> Bool { go(.achievements) }
    @discardableResult func openLeaderboard() -> Bool { go(.leaderboard) }
    @discardableResult func openSettings() -> Bool { go(.settings) }
    @discardableResult func openSpaces() -> Bool { go(.spaces) }
    @discardableResult func openInvites() -> Bool { go(.invites) }
    @discardableResult func openBlockedAccounts() -> Bool { go(.blockedAccounts) }
    /// Native only.
    @discardableResult func openAcknowledgements() -> Bool { go(.acknowledgements) }
    /// Native only.
    @discardableResult func openAppleHealth() -> Bool { go(.appleHealth) }

    /// Edit profile: a sheet over You.
    @discardableResult
    func openEditProfile() -> Bool {
        guard let phase else { return false }
        if phase == .signedOut { return visitSignIn(Paths.editProfilePath) }
        asked(movingTo: Paths.editProfilePath) {
            self.setFlow(nil)
            self.selectedTab = .you
            self.isEditingProfile = true
        }
        return true
    }

    /// New tracker; `kind` starts on one, `startIn` in a space.
    @discardableResult
    func openCreate(step: NewTrackerStep = .kind, kind: KindID? = nil, startIn: TrackerDestination? = nil) -> Bool {
        start(.newTracker(step: step, kind: kind, startIn: startIn))
    }

    /// A check-in. `from` opens it on an occurrence, a card or an answer to take back.
    @discardableResult
    func openCheckin(_ id: String, start from: CheckinStart? = nil) -> Bool {
        guard phase != nil else { return false }
        if let from { hints.startCheckin(id, from) }
        return start(.checkin(id: id))
    }

    /// Its summary, in the same cover. `last` is the answer it can still take
    /// back, `card` the one it had reopened.
    @discardableResult
    func openCheckinDone(_ id: String, rkey: String? = nil, last: CarriedUndo? = nil, card: String? = nil) -> Bool {
        guard phase != nil else { return false }
        if let last { hints.carryUndo(id, last) }
        if let card { hints.returnToSummary(id, card: card) }
        return start(.checkinDone(id: id, rkey: rkey))
    }

    /// A tracker's page. `madeToast` is the toast that said it was made.
    @discardableResult
    func openTracker(_ uri: String, replace: Bool = false, suffix: TrackerSuffix? = nil, madeToast: Int? = nil) -> Bool {
        guard Permalinks.splitAtUri(uri) != nil else { return openTrackers() }
        guard phase != nil else { return false }
        if let madeToast { hints.made(uri, toast: madeToast) }
        return go(.tracker(uri: uri, suffix: suffix), replace: replace)
    }

    /// The tracker's page on "A timer was stopped on two devices".
    @discardableResult
    func openReconcile(_ uri: String) -> Bool {
        guard phase != nil else { return false }
        hints.reconcile(uri)
        return openTracker(uri)
    }

    /// A tracker's settings, or a section. `addCheckpoint` opens the goal with
    /// one checkpoint added, once.
    @discardableResult
    func openTrackerSettings(_ uri: String, section: TrackerSettingsSection? = nil, addCheckpoint: Bool = false) -> Bool {
        guard Permalinks.splitAtUri(uri) != nil else { return openTrackers() }
        guard phase != nil else { return false }
        if addCheckpoint, section == .goal, phase != .signedOut { hints.addCheckpoint.insert(uri) }
        return go(.trackerSettings(uri: uri, section: section))
    }

    @discardableResult func openTrackerHistory(_ uri: String) -> Bool { openTracker(uri, suffix: .history) }

    /// An area's page, from its folder; Trackers grouped by area for anything
    /// that isn't one.
    @discardableResult
    func openArea(_ folder: FolderRef?, replace: Bool = false) -> Bool {
        guard let folder, !TrackerList.isSpaceDescriptor(folder) else { return openAreas() }
        return openArea(uri: folder.uri, replace: replace)
    }

    @discardableResult
    func openArea(uri: String?, replace: Bool = false) -> Bool {
        guard let uri, let parts = Permalinks.splitAtUri(uri), parts.space == nil,
              RouteParser.recordKind(parts.collection) == .folder else { return openAreas() }
        return go(.area(uri: uri), replace: replace)
    }

    /// Someone's profile; your own is You, but for its lists of people.
    /// `hint` paints the head at once.
    @discardableResult
    func openProfile(_ actor: String?, tab: ProfileTab? = nil, hint: PersonRef? = nil) -> Bool {
        guard let actor, !actor.isEmpty else { return openYou() }
        guard phase != nil else { return false }
        if RouteParser.isMe(actor, me()), !FriendsProfile.isPeopleTab(tab) { return openYou() }
        if let hint { hints.seedProfile(actor, hint) }
        return go(.profile(actor: actor, tab: tab == .trackers ? nil : tab))
    }

    /// One logged entry and its thread. `card` is the feed's, drawn at once.
    @discardableResult
    func openActivity(_ uri: String, card: FeedCardModel? = nil) -> Bool {
        guard Permalinks.splitAtUri(uri) != nil else { return openFriends() }
        guard phase != nil else { return false }
        if let card { hints.seedActivity(uri, card) }
        return go(.activity(uri: uri))
    }

    /// A challenge. `join` opens its Join sheet, `value` paints its head at once.
    @discardableResult
    func openChallenge(_ uri: String, join: Bool = false, value: ChallengeValue? = nil) -> Bool {
        guard Permalinks.splitAtUri(uri) != nil else { return openGroups() }
        guard phase != nil else { return false }
        if join { hints.join(uri) }
        if let value { hints.seedChallenge(uri, value) }
        return go(.challenge(uri: uri))
    }

    /// A group's page. `handoff` is New group's: people still to add, the name
    /// it couldn't give.
    @discardableResult
    func openGroup(_ uri: String?, handoff: GroupHandoff? = nil, replace: Bool = false) -> Bool {
        guard let uri, !uri.isEmpty else { return openGroups() }
        guard phase != nil else { return false }
        if let handoff { hints.handOff(uri, handoff) }
        return go(.group(uri: uri), replace: replace)
    }

    /// Start something together, in a group or with someone invited.
    @discardableResult
    func openNewChallenge(group: String? = nil, invite: [PersonRef] = []) -> Bool {
        guard phase != nil else { return false }
        if group != nil || !invite.isEmpty { hints.startChallenge(NewChallengeHint(group: group, invitees: invite)) }
        return start(.newChallenge)
    }

    @discardableResult func openNewGroup() -> Bool { start(.newGroup) }

    /// The web's privacy policy, terms or contact page, in a Safari sheet.
    func openLegal(_ page: LegalPage) { legalPage = page }

    // The names the web keeps for older code.
    @discardableResult func openDetail(_ uri: String) -> Bool { openTracker(uri) }
    @discardableResult func openHistory(_ uri: String) -> Bool { openTrackerHistory(uri) }
    @discardableResult func openChallengeDetail(_ uri: String) -> Bool { openChallenge(uri) }
    @discardableResult func openUserProfile(_ did: String?, actor: PersonRef? = nil, tab: ProfileTab? = nil) -> Bool {
        openProfile(did, tab: tab, hint: actor)
    }
    @discardableResult func closeSheet() -> Bool { goBack() }

    // MARK: The sheets that are no page

    @discardableResult
    func openLogSheet(trackerUri: String? = nil, date: String? = nil, rkey: String? = nil, edit: Bool = false) -> Bool {
        guard phase != nil else { return false }
        overlays.openLogSheet(trackerUri: trackerUri, date: date, rkey: rkey, edit: edit)
        return true
    }
}
