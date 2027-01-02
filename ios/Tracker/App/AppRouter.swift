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

    /// The pages with a bar of their own at their foot, on a phone. One stays
    /// here after it has gone: opened again, it says anew.
    private var ownFeet: Set<PageOfPlace> = []

    /// The flow over the places.
    private(set) var flow: FlowRoute?
    /// Counts the flows put up: the same one started again is another.
    @ObservationIgnored private var flowsRaised = 0
    /// Edit profile, a sheet over You.
    var isEditingProfile = false
    /// A legal page, in a sheet over whatever is showing.
    var legalPage: LegalPage?

    /// The Trackers tab: List or Board, how it groups, which board (12 §1.3).
    /// The screen binds to it, a link sets it, and the shell keeps it in the scene.
    var trackersView = TrackersViewState()
    /// The list or the board a link asked for, until the scene has been read.
    @ObservationIgnored private var trackersAsked: DeepLink.TrackersPage?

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

    /// What the gate shows; nil before the app's first frame.
    private(set) var phase: GatePhase?
    /// The address to open once the app is ready: the link it was launched by,
    /// or where a sign-in returns to.
    private(set) var address: String?
    /// Where the app was when it was ended, until it is ready.
    private var keptPlaces: KeptPlaces?
    /// The check-in first run finishes with, over the page it leaves to.
    @ObservationIgnored private var firstCheckin: String?
    /// The check-in, or its summary, that opened a page. Back from that page is
    /// back in it, as the web's history has it; going anywhere else forgets it.
    @ObservationIgnored private var cameFrom: (checkin: FlowRoute, page: AppRoute)?
    /// The app was opened at a flow whose cover isn't all the way up yet.
    private var isRaisingFlow = false
    /// The cover is in the window: on its way down it outlasts the flow.
    private(set) var isCoverUp = false

    @ObservationIgnored let hints = RouteHints()
    @ObservationIgnored let focus = RouteFocus()
    /// The tracker settings being edited, which its sections' pages share.
    @ObservationIgnored let settingsDrafts = TrackerSettingsDrafts()
    /// The Undo of a chart just taken off a board, which a sheet over it drops.
    @ObservationIgnored let boardUndo = BoardUndo()
    @ObservationIgnored let overlays: OverlayCenter
    /// The signed-in account, as a link may name it.
    @ObservationIgnored var me: () -> RouteParser.Me? = { nil }
    /// The Atmosphere Group a page's address names, where that is known
    /// (`AtGroupStore.did(named:)`).
    @ObservationIgnored var groupNamed: (String) -> String? = { _ in nil }
    /// The unsaved-changes questions of the screens that are alive.
    @ObservationIgnored var guards: [GuardedScreen: LeaveGuard] = [:]
    /// What the pages on the stacks are editing, by page.
    @ObservationIgnored private var kept: [AppRoute: AnyObject] = [:]
    /// A question that is up, so a second move doesn't put it twice.
    @ObservationIgnored private var asking: Task<Void, Never>?

    init(overlays: OverlayCenter) {
        self.overlays = overlays
        overlays.route = { [weak self] in self?.currentPath }
        overlays.isSignedOut = { [weak self] in self?.phase == .signedOut }
        settingsDrafts.isOpen = { [weak self] uri in self?.isEditing(uri) == true }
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

    private func setPath(_ path: [AppRoute], of place: Place, isBack: Bool = false) {
        guard path != self.path(of: place) else { return }
        if !isBack, let page = cameFrom?.page, self.path(of: place).contains(page), !path.contains(page) { cameFrom = nil }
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
        case .trackers: trackersView.mode == .board ? Paths.boardPath : Paths.listPath
        case .friends: Paths.friendsPath
        case .you: Paths.youPath
        }
    }

    /// The top of a place's stack, as a web path. A page the web has none for
    /// answers as the page under it.
    func path(showing place: Place) -> String {
        path(of: place).lazy.compactMap(\.path).last ?? rootPath(of: place)
    }

    struct PageOfPlace: Hashable {
        var place: Place
        /// None is the place's own page.
        var route: AppRoute?
    }

    /// The page you are looking at, or that a sheet is over. None in a flow,
    /// whose cover is over them all.
    var pageInFront: PageOfPlace? {
        flow == nil ? PageOfPlace(place: selectedTab, route: path(of: selectedTab).last) : nil
    }

    /// Whether the page on top of a place's stack has a bar of its own in place
    /// of the tab bar.
    func hasOwnFoot(_ place: Place) -> Bool { ownFeet.contains(PageOfPlace(place: place, route: path(of: place).last)) }

    func setOwnFoot(_ hasFoot: Bool, at route: AppRoute?, in place: Place) {
        let page = PageOfPlace(place: place, route: route)
        guard ownFeet.contains(page) != hasFoot else { return }
        if hasFoot { ownFeet.insert(page) } else { ownFeet.remove(page) }
    }

    /// The page showing, as the web's `location.pathname` (and a group page's query).
    var currentPath: String {
        if phase == .signedOut {
            return visitorPage?.path ?? Paths.homePath
        }
        return flow?.path ?? path(showing: selectedTab)
    }

    /// Whether the page a press was made on is still the one up, for a write
    /// that goes over the network before it moves on: `let here = pageHere()` at
    /// the press, `if here()` once it has answered. Whoever has left stays where
    /// they went.
    func pageHere() -> () -> Bool {
        let path = currentPath, raised = flowsRaised
        return { [weak self] in self?.currentPath == path && self?.flowsRaised == raised }
    }

    /// The address the gate draws for: the one the app was opened at while it
    /// waits, or where it was, else the page showing.
    var gatePath: String { address ?? keptPlaces.map { $0.stacks[$0.place]?.lazy.compactMap(\.path).last ?? rootPath(of: $0.place) } ?? currentPath }

    /// The app is opening at a flow, and the place under it hasn't been covered
    /// yet: from before the gate lets the link through until the cover is up.
    var isOpeningAtFlow: Bool {
        isRaisingFlow || (phase != .ready && address.map { RouteParser.flowOf($0) != nil } == true)
    }

    /// The flow's cover is all the way up, or all the way down (`FlowCover`).
    func flowIsUp() { (isRaisingFlow, isCoverUp) = (false, true) }
    func flowIsDown() { if isCoverUp { isCoverUp = false } }

    /// Where a sheet goes up: over the flow, or over the page once its cover has
    /// gone. UIKit drops one asked for while the cover and a sheet over it go.
    func holdsSheets(inFlow: Bool) -> Bool { inFlow ? flow != nil : flow == nil && !isCoverUp }

    /// Whether a page is still on a stack, or the flow up.
    func isAlive(_ screen: GuardedScreen) -> Bool {
        switch screen {
        case .flow: flow != nil
        case .editProfile: isEditingProfile
        case .page(let route): Place.allCases.contains { path(of: $0).contains(route) }
        }
    }

    /// A page's model, the same one until the page leaves its stack: a window
    /// made narrower swaps the iPad's shell for the phone's, which draws every
    /// page again.
    func keep<Model: AnyObject>(_ route: AppRoute?, _ make: () -> Model) -> Model {
        guard let route, isAlive(.page(route)) else { return make() }
        if let model = kept[route] as? Model { return model }
        let model = make()
        kept[route] = model
        return model
    }

    /// Whether a tracker's settings, any section of them, are on a stack.
    private func isEditing(_ uri: String) -> Bool {
        Place.allCases.contains { place in
            path(of: place).contains { route in
                guard case .trackerSettings(uri, _) = route else { return false }
                return true
            }
        }
    }

    private func changed(from old: [AppRoute], to new: [AppRoute]) {
        guard old != new else { return }
        // The page a Back left, once its stack is shorter by it.
        if new.count < old.count, let left = old.last, old.starts(with: new) { focus.left(left) }
        guards = guards.filter { isAlive($0.key) }
        kept = kept.filter { isAlive(.page($0.key)) }
        settingsDrafts.settle()
        overlays.settle()
        guard let from = cameFrom, old.contains(from.page), !new.contains(from.page) else { return }
        cameFrom = nil
        if flow == nil, old.last == from.page, old.starts(with: new) { setFlow(from.checkin) }
    }

    // MARK: The gate

    /// The gate's phase moved (`AppRootView`).
    func gate(_ next: GatePhase) {
        let was = phase
        guard next != was else { return }
        phase = next
        // The page the sign-in was started from, whichever way it was done.
        if was == .signedOut, address == nil { address = visitorReturnPath }
        let places = keptPlaces
        if next != .booting, next != .terms { keptPlaces = nil }
        switch next {
        case .signedOut:
            visitor = DeepLink.visitor(address ?? Paths.homePath)
            legalPage = address.flatMap(LegalPage.of(path:)) ?? legalPage
            address = nil
        case .ready:
            guard let waiting = address else {
                if let places { goBack(to: places) }
                break
            }
            address = nil
            apply(DeepLink.resolve(waiting, me: me()))
            isRaisingFlow = flow != nil
            if let checkin = firstCheckin { openCheckin(checkin) }
            firstCheckin = nil
        // What was open was that account's, and none of it comes back.
        case .deleting, .deleted: if was == .ready { startOver() }
        case .booting, .terms, .onboarding: break
        }
        overlays.settle()
    }

    /// Opens an address: a link, a tapped notification, where a sign-in
    /// returns to. It waits for the gate when the app isn't ready for it.
    func open(address next: String) {
        firstCheckin = nil
        switch phase {
        case .ready: follow(DeepLink.resolve(next, me: me()))
        case .signedOut:
            // A legal page is a sheet over what is showing.
            if let legal = LegalPage.of(path: next) { legalPage = legal } else { visitor = DeepLink.visitor(next) }
        case .deleting, .deleted, .terms:
            // The legal pages open over each.
            if let legal = LegalPage.of(path: next) { legalPage = legal } else { address = next }
        case nil, .booting, .onboarding: address = next
        }
    }

    /// Where the app was when the system ended it. Whatever it was opened at
    /// now goes first, and it waits for the gate as an address does.
    func putBack(_ places: KeptPlaces) {
        switch phase {
        case nil, .booting, .terms: keptPlaces = places
        case .ready: goBack(to: places)
        case .signedOut, .onboarding, .deleting, .deleted: break
        }
    }

    /// What the scene kept of the Trackers tab. A link, or a search Siri opened
    /// the app for, may be there already where the app was running behind
    /// (Health woke it), and goes over what was kept.
    func putBack(_ kept: TrackersViewState) {
        let query = trackersView.query
        trackersView = kept
        trackersView.query = query
        if let trackersAsked { show(trackersAsked) }
        trackersAsked = nil
    }

    private func show(_ page: DeepLink.TrackersPage) {
        switch page {
        case .list(let grouping): trackersView.openList(grouping: grouping)
        case .board(let key, let grouping): trackersView.openBoard(key: key, grouping: grouping)
        }
    }

    private func goBack(to places: KeptPlaces) {
        let isUntouched = selectedTab == .home && flow == nil && !isEditingProfile && Place.allCases.allSatisfy { path(of: $0).isEmpty }
        guard isUntouched, places.did == me()?.did else { return }
        for (place, stack) in places.stacks { setPath(stack, of: place) }
        selectedTab = places.place
    }

    /// First run is finished: the app opens at `landing`, and, with `checkin`,
    /// that check-in over it, so its way out goes there. Call it before the
    /// gate moves on.
    func leaveFirstRun(to landing: String, checkin: String? = nil) {
        open(address: landing)
        firstCheckin = checkin
    }

    /// Puts a link's page up, once nothing unsaved is in its way. A legal page
    /// is a sheet, which takes nothing away.
    private func follow(_ link: DeepLink) {
        if link.legal != nil { return apply(link) }
        asked(movingTo: link.editsProfile ? Paths.editProfilePath : nil, leaving: [link.place ?? selectedTab: link.stack]) { self.apply(link) }
    }

    /// Puts a link's page up over the page its Back goes to.
    private func apply(_ link: DeepLink) {
        if let legal = link.legal {
            legalPage = legal
            return
        }
        let place = link.place ?? selectedTab
        if let page = link.trackers {
            trackersAsked = page
            show(page)
        }
        if let uri = link.addCheckpoint { hints.addCheckpoint.insert(uri) }
        if link.flow == .newGroup { hints.startGroup(link.newGroupKind) }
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
        kept = [:]
        flow = nil
        isRaisingFlow = false
        isEditingProfile = false
        legalPage = nil
        for place in Place.allCases { setPath([], of: place) }
        selectedTab = .home
        trackersView.reset()
        trackersAsked = nil
        hints.clear()
        focus.clear()
        settingsDrafts.clear()
        boardUndo.letGo()
        address = nil
        keptPlaces = nil
        firstCheckin = nil
    }

    // MARK: Asking first

    /// Runs `move`, or puts the unsaved-changes question of each screen it would
    /// take away and runs it once they all let go. A move to a page the web
    /// draws with the same screen (another settings section) never asks.
    /// - Parameter stacks: the stacks `move` changes, as it leaves them. A page
    ///   it takes off one that isn't showing is brought to the front to ask.
    /// - Parameter keepsPage: the page showing stays where it is: Edit profile
    ///   comes and goes over it.
    private func asked(movingTo next: String?, leaving stacks: [Place: [AppRoute]] = [:], keepsPage: Bool = false,
                       _ move: @escaping () -> Void) {
        let unsaved = unsaved(movingTo: next, leaving: stacks, keepsPage: keepsPage)
        if unsaved.isEmpty { return move() }
        guard asking == nil else { return }
        asking = Task {
            var goes = true
            for screen in unsaved where goes && !Task.isCancelled { goes = await ask(screen) }
            // An account change has ended this one, and may have begun another.
            if Task.isCancelled { return }
            asking = nil
            if goes { move() }
        }
    }

    /// The screens with something unsaved that a move takes away, the front one
    /// first: the one showing, wherever the move goes, and what comes off a stack.
    private func unsaved(movingTo next: String?, leaving stacks: [Place: [AppRoute]], keepsPage: Bool = false) -> [GuardedScreen] {
        var screens: [GuardedScreen] = []
        if next != Paths.editProfilePath, isDirty(.editProfile) { screens.append(.editProfile) }
        let front: GuardedScreen? = flow != nil ? .flow : keepsPage ? nil : path(of: selectedTab).last.map(GuardedScreen.page)
        if let front, isDirty(front) {
            if let next, PageTransition.sameScreen(currentPath, next) { return screens }
            screens.append(front)
        }
        for (place, stack) in stacks.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            let kept = zip(path(of: place), stack).prefix { $0 == $1 }.count
            for route in path(of: place).dropFirst(kept).reversed() where isDirty(.page(route)) {
                // Two sections of one tracker's settings are one form.
                let isAsked = screens.contains { screen in
                    guard case .page(let other) = screen else { return false }
                    return other == route || PageTransition.sameScreen(other.path ?? "", route.path ?? "/")
                }
                if !isAsked { screens.append(.page(route)) }
            }
        }
        return screens
    }

    private func isDirty(_ screen: GuardedScreen) -> Bool { isAlive(screen) && guards[screen]?.isDirty() == true }

    /// Puts a screen's question, with the screen in front to put it on.
    /// - Parameter afterSheets: another question or a sheet standing aside may
    ///   still be going down. This one is a sheet too, and waits for it.
    private func ask(_ screen: GuardedScreen, afterSheets: Bool = false) async -> Bool {
        guard isDirty(screen) else { return true }
        if case .page(let route) = screen, let place = Place.allCases.first(where: { path(of: $0).contains(route) }) {
            setFlow(nil)
            isEditingProfile = false
            selectedTab = place
            // What is over it goes too, and holds nothing.
            if let at = path(of: place).lastIndex(of: route) { setPath(Array(path(of: place)[...at]), of: place) }
        }
        if afterSheets { await PresentedSheets.areDown() }
        // The page is drawn again when the shell was swapped under it, and only
        // the new one can put its question. Until it is there, nothing goes.
        for _ in 0..<40 where guards[screen]?.isShown() == false { try? await Task.sleep(for: .milliseconds(50)) }
        guard let ours = guards[screen], ours.isShown() else { return !isDirty(screen) }
        return await ours.ask()
    }

    /// Before an account change empties every stack (I-79): each screen with
    /// unsaved changes is shown and asks, and false keeps the account. `sheet`
    /// is the id of the overlay the press was on: no page can ask under a sheet,
    /// so it stands aside. A yes comes back to where the press was; a no stays
    /// on the page that asked, and the sheet closes.
    func canLeave(under sheet: String? = nil) async -> Bool {
        let unsaved = unsaved(movingTo: nil, leaving: Dictionary(uniqueKeysWithValues: Place.allCases.map { ($0, []) }))
        if unsaved.isEmpty { return true }
        let place = selectedTab
        if let sheet { overlays.standAside(sheet) }
        for screen in unsaved {
            if await ask(screen, afterSheets: true) { continue }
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
            if !path(of: place).isEmpty { asked(movingTo: rootPath(of: place), leaving: [place: []]) { self.setPath([], of: place) } }
            return
        }
        let change = {
            self.cameFrom = nil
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
        guard flow == nil else { return false }
        let pages = path(of: selectedTab)
        if place == selectedTab { return pages.contains { isDirty(.page($0)) } }
        return pages.last.map { isDirty(.page($0)) && guards[.page($0)]?.onTabChange == true } ?? false
    }

    /// Puts a page up. `replace` swaps the page showing for it.
    @discardableResult
    private func go(_ route: AppRoute, replace: Bool = false) -> Bool {
        guard let phase else { return false }
        if phase == .signedOut { return visit(route, replace: replace) }
        asked(movingTo: route.path, leaving: stacks(goingTo: route, replace: replace)) {
            let stacks = self.stacks(goingTo: route, replace: replace), from = self.flow
            self.selectedTab = route.place(me: self.me()) ?? self.selectedTab
            for (place, stack) in stacks { self.setPath(stack, of: place) }
            self.setFlow(nil)
            self.isEditingProfile = false
            if let from, from.isCheckin { self.cameFrom = (from, route) }
        }
        return true
    }

    /// The stacks a page going up changes, as it leaves them.
    private func stacks(goingTo route: AppRoute, replace: Bool) -> [Place: [AppRoute]] {
        let place = route.place(me: me()) ?? selectedTab
        // Up or further in goes by the stack it lands on, whichever place shows.
        let kind = PageTransition.kind(from: self.path(showing: place), to: route.path ?? "/", action: replace ? .replace : .push, me: me())
        var stack = path(of: place), others: [Place: [AppRoute]] = [:]
        if replace, flow == nil {
            // The page showing goes, wherever it is.
            if place == selectedTab { _ = stack.popLast() } else { others[selectedTab] = path(of: selectedTab).dropLast() }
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
        others[place] = stack
        return others
    }

    /// A place's own page.
    @discardableResult
    private func show(_ place: Place, _ before: @escaping () -> Void = {}) -> Bool {
        guard let phase else { return false }
        if phase == .signedOut { return visitSignIn(rootPath(of: place)) }
        asked(movingTo: rootPath(of: place), leaving: [place: []]) {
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
        // New tracker's steps are one screen, which goes on asking.
        if !isStep(next) { guards[.flow] = nil }
        if next != nil { cameFrom = nil }
        if flow == nil { flowsRaised += 1 }
        flow = next
        if next == nil { isRaisingFlow = false }
        overlays.settle()
    }

    /// Whether `next` is another step of the New tracker that is up.
    private func isStep(_ next: FlowRoute?) -> Bool {
        if case .newTracker? = flow, case .newTracker? = next { true } else { false }
    }

    /// Puts a flow up over the places, or changes the one that is up.
    @discardableResult
    private func start(_ next: FlowRoute) -> Bool {
        guard let phase else { return false }
        if phase == .signedOut { return visitSignIn(next.path) }
        // Moving between its own steps never asks.
        guard flow != nil, !isStep(next) else {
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
            asked(movingTo: nil, keepsPage: true) { self.isEditingProfile = false }
        } else if !path(of: selectedTab).isEmpty {
            let place = selectedTab, under = path(of: place).dropLast().last?.path ?? rootPath(of: place)
            asked(movingTo: under) { self.setPath(self.path(of: place).dropLast(), of: place, isBack: true) }
        } else {
            follow(DeepLink.resolve(fallback, me: me()))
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
    @discardableResult
    func visit(_ route: AppRoute, replace: Bool = false) -> Bool {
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
    /// The place's own page, its board (`nav.js#TRACKERS_PATH`, web D-39).
    @discardableResult func openTrackers() -> Bool { openBoard() }
    /// The list, by name (`LIST_PATH`).
    @discardableResult func openList() -> Bool { show(.trackers) { self.trackersView.openList() } }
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
    @discardableResult func openDeleteAccount() -> Bool { go(.deleteAccount) }
    @discardableResult func openBlockedAccounts() -> Bool { go(.blockedAccounts) }
    /// A moderator's page (web D-66).
    @discardableResult func openModeration() -> Bool { go(.moderation) }
    /// Native only.
    @discardableResult func openAcknowledgements() -> Bool { go(.acknowledgements) }
    /// Native only.
    @discardableResult func openAppleHealth() -> Bool { go(.appleHealth) }

    /// Edit profile: a sheet over You.
    @discardableResult
    func openEditProfile() -> Bool {
        guard let phase else { return false }
        if phase == .signedOut { return visitSignIn(Paths.editProfilePath) }
        asked(movingTo: Paths.editProfilePath, keepsPage: true) {
            self.setFlow(nil)
            self.selectedTab = .you
            self.isEditingProfile = true
        }
        return true
    }

    /// New tracker; `kind` starts on one, `startIn` in a space, and `idea` with
    /// its ideas searched for those words.
    @discardableResult
    func openCreate(step: NewTrackerStep = .kind, kind: KindID? = nil, startIn: TrackerDestination? = nil, idea: String? = nil) -> Bool {
        if let idea { hints.startIdea(idea) }
        return start(.newTracker(step: step, kind: kind, startIn: startIn))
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

    /// A group's page, by its space, or an Atmosphere Group's by its handle or
    /// DID. `handoff` is New group's: people still to add, the name it couldn't
    /// give.
    @discardableResult
    func openGroup(_ uri: String?, handoff: GroupHandoff? = nil, replace: Bool = false) -> Bool {
        guard let uri, !uri.isEmpty else { return openGroups() }
        guard phase != nil else { return false }
        if let handoff { hints.handOff(uri, handoff) }
        return go(.group(uri: openAlready(uri)), replace: replace)
    }

    /// An Atmosphere Group's handle, its DID and its space are one page: the one
    /// on the stack goes by whichever opened it.
    private func openAlready(_ group: String) -> String {
        guard let did = groupNamed(group) else { return group }
        let pages = path(of: .friends).compactMap { page in if case .group(let name) = page { name } else { nil } }
        return pages.last { groupNamed($0) == did } ?? group
    }

    /// Start something together, in a group or with someone invited.
    @discardableResult
    func openNewChallenge(group: String? = nil, invite: [PersonRef] = []) -> Bool {
        guard phase != nil else { return false }
        if group != nil || !invite.isEmpty { hints.startChallenge(NewChallengeHint(group: group, invitees: invite)) }
        return start(.newChallenge)
    }

    /// New group, on the kind asked for where there are two.
    @discardableResult
    func openNewGroup(kind: AtGroupKind? = nil) -> Bool {
        guard phase != nil else { return false }
        hints.startGroup(kind)
        return start(.newGroup)
    }

    /// The web's privacy policy, terms or contact page, in a Safari sheet.
    func openLegal(_ page: LegalPage) { legalPage = page }

    // MARK: The sheets that are no page

    @discardableResult
    func openLogSheet(trackerUri: String? = nil, date: String? = nil, rkey: String? = nil, edit: Bool = false) -> Bool {
        guard phase != nil else { return false }
        overlays.openLogSheet(trackerUri: trackerUri, date: date, rkey: rkey, edit: edit)
        return true
    }

    /// The sheet behind the tab bar's plus: log or start something. Nothing
    /// while the app loads.
    @discardableResult
    func openAddSheet() -> Bool {
        guard phase == .ready else { return false }
        overlays.openAddSheet()
        return true
    }
}
