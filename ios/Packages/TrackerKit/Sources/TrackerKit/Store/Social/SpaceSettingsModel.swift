// Settings, Private spaces (docs/ios/port/13-screens-social-you.md §16.2;
// `src/hooks/useSpaceSettings.js`): whether spaces work here, your own space
// and what is in it, and your groups. `SpaceStore` toasts what fails.

import Foundation
import Observation

@MainActor @Observable public final class SpaceSettingsModel {
    /// "Just you".
    public struct Personal: Sendable, Hashable {
        /// nil until it is made.
        public var uri: String?
        public var exists: Bool { uri != nil }
        /// The trackers in it, by name.
        public var trackers: [TrackerRef]
        /// The ones outside it whose private columns or routes it keeps.
        public var forms: [PrivateFormRow]
        public var words: String

        public init(uri: String?, trackers: [TrackerRef], forms: [PrivateFormRow], words: String) {
            self.uri = uri
            self.trackers = trackers
            self.forms = forms
            self.words = words
        }
    }

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let rows: GroupRowsModel
    /// A check asked for here is running.
    public private(set) var isChecking = false
    /// What the last check found, said until the next.
    public private(set) var said = RecheckWords(text: "")
    /// Your own space is being made.
    public private(set) var isMaking = false

    public init(_ cx: SocialContext) {
        self.cx = cx
        rows = GroupRowsModel(cx)
    }

    public func start() { rows.start() }
    public func stop() { rows.stop() }

    public var isOnline: Bool { cx.sync.online }
    public var gate: SpaceGate { SpacesView.spaceGate(cx.spaces.gateInput, online: isOnline) }

    public var personal: Personal {
        let store = cx.store, trackers = store.trackers, uri = cx.spaces.personal
        let inside = SpacesView.trackersInSpace(trackers, space: uri, spaceOf: store.spaceOf)
            .stableSorted { jsLocaleCompare(Analytics.truthyString($0.value["name"]) ?? "", Analytics.truthyString($1.value["name"]) ?? "") < 0 }
        let forms = SpacesView.formsWithPrivateColumns(trackers, spaceOf: store.spaceOf)
        // Routes count too, so it never reads empty while it holds them.
        let words = SpacesView.personalWords(exists: uri != nil, count: inside.count, columns: forms.reduce(0) { $0 + $1.columns.count },
                                             routes: forms.count(where: \.routes))
        return Personal(uri: uri, trackers: inside, forms: forms, words: words)
    }

    /// Yours first.
    public var groups: [GroupRow] { rows.groups.stableSorted { $0.mine && !$1.mine } }

    /// Asks again whether spaces work here, then says what changed.
    public func recheck() async {
        guard !isChecking else { return }
        isChecking = true
        said = RecheckWords(text: "")
        let ticket = cx.ticket, before = gate
        let answered = await cx.spaces.refresh(force: true).answered
        isChecking = false
        guard cx.holds(ticket) else { return }
        said = SpacesView.recheckWords(before: before, cx.spaces.gateInput, online: isOnline, answered: answered)
    }

    /// Makes your own space; nil when it couldn't be.
    @discardableResult public func makePersonal() async -> String? {
        guard !isMaking else { return nil }
        isMaking = true
        defer { isMaking = false }
        return await cx.spaces.ensurePersonalSpace()
    }
}
