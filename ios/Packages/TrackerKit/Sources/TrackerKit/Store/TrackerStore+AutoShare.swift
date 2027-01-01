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
// - A post with no connection to go by stays due (`ShareLedger.Waiting`) and
//   goes at the next chance: back online, at the next launch, or with the next
//   log. A milestone counts as shared only once its post is up. One the host
//   turns down says so, and isn't tried again.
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

    /// On until it is turned off, and off while what you chose is kept where
    /// this app can't read it (`inPrivateSpace`, D-50).
    var isAutoShareEnabled: Bool {
        PreferencesValue(raw: preferences?.value ?? [:]).effectiveAutoShareEnabled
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
    /// - Parameter rkey: the entry's.
    func maybeAutoShare(_ tracker: RepoRecord, entry rkey: String) {
        defer { sendWaitingShares() }
        guard let (did, current, share) = sharing(tracker) else { return }
        switch trigger(of: share) {
        case "cadence":
            guard isCadenceDue(share, did: did, uri: current.uri) else { return }
            shareDue(current, share, "log:\(rkey)", entry: rkey, did: did)
        case "record":
            guard newBest(rkey, of: current) != nil else { return }
            shareDue(current, share, "record:\(rkey)", entry: rkey, did: did)
        default:
            // Shares each milestone once, not with every log after it.
            guard let milestone = milestoneReached(current, share),
                  !shares.hasFiredMilestone(did: did, trackerUri: current.uri, event: milestone) else { return }
            shareDue(current, share, milestone, entry: rkey, did: did)
        }
    }

    /// `maybeAutoShareMilestone`: the same for a project's step just ticked,
    /// every so many of them, or once when all are done.
    func maybeAutoShareMilestone(_ project: RepoRecord, step: String) {
        defer { sendWaitingShares() }
        guard let (did, current, share) = sharing(project) else { return }
        if trigger(of: share) == ShareTrigger.goal.rawValue {
            guard let milestone = milestoneReached(current, share),
                  !shares.hasFiredMilestone(did: did, trackerUri: current.uri, event: milestone) else { return }
            shareDue(current, share, milestone, did: did)
        } else if isCadenceDue(share, did: did, uri: current.uri) {
            shareDue(current, share, "log:\(step)", step: step, did: did)
        }
    }

    /// `sendWaitingShares`: sends the posts that are due, those a lost
    /// connection held back first. Asked after every new log and every resync
    /// (a launch, back online, the app on screen again); one pass at a time.
    ///
    /// A post goes by itself only on the day it became due: its words are
    /// about that day ("1:30 of Focus today", "this week"), and the next
    /// morning they would read as news. After that a log's own post is let go,
    /// while a milestone stays due, unmarked, for the next log that finds it
    /// met.
    func sendWaitingShares() {
        guard !isSharing, isOnline, let did, !shares.waiting(did: did).isEmpty else { return }
        isSharing = true
        let generation = generation
        Task {
            guard generation == self.generation else { return }
            let stands = await sessionStands()
            guard generation == self.generation else { return }
            guard stands else { return isSharing = false }
            await sendShares(did: did, generation: generation)
        }
    }
}

private extension TrackerStore {
    typealias Post = (message: String, embed: ExternalEmbed?, link: String, ogImageUrl: String)

    /// One pass over the posts that are due.
    func sendShares(did: String, generation: Int) async {
        var tried: Set<String> = []
        /// What this pass has posted, by tracker: several logs waiting on one
        /// may come to the same words.
        var said: [String: Set<String>] = [:]
        while let due = shares.waiting(did: did).first(where: { !tried.contains($0.post) }) {
            tried.insert(due.post)
            guard let current = currentTracker(due.uri) else {
                if isTrackerGone(due.uri) { shares.drop(due, did: did) }
                continue
            }
            let isToday = due.day == clock.cal.dayKey(clock.now())
            guard isToday, let (_, _, share) = sharing(current), let post = content(of: due, current, share),
                  said[due.uri]?.contains(post.message) != true else {
                if !due.isMilestone { shares.drop(due, did: did) }
                continue
            }
            do {
                _ = try await services.sendComposedPost(did: did, post: ComposedPost(
                    message: post.message, embed: post.embed?.json, ogImageUrl: URL(string: post.ogImageUrl), rkey: due.post))
                guard generation == self.generation else { return }
                if said.isEmpty { toasts.push("Shared to Bluesky", .success, ttl: .milliseconds(2500)) }
                said[due.uri, default: []].insert(post.message)
            } catch {
                guard generation == self.generation else { return }
                if retryable(error, online: isOnline) { break }
                // The host won't have it: asking again would only be refused again.
                let name = current.tracker.name
                toasts.push("Couldn’t share \(name.isEmpty ? "your log" : name) to Bluesky.", .error)
            }
            if due.isMilestone { shares.markMilestone(did: did, trackerUri: due.uri, event: due.event) }
            shares.drop(due, did: did)
        }
        isSharing = false
    }

    /// A post is due. A tracker's first is only ever offered, in the composer;
    /// the rest wait until they have gone.
    func shareDue(_ tracker: RepoRecord, _ share: ShareConfig, _ event: String, entry: String? = nil, step: String? = nil,
                  did: String) {
        let due = ShareLedger.Waiting(uri: tracker.uri, event: event, entry: entry, step: step,
                                      day: clock.cal.dayKey(clock.now()), post: ids.tid())
        guard !shares.hasSharedBefore(did: did, trackerUri: tracker.uri) else { return shares.hold(due, did: did) }
        if due.isMilestone { shares.markMilestone(did: did, trackerUri: tracker.uri, event: event) }
        guard let post = content(of: due, tracker, share) else { return }
        compose.open(SharePayload(kind: .log, message: post.message, embed: post.embed, link: post.link,
                                  ogImageUrl: post.ogImageUrl, trackerUri: tracker.uri, firstRun: true))
    }

