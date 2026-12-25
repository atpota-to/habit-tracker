// Posting to Bluesky as you log (docs/ios/port/02-store.md §1.7, §2.12,
// vectors §5.15; `src/state/trackerStore.js#logShareContent`,
// `#maybeAutoShare`, `#maybeAutoShareMilestone` and the settings over them): a
// tracker set to share puts what is newly logged to it on your own Bluesky, as
// often as it says or when a goal, a best or a streak is reached.
//
// - Nothing from a space is ever posted, whatever the tracker says: the post
//   would tell everyone what was kept off the public network.
// - The first post of a tracker is only ever offered in the composer. Once one
//   was posted from there the rest go by themselves.
// - Only what is newly logged counts: never an edit, an Undo, an import or a
//   day another app logged.
// - The log is saved already, so a post that fails says nothing, and it isn't
//   kept to try again: a late "today" would be wrong.
//
// Whether to post is decided in the same run of the main actor as the log, so
// two logs never count as one; only the post itself waits for the network.

import Foundation

// MARK: - The settings

public extension TrackerStore {
    /// Saves how a tracker posts. Turned off, it keeps the rest for next time.
    func saveShareConfig(_ tracker: RepoRecord, _ config: ShareConfig?) {
        var config = config ?? ShareConfig(raw: [:])
        if !config.effectiveEnabled { config.enabled = false }
        updateTracker(tracker, ["share": .set(.object(config.raw))])
    }

    /// The composer posted this tracker's first post, or a preview of one:
    /// from now on it posts by itself. Never for one closed without posting.
    func markTrackerShared(_ trackerUri: String) {
        guard let did else { return }
        shares.markSharedBefore(did: did, trackerUri: trackerUri)
    }

    /// The account's own switch, over every tracker's.
    func setAutoShareEnabled(_ on: Bool) async {
        await savePreferences(["autoShareEnabled": .set(.bool(on))])
    }

    /// On until it is turned off.
    var isAutoShareEnabled: Bool {
        preferences?.value["autoShareEnabled"] != .bool(false)
    }

    func setHaptics(_ on: Bool) async {
        await savePreferences(["haptics": .set(.bool(on))])
    }

    /// Opens the composer with what this tracker would post now. It counts
    /// toward nothing, but posting it is the tracker's first post.
    ///
    /// - Parameters:
    ///   - share: the settings as they are on screen, saved or not.
    ///   - visibility: likewise, for the composer to say when the tracker is
    ///     off your profile.
    func previewTrackerShare(_ tracker: RepoRecord, share: ShareConfig? = nil, visibility: TrackerVisibility? = nil) {
        let post = shareContent(tracker, share: share)
        compose.open(SharePayload(kind: .log, message: post.message, embed: post.embed, link: post.link,
                                  ogImageUrl: post.ogImageUrl, subject: tracker.uri, trackerUri: tracker.uri,
                                  visibility: visibility?.rawValue))
    }
}

// MARK: - Sharing what was logged

extension TrackerStore {
    /// `maybeAutoShare`: posts something just logged, when its tracker shares
    /// and this is a time to. Asked by a writer once the new entry is in the
    /// state, and only for a new one.
    ///
    /// - Parameter number: a number's value, stored, and its day, which can be
    ///   a new best. One session, row or match is no best of a tracker.
    func maybeAutoShare(_ tracker: RepoRecord, note: String? = nil, number: (value: Int, day: String)? = nil) {
        guard let (did, current, share) = sharing(tracker), !Connections.hasConnection(current) else { return }
        let uri = tracker.uri, rows = entries(for: uri), trigger = share.raw["trigger"]
        /// Shares each milestone once, not with every log after it.
        func isFirst(_ milestone: String) -> Bool {
            guard !shares.hasFiredMilestone(did: did, trackerUri: uri, event: milestone) else { return false }
            shares.markMilestone(did: did, trackerUri: uri, event: milestone)
            return true
        }

        switch jsTruthy(trigger) ? trigger?.stringValue : ShareTrigger.cadence.rawValue {
        case "cadence":
            guard isCadenceDue(share, did: did, uri: uri) else { return }
            post(tracker, shareContent(current, note: note), did: did)
        case "goal":
            // The rows are joined with their private parts here, and a post is
            // public: a goal others can't read is met in silence.
            guard FieldPrivacy.goalOnBroadcast(current), let milestone = goalReached(current, rows), isFirst(milestone) else { return }
            post(tracker, shareContent(current, note: note, event: .goal), did: did)
        case "record":
            guard let number else { return }
            let before = Metrics.allTimeMaxScaled(rows.filter { $0.value["date"]?.stringValue != number.day }.map(\.dayValue))
            // The first one ever is no best.
            guard before > 0, Double(number.value) > before else { return }
            post(tracker, shareContent(current, note: note, event: .record, valueScaled: number.value), did: did)
        case "streak":
            // A time tracker's days count by their sessions, as its goal does.
            let days = current.substrate == .time ? Analytics.dailyItemCounts(rows) : rows.map(\.dayValue)
            let streak = Metrics.streakMilestone(Metrics(cal: clock.cal).habitStreak(
                days, period: Metrics.habitPeriod(current), target: Metrics.habitTarget(current), now: clock.now()))
            guard streak > 0, isFirst("streak-\(streak)") else { return }
            post(tracker, shareContent(current, note: note, event: .streak), did: did)
        default:
            return
        }
    }

