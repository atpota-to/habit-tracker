// The words, link and card of every post the app composes (docs/ios/port/
// 06-utils-social.md §2.16, §3.10; vectors §5.17; `src/utils/shareText.js`):
// a tracker's accountability post, a check-in's summary, a challenge's invite,
// a chart, a board and the plain invite to the app. `SharePayload` is what the
// composer opens with (data-map §2.19), which `ComposeRequests` carries from
// the store and the screens. The message is where the person starts from:
// their mentions and the card are added when it is sent (`PostService`).
//
// Voice: someone noting their progress. No emoji, no cheerleading.
//
// A POST IS A BROADCAST SURFACE (fact 18). Only a public tracker outside every
// space goes into one the app writes (`shareableTracker`), and a form's line
// reads each row's PUBLIC value through `FieldPrivacy`, never the owner's
// joined row: a column off your profile or private never reaches the words,
// the card or the link, and a distance that isn't public posts the count. A
// route goes into the card alone, coarse, and only when it is the one public
// route among the answers (D-28).
//
// NOTHING IS EVER POSTED FOR A SPACE: a public post would name a door nobody
// outside it can open, so the builders answer nil (fact 14) and
// `ShareCompose.composeBlocker` refuses a payload naming one again.
//
// THE ORDER OF THE PARAMETERS IS PART OF THE ADDRESS: a card's address is
// what gets cached, so `og` lists them as the JS object holds them.
//
// `challengeInviteText` and `challengeCardEmbed` are the web's older words
// ("league"), kept because it still exports them; the payload never uses them.

import Foundation

/// What is being shared: your own progress, a challenge, or the app.
public enum ShareKind: String, Sendable, Codable { case log, challenge, invite }

/// The `openBskyCompose` payload.
public struct SharePayload: Sendable, Hashable {
    public var kind: ShareKind
    /// The words the composer starts with.
    public var message: String
    public var mentions: [Mention]?
    /// The link card.
    public var embed: ExternalEmbed?
    public var link: String
    /// The card's picture, fetched when it is posted.
    public var ogImageUrl: String
    /// The record shared, whose repo the post must be allowed to name.
    public var subject: String?
    public var trackerUri: String?
    /// The tracker's visibility when it isn't its saved one (a draft's).
    public var visibility: String?
    /// The names left out because they aren't public.
    public var omitted: [String]?
    /// Nothing was left to share.
    public var omittedAll: Bool?
    /// A tracker's first auto-share, previewed before it posts by itself
    /// (`trackerStore.js#autoShare`).
    public var firstRun: Bool?

    public init(kind: ShareKind, message: String, mentions: [Mention]? = nil, embed: ExternalEmbed? = nil,
                link: String, ogImageUrl: String, subject: String? = nil, trackerUri: String? = nil,
                visibility: String? = nil, omitted: [String]? = nil, omittedAll: Bool? = nil, firstRun: Bool? = nil) {
        self.kind = kind
        self.message = message
        self.mentions = mentions
        self.embed = embed
        self.link = link
        self.ogImageUrl = ogImageUrl
        self.subject = subject
        self.trackerUri = trackerUri
        self.visibility = visibility
        self.omitted = omitted
        self.omittedAll = omittedAll
        self.firstRun = firstRun
    }
}

/// Who is sharing: a link carries the handle, else the DID.
public struct ShareSession: Sendable, Hashable {
    public var did: String?
    public var handle: String?

    public init(did: String? = nil, handle: String? = nil) {
        self.did = did
        self.handle = handle
    }
}

/// What an accountability post is about, and the card's `kind`.
public enum ShareEvent: String, Sendable { case log, goal, record, streak }

/// The figure an accountability post carries (`ShareLog.logShareFigure`).
public struct ShareFigure: Sendable, Hashable {
    /// Already worded: "14.1 of 20 km", "1h 30m".
    public var valueText: String
    /// The window a total covers, "this week".
    public var period: String
    /// A running total with no window, worded "so far".
    public var total: Bool
    /// In days.
    public var streak: Int

    public init(valueText: String = "", period: String = "", total: Bool = false, streak: Int = 0) {
        self.valueText = valueText
        self.period = period
        self.total = total
        self.streak = streak
    }
}