    /// `dueShareContent`: what a due post says, from what is logged now; nil
    /// once it isn't so any more (the entry is gone, the step unticked, the
    /// goal not met).
    func content(of due: ShareLedger.Waiting, _ tracker: RepoRecord, _ share: ShareConfig) -> Post? {
        if due.isMilestone, milestoneReached(tracker, share) != due.event { return nil }
        let trigger = trigger(of: share)
        if tracker.substrate == .project {
            let steps = steps(done: tracker)
            if let step = due.step {
                guard trigger != ShareTrigger.goal.rawValue, steps.done.contains(where: { JSText.utf8Equal($0, step) }) else { return nil }
            }
            let percent = Int(jsRound(Double(steps.done.count) / Double(steps.total) * 100)), name = tracker.value["name"]
            return ShareText.accountabilityPost(name: jsTruthy(name) ? jsString(name) : "My project",
                                                substrate: Substrate.project.rawValue, event: due.isMilestone ? .goal : .log,
                                                figure: ShareFigure(valueText: "\(percent)% complete"), share: share,
                                                handle: shareHandle, ref: shareHandle ?? did, links: links)
        }
        let entry = due.entry.flatMap { rkey in entries(for: tracker.uri).first { $0.rkey == rkey } }
        let note = entry?.value["note"]?.stringValue
        if due.isMilestone { return shareContent(tracker, note: note, event: due.event.hasPrefix("goal") ? .goal : .streak) }
        guard let entry, trigger == (due.event.hasPrefix("record:") ? "record" : "cadence") else { return nil }
        guard trigger == "record" else { return shareContent(tracker, note: note) }
        return newBest(entry.rkey, of: tracker).map { shareContent(tracker, note: note, event: .record, valueScaled: $0) }
    }

    /// `share.trigger || 'cadence'`.
    func trigger(of share: ShareConfig) -> String? {
        let trigger = share.raw["trigger"]
        return jsTruthy(trigger) ? trigger?.stringValue : ShareTrigger.cadence.rawValue
    }

    /// A number's day that beats every other, as it is stored; nil for one
    /// that doesn't, and for the first ever, which is no best. One session,
    /// row or match is no best of a tracker.
    func newBest(_ rkey: String, of tracker: RepoRecord) -> Int? {
        guard tracker.substrate == .number else { return nil }
        let rows = entries(for: tracker.uri)
        guard let value = rows.first(where: { $0.rkey == rkey })?.value["value"]?.intValue else { return nil }
        let before = Metrics.allTimeMaxScaled(rows.filter { $0.rkey != rkey }.map(\.dayValue))
        return before > 0 && Double(value) > before ? value : nil
    }

    /// A project's ticked steps, and how many there are, never none.
    func steps(done project: RepoRecord) -> (done: [String], total: Int) {
        let steps = project.tracker.milestonesRaw ?? []
        return (steps.compactMap { step in
            jsTruthy(step.objectValue?["done"]) ? step.objectValue?["id"]?.stringValue ?? "" : nil
        }, max(steps.count, 1))
    }

    /// The account, the tracker as the store has it and how it shares; nil
    /// when nothing of it may be posted by itself. A build with no web address
    /// has nowhere for the link to lead (C-35).
    func sharing(_ tracker: RepoRecord) -> (did: String, tracker: RepoRecord, share: ShareConfig)? {
        guard let did, !links.origin.isEmpty else { return nil }
        let current = currentTracker(tracker.uri) ?? tracker
        guard let share = current.tracker.share, share.effectiveEnabled, isAutoShareEnabled, !current.isReadOnly,
              !Connections.hasConnection(current), spaceOf(current) == nil else { return nil }
        return (did, current, share)
    }

    /// Counts one more log toward the tracker's "every N".
    func isCadenceDue(_ share: ShareConfig, did: String, uri: String) -> Bool {
        shares.bumpAndShouldShare(did: did, trackerUri: uri, every: jsNumber(share.raw["every"])).fire
    }

    /// The milestone a tracker is at under its trigger, as the key it is
    /// posted once under; nil for none.
    func milestoneReached(_ tracker: RepoRecord, _ share: ShareConfig) -> String? {
        switch trigger(of: share) {
        case "goal" where tracker.substrate == .project:
            let steps = steps(done: tracker)
            return steps.done.count >= steps.total ? "goal" : nil
        case "goal":
            // The rows are joined with their private parts here, and a post is
            // public: a goal others can't read is met in silence.
            return FieldPrivacy.goalOnBroadcast(tracker) ? goalReached(tracker, entries(for: tracker.uri)) : nil
        case "streak":
            // A time tracker's days count by their sessions, as its goal does.
            let rows = entries(for: tracker.uri)
            let days = tracker.substrate == .time ? Analytics.dailyItemCounts(rows) : rows.map(\.dayValue)
            let streak = Metrics.streakMilestone(Metrics(cal: clock.cal).habitStreak(
                days, period: Metrics.habitPeriod(tracker), target: Metrics.habitTarget(tracker), now: clock.now()))
            return streak > 0 ? "streak-\(streak)" : nil
        default:
            return nil
        }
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
}
