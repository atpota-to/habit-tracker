// Counting a challenge with a tracker Apple Health fills in
// (docs/ios/port/25-health-opt-in.md §3.5, §9.4). A board reads the account's
// entries, so figures that stay on this device can't count until their owner
// copies them in: the Join sheet's card for one says so, and its box is the
// consent.

import Foundation

public extension TrackerStore {
    /// What Apple Health adds to the cards of the trackers a challenge can be
    /// counted with, by URI. One whose card is the sheet's own isn't in it.
    ///
    /// - Parameter facts: what Apple Health answered (`healthJoinFacts`). One
    ///   not there is taken to be as this device's own file says.
    func healthJoinCards(_ challenge: ChallengeRef, _ trackers: [TrackerRef], facts: [String: HealthDeviceFacts] = [:]) -> JoinChallengeState.Cards {
        let words = DateWords(locale: clock.locale, cal: clock.cal), today = clock.cal.dayKey(clock.now())
        var cards: JoinChallengeState.Cards = [:]
        for tracker in trackers {
            let at = healthStanding(tracker)
            guard at.link != nil, let preset = (at.choice?.preset).flatMap(HealthPresets.preset) else { continue }
            let known = facts[tracker.uri] ?? HealthDeviceFacts(
                available: healthIsAvailable, request: .unknown, save: .notApplicable, hasFigures: at.hasFigures, device: healthDeviceWord)
            let card = HealthJoinConsent.card(
                state: at.state(known), preset: preset, trackerName: at.facts.name, challengeStart: challenge.challenge.startDate,
                today: today, isGroup: challenge.spaceURI != nil, device: healthDeviceWord, words: words, flags: healthFlags)
            if card != HealthJoinConsent.Card() { cards[tracker.uri] = card }
        }
        return cards
    }

    /// Whether Apple Health would ask about any of them again.
    func healthJoinFacts(_ trackers: [TrackerRef]) async -> [String: HealthDeviceFacts] {
        var facts: [String: HealthDeviceFacts] = [:]
        for tracker in trackers where healthStanding(tracker).isUsedHere { facts[tracker.uri] = await healthDeviceFacts(for: tracker) }
        return facts
    }

    /// Its box was ticked: its figures are copied in from now on, and those
    /// from the challenge's first day.
    ///
    /// - Returns: false when that couldn't be kept on this device, which has
    ///   been said; it doesn't count then, so nothing should be joined.
    func copyHealth(of trackerURI: String, into challenge: ChallengeRef) -> Bool {
        guard let tracker = tracker(byUri: trackerURI) else { return false }
        let at = healthStanding(tracker)
        guard at.isUsedHere, var choice = at.choice, choice.read, let preset = HealthPresets.preset(choice.preset) else { return false }
        let consent = HealthJoinConsent.consent(
            preset, challengeStart: challenge.challenge.startDate, today: clock.cal.dayKey(clock.now()), repo: at.facts.repo,
            scope: at.facts.scope, now: clock.now())
        choice.destination = .tracker
        choice.copyPast = consent.copyPast
        return applyHealth(HealthApply(choice: choice, linkIn: .record, consent: consent), to: trackerURI)
    }
}