/// One answer of a check-in, for its summary's post.
public struct SummaryAnswer: Sendable, Hashable {
    public var tracker: TrackerRef?
    /// The answer in words, "5.9 km".
    public var text: String
    /// What it wrote.
    public var entries: [EntryRef]
    /// A workout's stored PUBLIC polyline (`FieldPrivacy.broadcastRoute`),
    /// never its private part's.
    public var route: String?

    public init(tracker: TrackerRef?, text: String, entries: [EntryRef] = [], route: String? = nil) {
        self.tracker = tracker
        self.text = text
        self.entries = entries
        self.route = route
    }
}

public enum ShareText {
    /// `APP_NAME` and `APP_TAGLINE`, read rather than copied (D-14).
    public static var appName: String { AppInfo.name }
    public static var tagline: String { AppInfo.tagline }
    private static let yours = "Your records stay in your own account."

    public static let groupsPath = "/friends/groups"
    public static let boardPath = "/trackers/board"
    /// One answer's line, as long as a post's line may be.
    public static let summaryAnswerMax = 60

    /// JS `value || fallback` over text.
    private static func or(_ s: String?, _ fallback: String) -> String { s.flatMap { $0.isEmpty ? nil : $0 } ?? fallback }

    // MARK: An accountability post

    /// An accountability post's words. `event` is what it is about, `period`
    /// the window a total covers and `total` marks one with none, so a sum is
    /// never worded as if it were one log. `includeStreak: false` is the
    /// settings' "Include the figure" off: no value, no streak, no count.
    public static func logPostText(trackerName: String?, kind: String?, valueText: String?, streak: Int?, note: String?,
                                   custom: String?, includeStreak: Bool = true, event: ShareEvent = .log, period: String = "",
                                   total: Bool = false) -> String {
        let name = or(trackerName, "my tracker")
        let value = includeStreak ? valueText ?? "" : ""
        let days = includeStreak ? streak ?? 0 : 0
        let when = value.isEmpty || period.isEmpty ? "" : " \(period)"
        let andValue = value.isEmpty ? "" : ": \(value)"
        let andStreak = days >= 2 ? " · \(days)-day streak" : ""
        let line = switch event {
        case .goal: "Hit my goal on \(name)\(when)\(andValue)."
        case .record: "New best on \(name)\(andValue)."
        case .streak: days == 0 ? "Kept my streak going on \(name)." : "\(days)-day streak on \(name)."
        case .log:
            switch kind {
            case "time": (value.isEmpty ? "Logged time on \(name) today" : "\(value) of \(name) today") + andStreak
            case "list": "New entry in \(name)\(snippet(note))"
            case "project": "Milestone done on \(name)\(value.isEmpty ? "" : " (\(value))")."
            default:
                (value.isEmpty ? "Logged \(name)" : !when.isEmpty ? "\(name)\(when): \(value)"
                    : total ? "\(name) so far: \(value)" : "Logged \(name): \(value)") + andStreak
            }
        }
        let own = JSText.trim(custom ?? "")
        return own.isEmpty ? line : "\(own)\n\(line)"
    }

    /// The start of a journal's entry: 140 UTF-16 units, with no ellipsis.
    private static func snippet(_ note: String?) -> String {
        guard let note, !note.isEmpty else { return "" }
        return ": “\(JSText.utf16Prefix(JSText.trim(JSText.collapseWS(note)), 140))”"
    }

    /// An accountability post's link card; `nameOnly` keeps every figure off it.
    public static func logCardEmbed(link: String, trackerName: String?, event: ShareEvent = .log, valueText: String?, streak: Int?,
                                    image: BlobRef? = nil, period: String = "", nameOnly: Bool = false) -> ExternalEmbed? {
        let name = or(trackerName, "My tracker")
        let value = nameOnly ? "" : valueText ?? "", days = nameOnly ? 0 : streak ?? 0
        let title = switch event {
        case .log: "\(name) · \(appName)"
        case .goal: "Goal reached: \(name)"
        case .record: "Personal record: \(name)"
        case .streak: days == 0 ? "Streak: \(name)" : "\(days)-day streak: \(name)"
        }
        let description = value.isEmpty ? "\(tagline) \(yours)" : "\(value)\(period.isEmpty ? "" : " \(period)") · \(tagline)"
        return RichText.externalEmbed(uri: link, title: title, description: description, image: image)
    }

