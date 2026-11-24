import Foundation

// A challenge's Join sheet and Apple Health (25 §3.5, §9.4, §9.6 W11 and
// W12). A challenge's board counts the entries in the account, so a tracker
// whose figures from Apple Health stay on this device cannot count until
// they are copied in. Each compatible tracker's card says so, and carries
// the consent box that copies them; Join waits for it.
//
// The web has no such feature, so nothing here follows a JS file.

/// A checkbox's label and the line under it.
public struct CheckboxWords: Sendable, Hashable {
    public var label: String
    public var description: String

    public init(label: String, description: String) {
        self.label = label
        self.description = description
    }
}

public enum HealthJoinConsent {
    /// What Apple Health adds to one tracker's card in the Join sheet. All
    /// nil: the card is 13's, unchanged.
    public struct Card: Sendable, Hashable {
        /// Appended to the card's description, with its leading space.
        public var descriptionSuffix: String?
        /// The consent box inside the card, off.
        public var checkbox: CheckboxWords?
        /// Why the card cannot be chosen; it is disabled.
        public var disabledReason: String?
        /// The foot's reason, announced, while this card is chosen and its
        /// box unticked: Join waits for it.
        public var blocker: String?

        public init(descriptionSuffix: String? = nil, checkbox: CheckboxWords? = nil, disabledReason: String? = nil,
                    blocker: String? = nil) {
            self.descriptionSuffix = descriptionSuffix
            self.checkbox = checkbox
            self.disabledReason = disabledReason
            self.blocker = blocker
        }

        /// A card Apple Health changes nothing on.
        public static let unchanged = Card()
    }

    /// The card for a tracker in its Apple Health state (25 §3.5's table).
    ///
    /// - A link that only saves, or none: unchanged, since its entries are
    ///   the person's own logs.
    /// - A sensitive type's: disabled, its figures never leave the device.
    /// - Copying switched off (`flags.copying` false, the App Review
    ///   fallback): disabled the same way, since nothing it reads can be
    ///   copied in to count.
    /// - Synced here with its figures on the device only: the suffix, the
    ///   consent box from the first day the consent copies (`consent`'s
    ///   `pastFrom`, else its `from`: the challenge's first day when it has
    ///   one, else today), and the blocker.
    /// - Already copied into the account, from here or (copying held here)
    ///   from another device: unchanged. The Join gives no consent, so it
    ///   never moves the record's `publishFrom` past the other device's
    ///   (§9.3).
    /// - Synced on another device, or on a device with no Apple Health:
    ///   disabled, join from there.
    /// - Apple Health would ask again here: disabled, do that first.
    /// - Paused while archived: unchanged (a challenge offers no archived
    ///   tracker).
    ///
    /// `challengeStart` and `today` are day keys; `isGroup` is a group's
    /// challenge, whose box says the figures go into the group's space.
    public static func card(state: HealthLinkState, preset: HealthPreset, trackerName: String, challengeStart: String?,
                            today: String, isGroup: Bool, device: DeviceWord, words: DateWords, flags: HealthFlags) -> Card {
        let c = HealthWords.Context(device: device, dates: words, spaces: false)
        let summary: HealthLinkSummary
        switch state {
        case .notLinked, .paused: return .unchanged
        case .active(let link): summary = link.summary
        case .elsewhere(let s), .unavailableHere(let s), .needsAccess(let s): summary = s
        }
        guard summary.read else { return .unchanged }
        if case .device(locked: true) = summary.figures { return Card(disabledReason: HealthWords.joinSensitive(c)) }
        if HealthPolicy.tier(of: preset.metric) == .sensitive { return Card(disabledReason: HealthWords.joinSensitive(c)) }
        if !HealthPolicy.mayCopy(preset.metric, flags: flags) { return Card(disabledReason: HealthWords.joinSensitive(c)) }
        switch state {
        case .active:
            switch summary.figures {
            case .copied, .copiedElsewhere: return .unchanged
            case .notApplicable: return .unchanged
            case .device:
                let box = HealthWords.joinCheckbox(preset, tracker: trackerName, from: firstDay(challengeStart, today: today),
                                                   isGroup: isGroup, c)
                return Card(descriptionSuffix: HealthWords.joinSuffix(c),
                            checkbox: CheckboxWords(label: box.title, description: box.description),
                            blocker: HealthWords.joinBlocker(preset, tracker: trackerName))
            }
        case .needsAccess:
            return Card(disabledReason: HealthWords.joinNeedsAccess(tracker: trackerName, c))
        case .elsewhere, .unavailableHere:
            return Card(disabledReason: HealthWords.joinElsewhere)
        case .notLinked, .paused:
            return .unchanged
        }
    }

    /// The copy consent a Join with the box ticked gives (25 §3.5): from
    /// the later of today and the challenge's first day (today when it has
    /// none), and, for a challenge that began before today, the days since
    /// its first day as history (`copyPast`, `pastFrom`). A first day that
    /// is no day key is none.
    public static func consent(challengeStart: String?, today: String, repo: HealthRepo, now: Date) -> CopyConsent {
        let start = challengeStart.flatMap { LocalDay.isValid($0) ? $0 : nil }
        let past = start.flatMap { $0 < today ? $0 : nil }
        return CopyConsent(confirmedAt: ISOTime.string(now), wordsVersion: HealthWords.consentVersion,
                           from: startDay(start, today: today), copyPast: past != nil, pastFrom: past, repo: repo,
                           origin: .challengeJoin)
    }

    /// The day copying starts from: the challenge's first day when it is
    /// later than today, else today.
    private static func startDay(_ challengeStart: String?, today: String) -> String {
        guard let start = challengeStart, LocalDay.isValid(start), start > today else { return today }
        return start
    }

    /// The first day the consent copies, which the box names (25 §3.5's
    /// `{1 November}`): `consent`'s `pastFrom ?? from`, the challenge's
    /// first day when it is a day key, earlier or later than today, else
    /// today.
    private static func firstDay(_ challengeStart: String?, today: String) -> String {
        guard let start = challengeStart, LocalDay.isValid(start) else { return today }
        return start
    }
}