    /// `maybeAutoShareMilestone`: the same for a project's step just ticked,
    /// every so many of them, or once when all are done.
    func maybeAutoShareMilestone(_ project: RepoRecord) {
        guard let (did, current, share) = sharing(project) else { return }
        let uri = project.uri, steps = current.tracker.milestonesRaw ?? []
        let done = steps.count { jsTruthy($0.objectValue?["done"]) }, total = max(steps.count, 1)
        var event = ShareEvent.log
        if share.raw["trigger"]?.stringValue == ShareTrigger.goal.rawValue {
            guard done >= total, !shares.hasFiredMilestone(did: did, trackerUri: uri, event: "goal") else { return }
            shares.markMilestone(did: did, trackerUri: uri, event: "goal")
            event = .goal
        } else if !isCadenceDue(share, did: did, uri: uri) {
            return
        }
        let percent = Int(jsRound(Double(done) / Double(total) * 100)), name = current.value["name"]
        post(project, ShareText.accountabilityPost(name: jsTruthy(name) ? jsString(name) : "My project",
                                                   substrate: Substrate.project.rawValue, event: event,
                                                   figure: ShareFigure(valueText: "\(percent)% complete"), share: share,
                                                   handle: shareHandle, ref: shareHandle ?? did, links: links), did: did)
    }
}

private extension TrackerStore {
    typealias Post = (message: String, embed: ExternalEmbed?, link: String, ogImageUrl: String)

    /// The account, the tracker as the store has it and how it shares; nil
    /// when nothing of it may be posted. A build with no web address has
    /// nowhere for the link to lead (C-35).
    func sharing(_ tracker: RepoRecord) -> (did: String, tracker: RepoRecord, share: ShareConfig)? {
        guard let did, !links.origin.isEmpty else { return nil }
        let current = currentTracker(tracker.uri) ?? tracker
        guard let share = current.tracker.share, share.effectiveEnabled, isAutoShareEnabled, !current.tracker.isArchived,
              spaceOf(current) == nil else { return nil }
        return (did, current, share)
    }

    /// Counts one more log toward the tracker's "every N".
    func isCadenceDue(_ share: ShareConfig, did: String, uri: String) -> Bool {
        shares.bumpAndShouldShare(did: did, trackerUri: uri, every: jsNumber(share.raw["every"])).fire
    }

    /// What a goal now met is latched as; nil for one that isn't.
    ///
    /// A time tracker's goal reads whole days, and one counting from a start
    /// (D-30) leaves out what came before it, so those two are the goal
    /// engine's to say. Each start is a goal of its own: begun again, it can be
    /// shared again. A goal counting everything carries a start too once it has
    /// a finish or checkpoints, and that one must never post it twice.
    func goalReached(_ tracker: RepoRecord, _ rows: [RepoRecord]) -> String? {
        let goal = tracker.tracker.goal?.raw, start = goal?["startDate"]
        let countsFromStart = goal?["countFrom"]?.stringValue == "start"
        let isMet = tracker.substrate == .time || countsFromStart
            ? GoalEngine(cal: clock.cal, viewer: unitsViewer).deriveGoalStatus(tracker, entries: rows, now: clock.now()).met == true
            : Metrics.goalReached(tracker, rows.map(\.dayValue))
        guard isMet else { return nil }
        guard countsFromStart, jsTruthy(start) else { return "goal" }
        return "goal:\(Dates(cal: clock.cal, words: DateWords(locale: clock.locale, cal: clock.cal)).stampDay(raw: start))"
    }

    /// The handle a post is signed with; nil until it is known, when its link
    /// names the DID.
    var shareHandle: String? {
        handle.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// `logShareContent`: the words, card and link, the figure from the state
    /// as it is after the log.
    ///
    /// - Parameter share: a draft of the config, over the tracker's own.
    func shareContent(_ tracker: RepoRecord, note: String? = nil, event: ShareEvent = .log, valueScaled: Int? = nil,
                      share: ShareConfig? = nil) -> Post {
        let current = currentTracker(tracker.uri) ?? tracker
        let figure = ShareLog.logShareFigure(current, entries: entries(for: tracker.uri), valueScaled: valueScaled, now: clock.now(),
                                             engine: GoalEngine(cal: clock.cal, viewer: unitsViewer), metrics: Metrics(cal: clock.cal),
                                             locale: clock.locale, cal: clock.cal, viewer: unitsViewer)
        return ShareText.accountabilityPost(name: current.tracker.name, substrate: current.substrate?.rawValue, event: event,
                                            figure: figure, note: note, share: share ?? current.tracker.share, handle: shareHandle,
                                            ref: shareHandle ?? did, links: links)
    }

    /// Posts it, or offers it in the composer when it is the tracker's first.
    func post(_ tracker: RepoRecord, _ post: Post, did: String) {
        guard shares.hasSharedBefore(did: did, trackerUri: tracker.uri) else {
            compose.open(SharePayload(kind: .log, message: post.message, embed: post.embed, link: post.link,
                                      ogImageUrl: post.ogImageUrl, trackerUri: tracker.uri, firstRun: true))
            return
        }
        let composed = ComposedPost(message: post.message, embed: post.embed?.json, ogImageUrl: URL(string: post.ogImageUrl))
        let generation = generation
        Task {
            guard (try? await services.sendComposedPost(did: did, post: composed)) != nil, generation == self.generation else { return }
            toasts.push("Shared to Bluesky", .success, ttl: .milliseconds(2500))
        }
    }
}