    /// A tracker's accountability post (an auto-share, or its preview), whole.
    /// `share` is the tracker's config, or a draft of it: its `message` heads
    /// the post, and `includeStreak: false` leaves every figure out of the
    /// words, the card and the picture alike. The link lands on `to`.
    public static func accountabilityPost(name: String?, substrate: String?, event: ShareEvent = .log, figure: ShareFigure = .init(),
                                          note: String? = nil, share: ShareConfig? = nil, handle: String? = nil, ref: String? = nil,
                                          to: String = "/", links: AppLinks)
        -> (message: String, embed: ExternalEmbed?, link: String, ogImageUrl: String) {
        let nameOnly = share.map { !$0.effectiveIncludeStreak } ?? false
        var og: [(String, String?)] = [("kind", event.rawValue), ("title", or(JSText.trim(name ?? ""), "My tracker")),
                                       ("handle", handle), ("subtitle", "Public accountability in the Atmosphere")]
        if !nameOnly {
            if event == .streak, figure.streak != 0 {
                og += [("value", "\(figure.streak)"), ("unit", "days")]
            } else if !figure.valueText.isEmpty {
                og.append(("value", figure.period.isEmpty ? figure.valueText : "\(figure.valueText) \(figure.period)"))
            }
        }
        let link = links.buildAppLink(ref: ref, path: to)
        let message = logPostText(trackerName: name, kind: substrate, valueText: figure.valueText, streak: figure.streak, note: note,
                                  custom: Analytics.truthyString(share?.raw["message"]), includeStreak: !nameOnly, event: event,
                                  period: figure.period, total: figure.total)
        let embed = logCardEmbed(link: link, trackerName: name, event: event, valueText: figure.valueText, streak: figure.streak,
                                 period: figure.period, nameOnly: nameOnly)
        return (message, embed, link, links.ogImageURL(og))
    }

    // MARK: The words of an invite, a chart and a board

    /// "the longest streak", "the most km".
    private static func prize(unit: String?, goalType: String?) -> String {
        if goalType == "streak" { return "the longest streak" }
        if goalType == "limit" { return "staying under the cap" }
        return unit.flatMap { $0.isEmpty ? nil : "the most \($0)" } ?? "the top spot"
    }

    private static func inviteText(_ noun: String, name: String?, unit: String?, goalType: String?) -> String {
        "I started a \(noun) on \(appName): “\(or(name, "a \(noun)"))”. Come compete for \(prize(unit: unit, goalType: goalType))."
    }

    private static func inviteCard(_ noun: String, link: String, name: String?, description: String?) -> ExternalEmbed? {
        RichText.externalEmbed(uri: link, title: "\(or(name, noun.prefix(1).uppercased() + noun.dropFirst())) · \(appName)",
                               description: or(description, "Join this \(noun) and track together in the Atmosphere."))
    }

    /// The web's older invite, which calls a challenge a league.
    public static func challengeInviteText(challengeName: String?, unit: String?, goalType: String?) -> String {
        inviteText("league", name: challengeName, unit: unit, goalType: goalType)
    }

    /// The older invite's card.
    public static func challengeCardEmbed(link: String, challengeName: String?, description: String?) -> ExternalEmbed? {
        inviteCard("league", link: link, name: challengeName, description: description)
    }

    /// The plain invite to the app.
    public static func referralInviteText() -> String {
        "I’m tracking my habits and goals on \(appName), an open app in the Atmosphere where your data stays yours."
    }

    public static func inviteCardEmbed(link: String, handle: String?) -> ExternalEmbed? {
        let who = handle.flatMap { $0.isEmpty ? nil : "@\(RichText.withoutLeading("@", $0))" } ?? ""
        return RichText.externalEmbed(uri: link, title: JSText.trim(JSText.collapseWS("Join \(who) on \(appName)")),
                                      description: "\(tagline) \(yours)")
    }

    /// "Run: 5 km (this week)".
    public static func widgetPostText(title: String?, valueText: String?, sublabel: String?) -> String {
        or(title, "My progress") + (or(valueText, "").isEmpty ? "" : ": \(valueText ?? "")")
            + (or(sublabel, "").isEmpty ? "" : " (\(sublabel ?? ""))")
    }

