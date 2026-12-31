// Counting an Apple Health tracker in a challenge
// (docs/ios/port/25-health-opt-in.md §3.5, §9.4). A board counts entries in
// the account, so a tracker whose figures stay on this device can't count
// until its owner copies them in: the Join sheet's card for it says so, and
// its box, off until ticked, is the consent.

import Foundation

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
    /// What Apple Health adds to a compatible tracker's card. All nil: the
    /// card is the sheet's own.
    public struct Card: Sendable, Hashable {
        public var descriptionSuffix: String?
        /// Off to start with.
        public var checkbox: CheckboxWords?
        /// The card can't be chosen, and why.
        public var disabledReason: String?
        /// Why Join waits while the card is chosen and its box isn't ticked.
        public var blocker: String?

        public init(descriptionSuffix: String? = nil, checkbox: CheckboxWords? = nil, disabledReason: String? = nil,
                    blocker: String? = nil) {
            self.descriptionSuffix = descriptionSuffix
            self.checkbox = checkbox
            self.disabledReason = disabledReason
            self.blocker = blocker
        }
    }

    /// `challengeStart` is the challenge's `startDate` as its record has it, a
    /// datetime or a day, and `today` a local day key. A public challenge of
    /// a form, workouts included, is counted on this device and no board
    /// reads it, so its cards stay as they are (C-234). With copying off in
    /// this build there is no box: agreeing would count nothing (§10.2).
    public static func card(state: HealthLinkState, preset: HealthPreset, trackerName: String, challengeStart: String?,
                            today: String, isGroup: Bool, device: DeviceWord, words: DateWords,
                            flags: HealthFlags = .shipping) -> Card {
        if !isGroup, preset.sport != nil || preset.mapping?.substrate == .dataset { return Card() }
        let never = Card(disabledReason: HealthWords.joinSensitive(device))
        switch state {
        case .notLinked, .paused, .otherReader:
            return Card()
        case .notRead where preset.sport != nil:
            return Card()
        case .elsewhere(let s), .unavailableHere(let s), .notRead(let s):
            guard s.read else { return Card() }
            return preset.isSensitive ? never : Card(disabledReason: HealthWords.joinElsewhere)
        case .needsAccess(let s):
            guard s.read else { return Card() }
            if preset.isSensitive { return never }
            return Card(disabledReason: HealthWords.joinNeedsAccess(tracker: trackerName, device))
        case .active(let link):
            guard link.summary.read else { return Card() }
            switch link.summary.figures {
            case .notApplicable, .copied, .copiedElsewhere:
                return Card()
            case .waiting:
                return Card(disabledReason: HealthWords.widenedNote(preset, tracker: trackerName, device))
            case .device(let locked):
                if locked || !HealthPolicy.mayCopy(preset.metric, flags: flags) { return never }
                let box = HealthWords.joinCheckbox(preset, tracker: trackerName, from: start(challengeStart) ?? today,
                                                   today: today, isGroup: isGroup, words)
                return Card(descriptionSuffix: HealthWords.joinSuffix(device),
                            checkbox: CheckboxWords(label: box.title, description: box.description),
                            blocker: HealthWords.joinBlocker(preset, tracker: trackerName))
            }
        }
    }

    /// The challenge's first day, which the box says whether it has begun or
    /// not: the date part, as the board reads it. It is someone else's record:
    /// what isn't a day there is (`0000-00-00`) is no start, never one before
    /// every day.
    private static func start(_ challengeStart: String?) -> String? {
        let day = Groups.dayOf(challengeStart)
        return isRealDay(day) ? day : nil
    }

    /// What ticking the box agreed to. Copying starts today, or with a
    /// challenge that starts later; one already begun also has its earlier
    /// days copied. `preset` is the card's, `scope` a workout tracker's
    /// (`HealthCopyScope.of`).
    public static func consent(_ preset: HealthPreset, challengeStart: String?, today: String, repo: HealthRepo,
                               scope: HealthCopyScope?, now: Date) -> CopyConsent {
        let first = start(challengeStart) ?? today
        let begun = !HealthGate.isOnOrAfter(first, today)
        return CopyConsent(metric: preset.metric, sport: preset.sport, confirmedAt: ISOTime.string(now),
                           wordsVersion: HealthWords.consentVersion, from: begun ? today : first, copyPast: begun,
                           pastFrom: begun ? first : nil, repo: repo, origin: .challengeJoin, scope: scope)
    }
}