    public static func widgetCardEmbed(link: String, title: String?, valueText: String?, image: BlobRef? = nil) -> ExternalEmbed? {
        RichText.externalEmbed(uri: link, title: "\(or(title, "My progress")) · \(appName)",
                               description: or(valueText, "").isEmpty ? tagline : "\(valueText ?? "") · \(tagline)", image: image)
    }

    // MARK: Where a shared link lands

    // These links are public and permanent, and whoever opens one is usually
    // someone else: they name a challenge's page or a tracker's permalink, else
    // Groups and challenges, else your profile, never a page of yours alone.

    /// A public record's permalink, `/profile/:did/:nsid/:rkey`; nil for
    /// anything but a repo's at-uri, a space's included.
    public static func recordSharePath(_ uri: String?) -> String? {
        publicRecord(uri).map { "/profile/\($0.did)/\($0.nsid)/\($0.rkey)" }
    }

    private static func publicRecord(_ uri: String?) -> (did: String, nsid: String, rkey: String)? {
        let parts = (uri ?? "").unicodeScalars.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 5, parts[0] == "at:", parts[1].isEmpty, !parts[2].isEmpty, !parts[3].isEmpty, !parts[4].isEmpty else { return nil }
        return (parts[2], parts[3], parts[4])
    }

    /// Where a challenge's link opens: its page, `/challenge/:did/:rkey`, else
    /// Groups.
    public static func challengeSharePath(uri: String?) -> String {
        publicRecord(uri).map { "/challenge/\($0.did)/\($0.rkey)" } ?? groupsPath
    }

    /// Your public profile, else Home.
    public static func profileSharePath(_ s: ShareSession?) -> String {
        guard let who = handle(of: s).flatMap({ $0.isEmpty ? nil : $0 }) ?? s?.did, !who.isEmpty else { return "/" }
        return "/profile/\(who)"
    }

    /// What a link carries as `ref`.
    private static func ref(of s: ShareSession?) -> String? { s?.handle.flatMap { $0.isEmpty ? nil : $0 } ?? s?.did }

    /// The handle without its `@`; nil without one.
    private static func handle(of s: ShareSession?) -> String? {
        s?.handle.flatMap { $0.isEmpty ? nil : RichText.withoutLeading("@", $0) }
    }

    // MARK: What may be shared

    /// Is this record in a private space: its `space`, or a space's at-uri?
    public static func inSpace(space: String?, uri: String?) -> Bool { !(space ?? "").isEmpty || SpaceURI.isSpace(uri) }

    /// May this tracker's figures go into a post the app writes? Only a public
    /// one in your public repo: never one off your profile, and never one in a
    /// space.
    public static func shareableTracker(_ t: TrackerRef?) -> Bool {
        guard let t, !inSpace(space: t.space, uri: t.uri) else { return false }
        return Units.isString(t.value["visibility"], "public")
    }

    /// The people a post mentions: each once, with the handle a mention is
    /// drawn over. One without a handle is dropped.
    public static func cleanMentions(_ m: [ComposeMention?]) -> [Mention] {
        var seen: Set<CodeUnits> = []
        return m.compactMap { person in
            let handle = JSText.trim(RichText.withoutLeading("@", person?.handle ?? ""))
            guard let did = person?.did, !did.isEmpty, !handle.isEmpty, seen.insert(CodeUnits(did)).inserted else { return nil }
            return Mention(did: did, handle: handle)
        }
    }

    // MARK: Whole payloads

    /// The Bluesky invite to a challenge, the people picked mentioned.
    /// `challenge` is its record, `value` a bare value where there is none
    /// yet. Composed once for everyone, in the inviter's units ("the most
    /// mi"). nil for a challenge in a space.
    public static func challengeInvitePayload(challenge: ChallengeRef?, value: ChallengeValue? = nil, mentions: [ComposeMention?] = [],
                                              session: ShareSession? = nil, to: String? = nil, links: AppLinks,
                                              viewer: UnitsViewer) -> SharePayload? {
        if inSpace(space: challenge?.space, uri: challenge?.uri) { return nil }
        let v = challenge?.challenge ?? value ?? ChallengeValue(raw: [:])
        let name = Analytics.truthyString(v.raw["name"]), description = Analytics.truthyString(v.raw["description"])
        let og: [(String, String?)] = [("kind", OGKind.challenge.rawValue), ("title", name ?? "Challenge"),
                                       ("subtitle", description ?? Challenge.rankDescriptor(v, viewer: viewer)), ("handle", session?.handle)]
        let link = links.buildAppLink(ref: ref(of: session), path: or(to, challengeSharePath(uri: challenge?.uri)))
        let unit = Figures.figureUnit(FigureHolder(jsObject: v.raw["template"]?.objectValue ?? [:]), viewer: viewer)
        return SharePayload(kind: .challenge,
                            message: inviteText("challenge", name: name, unit: unit, goalType: v.raw["goal"]?.objectValue?["type"]?.stringValue),
                            mentions: cleanMentions(mentions), embed: inviteCard("challenge", link: link, name: name, description: description),
                            link: link, ogImageUrl: links.ogImageURL(og), subject: challenge.flatMap { $0.uri.isEmpty ? nil : $0.uri })
    }

    /// A board by its title and how many charts it holds
    /// (`ShareBoard.boardSharePayload` is the one with figures). It opens your
    /// profile: the board itself is yours alone.
    public static func reportSharePayload(title: String?, widgetCount: Int = 0, session: ShareSession? = nil, to: String? = nil,
                                          dashboard: DashboardRef? = nil, links: AppLinks) -> SharePayload? {
        if inSpace(space: dashboard?.space, uri: dashboard?.uri) { return nil }
        let name = or(title, "Untitled board"), charts = JSFormat.pluralize(widgetCount, "chart")
        let og: [(String, String?)] = [("kind", OGKind.log.rawValue), ("title", name), ("subtitle", charts), ("handle", session?.handle)]
        let link = links.buildAppLink(ref: ref(of: session), path: or(to, profileSharePath(session)))
        return SharePayload(kind: .log, message: widgetPostText(title: name, valueText: nil, sublabel: charts),
                            embed: widgetCardEmbed(link: link, title: name, valueText: charts), link: link,
                            ogImageUrl: links.ogImageURL(og), subject: dashboard.flatMap { $0.uri.isEmpty ? nil : $0.uri })
    }

    /// One chart's headline figure. nil without one, and when `tracker` (the
    /// chart's, when the caller has it) may not be shared. It opens the
    /// tracker's permalink, else your profile.
    public static func widgetSharePayload(heading: String?, headline: (value: String, unit: String?, sublabel: String?)?,
                                          session: ShareSession? = nil, to: String? = nil, tracker: TrackerRef? = nil,
                                          links: AppLinks) -> SharePayload? {
        guard let headline, tracker == nil || shareableTracker(tracker) else { return nil }
        let unit = or(headline.unit, "")
        let value = JSText.trim(headline.value + (unit.isEmpty ? "" : " \(unit)"))
        let og: [(String, String?)] = [("kind", OGKind.log.rawValue), ("title", heading), ("value", value),
                                       ("subtitle", headline.sublabel), ("handle", session?.handle)]
        let path = or(to, recordSharePath(tracker?.uri) ?? profileSharePath(session))
        let link = links.buildAppLink(ref: ref(of: session), path: path)
        return SharePayload(kind: .log, message: widgetPostText(title: heading, valueText: value, sublabel: headline.sublabel),
                            embed: widgetCardEmbed(link: link, title: heading, valueText: value), link: link,
                            ogImageUrl: links.ogImageURL(og), subject: tracker.flatMap { $0.uri.isEmpty ? nil : $0.uri })
    }

    // MARK: A check-in's summary

    /// `s` on one line, cut to `n` code points with an ellipsis.
    static func clip(_ s: String, _ n: Int) -> String {
        let text = JSText.trim(JSText.collapseWS(s))
        return text.unicodeScalars.count > n ? "\(JSText.trimEnd(JSText.scalarPrefix(text, n - 1)))…" : text
    }

    private static func name(of t: TrackerRef?) -> String {
        or(JSText.trim(Analytics.truthyString(t?.value["name"]) ?? ""), "A tracker")
    }

    /// Distinct strings in the order they came, as a JS `Set` compares them.
    private static func unique(_ list: [String]) -> [String] {
        var seen: Set<CodeUnits> = []
        return list.filter { seen.insert(CodeUnits($0)).inserted }
    }

    /// A form's answer as one line of the summary's post: its rows by its
    /// naming column ("Squat, Bench press", each name once, "Row 2" for one
    /// with none), read from each row's PUBLIC value. When that column isn't
    /// public the line is how many rows there were ("3 rows"). A workout says
    /// how far, in its sport's words ("Ran 10.2 km in 52:10"). '' with no rows.
    public static func datasetShareLine(_ tracker: TrackerRef?, rows: [EntryRef], locale: Locale, viewer: UnitsViewer) -> String {
        guard !rows.isEmpty else { return "" }
        if Workout.isWorkout(tracker) { return workoutShareLine(tracker, rows, locale: locale, viewer: viewer) }
        let columns = (tracker?.value["fields"]?.arrayValue ?? []).compactMap { $0.objectValue.map(FieldDef.init(raw:)) }
        let namer = DatasetSchema.namingField(columns)
        if inSpace(space: tracker?.space, uri: tracker?.uri) || namer.map({ !FieldPrivacy.fieldOnBroadcast(tracker, .column($0)) }) ?? false {
            return JSFormat.pluralize(rows.count, "row")
        }
        let key = namer?.raw["key"]
        let names = FieldPrivacy.broadcastRows(tracker, rows).enumerated().map { i, row in
            let value = row.value["fields"]?.arrayValue?.first { $0.objectValue?["key"] == key }?.objectValue
            let text = Analytics.truthyString(value?["text"]) ?? Analytics.truthyString(value?["choice"]) ?? ""
            return or(JSText.trim(text), "Row \(i + 1)")
        }
        return unique(names).joined(separator: ", ")
    }

    /// One row "Ran 10.2 km in 52:10", several "Ran 15.2 km across 2 runs", in
    /// the composer's units, both figures from the rows' public values alone.
    /// A distance off your profile, private or in a space, or no row saying
    /// how far, posts the count ("2 runs").
    private static func workoutShareLine(_ tracker: TrackerRef?, _ rows: [EntryRef], locale: Locale, viewer: UnitsViewer) -> String {
        let sport = Workout.sportEntry(of: tracker)
        let count = Workout.countWords(Double(rows.count), sport, locale: locale)
        guard !inSpace(space: tracker?.space, uri: tracker?.uri),
              let column = tracker?.value["fields"]?.arrayValue?.first(where: { Units.isString($0.objectValue?["key"], "distance") })?.objectValue,
              FieldPrivacy.fieldOnBroadcast(tracker, .column(FieldDef(raw: column))) else { return count }
        let far = FieldPrivacy.broadcastRows(tracker, rows).compactMap { Workout.rowReading(tracker, $0, viewer: viewer) }
            .filter { ($0.distance ?? 0) > 0 && !$0.distanceText.isEmpty }
        guard let first = far.first else { return count }
        if rows.count == 1 {
            guard let past = sport.past, !past.isEmpty else { return first.text }
            return "\(past) \(first.distanceText)\(first.movingText.isEmpty ? "" : " in \(first.movingText)")"
        }
        let total = far.reduce(0.0) { $0 + ($1.distance ?? 0) }
        guard let text = Figures.measuredFigure(tracker.map(FigureHolder.init), total, FigureOpts(field: .column("distance")), viewer: viewer),
              !text.isEmpty else { return count }
        return "\(sport.past.map { "\($0) " } ?? "")\(text) across \(count)"
    }

    /// May this answer go into the summary's post? Its tracker is shareable,
    /// it says something, and no entry it wrote was moved off your profile on
    /// its own.
    public static func shareableAnswer(_ a: SummaryAnswer?) -> Bool {
        guard let a, shareableTracker(a.tracker), !JSText.trim(a.text).isEmpty else { return false }
        return !a.entries.contains { Units.isString($0.value["visibility"], "unlisted") }
    }

    /// A post of lines that fits 300 code points: the head, as many lines as
    /// fit with the rest counted ("And 2 more."), then the tail, which always
    /// stays. One line left may still be too long; the composer refuses that.
    public static func fitPostLines(head: String = "", lines: [String], tail: String = "") -> String {
        // The length of n lines, counted once rather than composed each time.
        var lengths = [0]
        for line in lines { lengths.append(lengths[lengths.count - 1] + (line.isEmpty ? 0 : line.unicodeScalars.count + 1)) }
        let ends = [head, tail].reduce(0) { $0 + ($1.isEmpty ? 0 : $1.unicodeScalars.count + 1) }
        func more(_ n: Int) -> String { n < lines.count ? "And \(lines.count - n) more." : "" }
        func fits(_ n: Int) -> Bool {
            let rest = more(n).count
            return lengths[n] + ends + (rest == 0 ? 0 : rest + 1) - 1 <= RichText.postMaxGraphemes
        }
        var n = lines.count
        while n > 1, !fits(n) { n -= 1 }
        return ([head] + lines.prefix(n) + [more(n), tail]).filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// A check-in's summary: its name, a line for each answer from a PUBLIC
    /// tracker ("Run: 5.9 km"), then the streak when the caller passes it
    /// (only when you show it on your profile, D-10). The rest are named in
    /// `omitted`; with none left the post is the check-in alone and
    /// `omittedAll` says so. nil when nothing was answered.
    ///
    /// The picture carries a route only when exactly one answer
    /// shown has a public one.
    public static func checkinSummaryPayload(name: String = "Check-in", dateLabel: String = "", answers: [SummaryAnswer],
                                             streak: String = "", session: ShareSession? = nil, to: String? = nil,
                                             links: AppLinks) -> SharePayload? {
        let given = answers.filter { $0.tracker != nil && !JSText.trim($0.text).isEmpty }
        guard !given.isEmpty else { return nil }
        var shown: [SummaryAnswer] = [], left: [String] = []
        for a in given { if shareableAnswer(a) { shown.append(a) } else { left.append(self.name(of: a.tracker)) } }
        let title = or(JSText.trim(name), "Check-in")
        let message = fitPostLines(head: dateLabel.isEmpty ? "\(title) done." : "\(title), \(dateLabel).",
                                   lines: shown.map { "\(clip(self.name(of: $0.tracker), 40)): \(clip($0.text, summaryAnswerMax))" },
                                   tail: streak.isEmpty ? "" : "Check-in streak: \(clip(streak, 20)).")
        let names = shown.map { self.name(of: $0.tracker) }
        let og: [(String, String?)] = [("kind", OGKind.log.rawValue), ("title", title),
                                       ("subtitle", names.isEmpty ? nil : clip(names.joined(separator: " · "), 120)),
                                       ("handle", session?.handle)] + summaryRoute(shown)
        let link = links.buildAppLink(ref: ref(of: session), path: or(to, profileSharePath(session)))
        let description = names.isEmpty ? tagline : "\(clip(names.joined(separator: ", "), 200)). \(tagline)"
        let omitted = unique(left)
        return SharePayload(kind: .log, message: message,
                            embed: RichText.externalEmbed(uri: link, title: "\(title) · \(appName)", description: description),
                            link: link, ogImageUrl: links.ogImageURL(og), omitted: omitted.isEmpty ? nil : omitted,
                            omittedAll: shown.isEmpty ? true : nil)
    }

    /// The card's route and its tracker's colour, both or neither: only when
    /// exactly one answer shown carries a route and its tracker's routes are
    /// still public in effect.
    private static func summaryRoute(_ shown: [SummaryAnswer]) -> [(String, String?)] {
        let routed = shown.filter { !($0.route ?? "").isEmpty && FieldPrivacy.routeVisibility($0.tracker) == .public }
        guard routed.count == 1, let route = AppLinks.ogRouteParam(routed[0].route), !route.isEmpty else { return [] }
        return [("route", route), ("color", TrackerLabels.colorIdOf(routed[0].tracker).rawValue)]
    }

    // MARK: The plain invite

    /// "Come and track with me": the invite's words and a link carrying your
    /// handle, else your DID. nil without a session: there is nothing to carry.
    public static func referralInvitePayload(session: ShareSession?, to: String = "/", links: AppLinks) -> SharePayload? {
        guard let ref = ref(of: session), !ref.isEmpty else { return nil }
        let handle = handle(of: session)
        let og: [(String, String?)] = [("kind", OGKind.referral.rawValue),
                                       ("title", "Join \(or(handle, "").isEmpty ? "me" : "@\(handle ?? "")") on \(appName)"),
                                       ("subtitle", tagline), ("handle", handle)]
        let link = links.buildAppLink(ref: ref, path: to)
        return SharePayload(kind: .invite, message: referralInviteText(), embed: inviteCardEmbed(link: link, handle: handle), link: link,
                            ogImageUrl: links.ogImageURL(og))
    }
}
