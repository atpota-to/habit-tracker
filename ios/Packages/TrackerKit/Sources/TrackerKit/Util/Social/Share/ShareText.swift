// utils/shareText.js (06 §2.16, §3.10): the words and payloads of a post to
// Bluesky that the app writes for you. An accountability post (an
// auto-share and its preview), a challenge's invite, a board's or a chart's
// figure, a check-in's summary and the plain invite to the app.
//
// Pure: strings, a link card and the `openBskyCompose` payload. The composer
// opens with the message as an editable draft; the mentions and the card
// are attached when it posts (03's `PostService`), so the facets' byte
// offsets never drift.
//
// The privacy gates live here (06 fact 14): `shareableTracker` (public and
// in no space), and every builder that is handed something in a space
// answers nil. The app's name and its tagline are read from `AppInfo`,
// never copied (fact 13), so naming the app (D-14) changes every post at
// once.
//
// `ShareKind` and `SharePayload` were declared here first (unit 3j), for
// the composer's hand-off (`ComposeRequests.open(_:)`, 02 §1.17, 00
// §3.16); unit 2o added the rest.

/// What a post is about: one tracker's log, a challenge, or an invite to
/// the app.
public enum ShareKind: String, Sendable, Codable {
    case log, challenge, invite
}

/// The `openBskyCompose` payload (data-map §2.19): what the composer opens
/// with.
///
/// `link` is the app's own address for the post's card, `ogImageUrl` the
/// card's picture. `trackerUri` names the tracker a log post is about, and
/// `firstRun` marks a tracker's first auto-share, which opens as a preview
/// (trackerStore.js#maybeAutoShare; the composer reads it only with a
/// `trackerUri`, app/Composer.jsx). `omitted` and `omittedAll` say which of
/// a check-in summary's answers were left out of the post (a space's, an
/// unlisted tracker's).
public struct SharePayload: Sendable, Hashable {
    public var kind: ShareKind
    public var message: String
    public var mentions: [Mention]?
    public var embed: ExternalEmbed?
    public var link: String
    public var ogImageUrl: String
    public var subject: String?
    public var trackerUri: String?
    public var firstRun: Bool?
    public var visibility: String?
    public var omitted: [String]?
    public var omittedAll: Bool?

    public init(kind: ShareKind, message: String, mentions: [Mention]? = nil, embed: ExternalEmbed? = nil, link: String,
                ogImageUrl: String, subject: String? = nil, trackerUri: String? = nil, firstRun: Bool? = nil,
                visibility: String? = nil, omitted: [String]? = nil, omittedAll: Bool? = nil) {
        self.kind = kind
        self.message = message
        self.mentions = mentions
        self.embed = embed
        self.link = link
        self.ogImageUrl = ogImageUrl
        self.subject = subject
        self.trackerUri = trackerUri
        self.firstRun = firstRun
        self.visibility = visibility
        self.omitted = omitted
        self.omittedAll = omittedAll
    }
}

/// Who shares: the account a shared link refers people to (`?ref=`, the
/// handle, else the DID) and the handle a card names. `handle` may carry
/// its leading "@"; a link's `ref` never does.
public struct ShareSession: Sendable, Hashable {
    public var did: String?
    public var handle: String?

    public init(did: String? = nil, handle: String? = nil) {
        self.did = did
        self.handle = handle
    }
}

/// What an accountability post marks: a routine log, a goal reached, a new
/// personal record, or a streak milestone. The raw value is the OG card's
/// `kind`.
public enum ShareEvent: String, Sendable, CaseIterable {
    case log, goal, record, streak
}

/// An auto-share's figure (shareLog.js#logShareFigure): the formatted value
/// (`"14.1 of 20 km"`), the window a total covers (`"this week"`), whether it
/// is a running total with no window (`"Run so far: …"`), and a streak in
/// days. The defaults are the JS's: no figure at all.
public struct ShareFigure: Sendable, Hashable {
    public var valueText = ""
    public var period = ""
    public var total = false
    public var streak = 0

    public init(valueText: String = "", period: String = "", total: Bool = false, streak: Int = 0) {
        self.valueText = valueText
        self.period = period
        self.total = total
        self.streak = streak
    }
}

/// One answer of a check-in, for its summary's post: the tracker asked
/// about, the reading as the summary shows it (`"5.9 km"`), and the entries
/// it wrote (an entry moved off your profile keeps the answer out).
public struct SummaryAnswer: Sendable, Hashable {
    public var tracker: TrackerRef?
    public var text: String
    public var entries: [EntryRef] = []

    public init(tracker: TrackerRef?, text: String, entries: [EntryRef] = []) {
        self.tracker = tracker
        self.text = text
        self.entries = entries
    }
}

/// shareText.js: the default copy of every post the app composes, and the
/// payloads that carry it to the composer.
///
/// Voice: plain and factual, a person noting their progress. A builder
/// answers nil when there is nothing it may share.
public enum ShareText {
    /// `APP_NAME` (constants/app.js, `[App name]` until D-14): read, never
    /// copied.
    public static var appName: String { AppInfo.name }
    /// `APP_TAGLINE`: "Check in once or twice a day. Track anything."
    public static var tagline: String { AppInfo.tagline }
    /// The sentence a card without a figure ends with (inline in the JS).
    static let tail = "Your records stay in your own account, not in the app."

    /// Where a shared link lands when it names nothing of its own: Groups
    /// and challenges. (Never the Board: it is yours alone, so a stranger
    /// would get the sign-in page.)
    public static let groupsPath = "/friends/groups"
    public static let boardPath = "/trackers/board"
    /// `SUMMARY_ANSWER_MAX`: one answer's reading in a summary, in code
    /// points.
    public static let summaryAnswerMax = 60

    // MARK: - An accountability post

    /// logPostText: an accountability post's body.
    ///
    /// `event` picks the framing; with `.log` the tracker's `kind` (its
    /// substrate) does. `valueText` is the formatted figure, `period` the
    /// window a total covers ("Run this week: 14.1 of 20 km"), `total` a
    /// running total with no window ("Run so far: …"). `includeStreak:
    /// false` is the settings' "Include the figure" off: no value, no streak,
    /// no count. `custom` (the tracker's own line), trimmed, heads the post.
    /// A list note is collapsed, trimmed and cut at 140 UTF-16 units with no
    /// ellipsis (06 §2.0.1: a cut inside a surrogate pair drops the half).
    public static func logPostText(trackerName: String?, kind: String?, valueText: String?, streak: Int?, note: String?, custom: String?,
                                   includeStreak: Bool = true, event: ShareEvent = .log, period: String = "", total: Bool = false) -> String {
        var lines: [String] = []
        if let custom = truthy(custom).map(JSText.trim), !custom.isEmpty { lines.append(custom) }
        let name = truthy(trackerName) ?? "my tracker"
        let figure = includeStreak
        let val = figure ? (valueText ?? "") : ""
        let when = !val.isEmpty && !period.isEmpty ? " \(period)" : ""
        let streak = streak ?? 0
        switch event {
        case .goal:
            lines.append("Hit my goal on \(name)\(when)\(val.isEmpty ? "" : ": \(val)").")
        case .record:
            lines.append("New best on \(name)\(val.isEmpty ? "" : ": \(val)").")
        case .streak:
            lines.append(figure && streak != 0 ? "\(streak)-day streak on \(name)." : "Kept my streak going on \(name).")
        case .log:
            if kind == "time" {
                var head = val.isEmpty ? "Logged time on \(name) today" : "\(val) of \(name) today"
                if figure && streak >= 2 { head += " · \(streak)-day streak" }
                lines.append(head)
            } else if kind == "list" {
                let snippet = truthy(note).map { ": “\(JSText.utf16Prefix(JSText.trim(JSText.collapseWS($0)), 140))”" } ?? ""
                lines.append("New entry in \(name)\(snippet)")
            } else if kind == "project" {
                lines.append("Milestone done on \(name)\(val.isEmpty ? "" : " (\(val))").")
            } else {
                var head = val.isEmpty ? "Logged \(name)"
                    : !when.isEmpty ? "\(name)\(when): \(val)"
                    : total ? "\(name) so far: \(val)" : "Logged \(name): \(val)"
                if figure && streak >= 2 { head += " · \(streak)-day streak" }
                lines.append(head)
            }
        }
        return lines.joined(separator: "\n")
    }

    /// logCardEmbed: the link card of an accountability post, or nil without
    /// a link. `period` follows the figure ("14.1 of 20 km this week");
    /// `nameOnly` (the figure turned off) keeps every figure off the card.
    /// `image` is a thumb already uploaded.
    public static func logCardEmbed(link: String, trackerName: String?, event: ShareEvent = .log, valueText: String?, streak: Int?,
                                    image: BlobRef? = nil, period: String = "", nameOnly: Bool = false) -> ExternalEmbed? {
        let name = truthy(trackerName) ?? "My tracker"
        let val = nameOnly ? "" : (valueText ?? "")
        let streak = streak ?? 0
        let title = switch event {
        case .log: "\(name) · \(appName)"
        case .goal: "Goal reached: \(name)"
        case .record: "Personal record: \(name)"
        case .streak: nameOnly || streak == 0 ? "Streak: \(name)" : "\(streak)-day streak: \(name)"
        }
        let description = val.isEmpty ? "\(tagline) \(tail)" : "\(val)\(period.isEmpty ? "" : " \(period)") · \(tagline)"
        return RichText.externalEmbed(uri: link, title: title, description: description, image: image)
    }

    /// accountabilityPost: a tracker's auto-share (and its preview), whole.
    ///
    /// The figure comes from `ShareLog.logShareFigure`. `share` is the
    /// tracker's share config, or a draft of it: its `message` heads the
    /// post, and `includeStreak: false` leaves every figure out of the text,
    /// the card and the OG image alike. The link goes through `/s` with
    /// `ref` (written last, without its "@") and lands on `to`.
    ///
    /// The OG title is the trimmed name, else `My tracker`; the message and
    /// the card take the name as it is, so a name of spaces prints as spaces
    /// there, as on the web.
    public static func accountabilityPost(name: String?, substrate: String?, event: ShareEvent = .log, figure: ShareFigure = .init(),
                                          note: String? = nil, share: ShareConfig? = nil, handle: String? = nil, ref: String? = nil,
                                          to: String = "/", links: AppLinks) -> (message: String, embed: ExternalEmbed?, link: String, ogImageUrl: String) {
        // `share?.includeStreak === false`: only a stored `false`.
        let nameOnly = share?.raw["includeStreak"] == .bool(false)
        let title = truthy(JSText.trim(name ?? "")) ?? "My tracker"
        var og: [(String, String?)] = [("kind", event.rawValue), ("title", title), ("handle", truthy(handle)),
                                       ("subtitle", "Public accountability on the AT Protocol")]
        if !nameOnly {
            if event == .streak, figure.streak != 0 {
                og.append(("value", String(figure.streak)))
                og.append(("unit", "days"))
            } else if !figure.valueText.isEmpty {
                og.append(("value", figure.period.isEmpty ? figure.valueText : "\(figure.valueText) \(figure.period)"))
            }
        }
        let link = links.shareURL(og + [("to", to)], ref: ref)
        let message = logPostText(trackerName: name, kind: substrate, valueText: figure.valueText, streak: figure.streak, note: note,
                                  custom: share.flatMap { jsTruthyText($0.raw["message"]) }, includeStreak: !nameOnly, event: event,
                                  period: figure.period, total: figure.total)
        let embed = logCardEmbed(link: link, trackerName: name, event: event, valueText: figure.valueText, streak: figure.streak,
                                 period: figure.period, nameOnly: nameOnly)
        return (message, embed, link, links.ogImageURL(og))
    }

    // MARK: - Invites and charts

    /// challengeInviteText: the legacy screens' invite to a challenge, which
    /// they called a league. Kept as the web keeps it; the payload below
    /// says challenge.
    public static func challengeInviteText(challengeName: String?, unit: String?, goalType: String?) -> String {
        inviteMessage(noun: "league", name: truthy(challengeName), unit: truthy(unit), goalType: goalType)
    }

    /// challengeCardEmbed: the legacy screens' card for a challenge
    /// ("League").
    public static func challengeCardEmbed(link: String, challengeName: String?, description: String?) -> ExternalEmbed? {
        RichText.externalEmbed(uri: link, title: "\(truthy(challengeName) ?? "League") · \(appName)",
                               description: truthy(description) ?? "Join this league and track together on the AT Protocol.")
    }

    /// referralInviteText: the body of the plain invite to the app.
    public static func referralInviteText() -> String {
        "I’m tracking my habits and goals on \(appName), an open app on the AT Protocol where your data stays yours."
    }

    /// inviteCardEmbed: the invite's card, `Join @handle on …` (one leading
    /// "@" of the handle dropped), or `Join on …` without a handle.
    public static func inviteCardEmbed(link: String, handle: String?) -> ExternalEmbed? {
        let who = truthy(handle).map { "@" + RichText.withoutLeading(UInt8(ascii: "@"), $0) } ?? ""
        return RichText.externalEmbed(uri: link, title: JSText.trim(JSText.collapseWS("Join \(who) on \(appName)")),
                                      description: "\(tagline) \(tail)")
    }

    /// widgetPostText: a chart's or a board's line, `Run: 22.6 km (this
    /// week)`; `My progress` without a title.
    public static func widgetPostText(title: String? = nil, valueText: String? = nil, sublabel: String? = nil) -> String {
        "\(truthy(title) ?? "My progress")\(truthy(valueText).map { ": \($0)" } ?? "")\(truthy(sublabel).map { " (\($0))" } ?? "")"
    }

    /// widgetCardEmbed: a chart's or a board's card.
    public static func widgetCardEmbed(link: String, title: String?, valueText: String?, image: BlobRef? = nil) -> ExternalEmbed? {
        RichText.externalEmbed(uri: link, title: "\(truthy(title) ?? "My progress") · \(appName)",
                               description: truthy(valueText).map { "\($0) · \(tagline)" } ?? tagline, image: image)
    }

    // MARK: - Where a shared link lands

    /// recordSharePath: a public record's permalink, `/profile/:did/:nsid/:rkey`,
    /// or nil for anything that is not `at://` and three parts (a URI in a
    /// space has more, so it is nil).
    public static func recordSharePath(_ uri: String?) -> String? {
        guard let (did, nsid, rkey) = atURIParts(uri ?? "", lastStopsAtQuery: false) else { return nil }
        return "/profile/\(did)/\(nsid)/\(rkey)"
    }

    /// challengeSharePath: the challenge's own permalink, else Groups.
    public static func challengeSharePath(uri: String?) -> String {
        recordSharePath(uri) ?? groupsPath
    }

    /// profileSharePath: your public profile, `/profile/<handle>` (without
    /// its "@"), else `/profile/<did>`, else Home.
    public static func profileSharePath(_ s: ShareSession?) -> String {
        guard let who = handleOf(s) ?? truthy(s?.did) else { return "/" }
        return "/profile/\(who)"
    }

    /// The code a shared link refers people with: the handle as given (the
    /// link drops its "@"), else the DID.
    static func refOf(_ s: ShareSession?) -> String? {
        truthy(s?.handle) ?? truthy(s?.did)
    }

    /// The handle without one leading "@", nil when that leaves nothing.
    static func handleOf(_ s: ShareSession?) -> String? {
        truthy(truthy(s?.handle).map { RichText.withoutLeading(UInt8(ascii: "@"), $0) })
    }

    // MARK: - The gates (06 fact 14)

    /// inSpace: is this in a private space, by its `space` or by a
    /// space-form URI?
    public static func inSpace(space: String?, uri: String?) -> Bool {
        truthy(space) != nil || SpaceURI.isSpace(uri)
    }

    /// inSpace of a record.
    public static func inSpace(_ record: RepoRecord?) -> Bool {
        inSpace(space: record?.space, uri: record?.uri)
    }

    /// shareableTracker: may this tracker's figures go into a post the app
    /// writes for you? Only a public tracker in your public repo: never one
    /// off your profile, never one in a space (a public post would name
    /// what the space keeps off the network), and not one whose visibility
    /// is missing.
    public static func shareableTracker(_ t: TrackerRef?) -> Bool {
        guard let t, !inSpace(t) else { return false }
        return t.value["visibility"] == .string("public")
    }

    // MARK: - Whole payloads

    /// cleanMentions: the people a post mentions, as the post needs them:
    /// one per DID (the first), the handle without one leading "@" and then
    /// trimmed. A row with no DID or no handle is dropped, since a mention's
    /// facet is drawn over "@handle".
    public static func cleanMentions(_ mentions: [ComposeMention?]) -> [Mention] {
        var seen = JSStringMap<Bool>()
        var out: [Mention] = []
        for case let m? in mentions {
            let handle = JSText.trim(RichText.withoutLeading(UInt8(ascii: "@"), m.handle ?? ""))
            guard let did = truthy(m.did), !handle.isEmpty, seen[did] == nil else { continue }
            seen.set(did, true)
            out.append(Mention(did: did, handle: handle))
        }
        return out
    }

    /// challengeInvitePayload: the invite to a challenge, its invitees
    /// mentioned, its card and its OG image. Nil for a challenge in a space:
    /// a public post would name a door nobody outside the space can open.
    ///
    /// `challenge` is the record. The JS also takes a challenge's bare value;
    /// pass that as `value` with `challenge` nil. A bare value is read as the
    /// JS reads the object it is handed (its own `space` and `uri` keys).
    ///
    /// `name`, `description` and `template.unit` are tested as the JS tests
    /// the raw value, once: a truthy one that prints as `""` (a list) is
    /// written as it prints (`“”`, `the most .`). Narrower than the JS, on
    /// purpose: such a `title` or `subtitle` writes no pair into the links,
    /// where og.js writes an empty one (`AppLinks` drops `""` as it drops
    /// nil); api/og.js and api/share.js read an empty one as none.
    public static func challengeInvitePayload(challenge: ChallengeRef?, value: ChallengeValue? = nil, mentions: [ComposeMention?] = [],
                                              session: ShareSession? = nil, to: String? = nil, links: AppLinks) -> SharePayload? {
        let v: JSONObject
        let uri: String?
        if let challenge {
            guard !inSpace(challenge) else { return nil }
            v = challenge.value
            uri = truthy(challenge.uri)
        } else {
            v = value?.raw ?? [:]
            guard !jsTruthy(v["space"]), !SpaceURI.isSpace(v["uri"]?.stringValue) else { return nil }
            uri = jsTruthyText(v["uri"])
        }
        let name = jsTruthyText(v["name"])
        let description = jsTruthyText(v["description"])
        let og: [(String, String?)] = [("kind", "challenge"), ("title", name ?? "Challenge"),
                                       ("subtitle", description ?? Challenge.rankDescriptor(ChallengeValue(raw: v))), ("handle", session?.handle)]
        let link = links.shareURL(og + [("to", truthy(to) ?? challengeSharePath(uri: uri))], ref: refOf(session))
        // `v.goal?.type` and `v.template?.unit`, as the JS reads them.
        let goalType = v["goal"]?.objectValue?["type"]?.stringValue
        let unit = jsTruthyText(v["template"]?.objectValue?["unit"])
        return SharePayload(
            kind: .challenge,
            message: inviteMessage(noun: "challenge", name: name, unit: unit, goalType: goalType),
            mentions: cleanMentions(mentions),
            embed: RichText.externalEmbed(uri: link, title: "\(name ?? "Challenge") · \(appName)",
                                          description: description ?? "Join this challenge and track together on the AT Protocol."),
            link: link, ogImageUrl: links.ogImageURL(og), subject: uri)
    }

    /// reportSharePayload: a whole board, by its title and how many charts it
    /// holds (the legacy report share; `ShareBoard` posts the public charts'
    /// figures). The link lands on your profile, since the board is yours
    /// alone; `to` overrides. Nil for a board in a space.
    public static func reportSharePayload(title: String?, widgetCount: Int = 0, session: ShareSession? = nil, to: String? = nil,
                                          dashboard: DashboardRef? = nil, links: AppLinks) -> SharePayload? {
        if let dashboard, inSpace(dashboard) { return nil }
        let name = truthy(title) ?? "Untitled board"
        let sub = JSFormat.pluralize(widgetCount, "chart")
        let og: [(String, String?)] = [("kind", "log"), ("title", name), ("subtitle", sub), ("handle", session?.handle)]
        let link = links.shareURL(og + [("to", truthy(to) ?? profileSharePath(session))], ref: refOf(session))
        return SharePayload(kind: .log, message: widgetPostText(title: name, sublabel: sub),
                            embed: widgetCardEmbed(link: link, title: name, valueText: sub), link: link,
                            ogImageUrl: links.ogImageURL(og), subject: truthy(dashboard?.uri))
    }

    /// widgetSharePayload: one chart's headline figure. Nil without a
    /// headline, and nil when `tracker` (the chart's, when the caller has it)
    /// may not be shared. The link lands on the tracker's public permalink,
    /// else your profile; `to` overrides.
    public static func widgetSharePayload(heading: String?, headline: (value: String, unit: String?, sublabel: String?)?,
                                          session: ShareSession? = nil, to: String? = nil, tracker: TrackerRef? = nil,
                                          links: AppLinks) -> SharePayload? {
        guard let headline else { return nil }
        if let tracker, !shareableTracker(tracker) { return nil }
        let valueText = JSText.trim("\(headline.value)\(truthy(headline.unit).map { " \($0)" } ?? "")")
        let og: [(String, String?)] = [("kind", "log"), ("title", heading), ("value", valueText), ("subtitle", truthy(headline.sublabel)),
                                       ("handle", session?.handle)]
        let to = truthy(to) ?? recordSharePath(tracker?.uri) ?? profileSharePath(session)
        let link = links.shareURL(og + [("to", to)], ref: refOf(session))
        return SharePayload(kind: .log, message: widgetPostText(title: heading, valueText: valueText, sublabel: headline.sublabel),
                            embed: widgetCardEmbed(link: link, title: heading, valueText: valueText), link: link,
                            ogImageUrl: links.ogImageURL(og), subject: truthy(tracker?.uri))
    }

    // MARK: - A check-in's summary

    /// shareableAnswer: may this answer go into the summary's post? Its
    /// tracker is shareable, its reading is not blank, and no entry it wrote
    /// was moved off your profile on its own.
    public static func shareableAnswer(_ a: SummaryAnswer?) -> Bool {
        guard let a, shareableTracker(a.tracker), !JSText.trim(a.text).isEmpty else { return false }
        return !a.entries.contains { $0.value["visibility"] == .string("unlisted") }
    }

    /// fitPostLines: a post that fits 300 code points, as the composer
    /// counts: the head, as many `lines` as fit with the rest counted ("And 2
    /// more."), then the tail, which always stays. Empty parts are left out.
    /// With one line left it can still be over; the composer then refuses it.
    public static func fitPostLines(head: String = "", lines: [String] = [], tail: String = "") -> String {
        func compose(_ n: Int) -> String {
            let rest = lines.count - n
            let parts = [head] + lines.prefix(n) + [rest > 0 ? "And \(rest) more." : "", tail]
            return parts.filter { !$0.isEmpty }.joined(separator: "\n")
        }
        var n = lines.count
        var message = compose(n)
        while n > 1, message.unicodeScalars.count > RichText.postMaxGraphemes {
            n -= 1
            message = compose(n)
        }
        return message
    }

    /// checkinSummaryPayload: the post for a check-in's summary. The
    /// check-in's name (and the day, `dateLabel`, for an earlier one), one
    /// line per answer from a public tracker ("Run: 5.9 km"), then the
    /// streak when the caller passes it (only when you show it, D-10).
    ///
    /// Answers from trackers off your profile or in a space never go in and
    /// are named in `omitted`; when none may go in, the post is the check-in
    /// alone and `omittedAll` is true. Nil when nothing was answered. The
    /// link lands on your public profile.
    public static func checkinSummaryPayload(name: String = "Check-in", dateLabel: String = "", answers: [SummaryAnswer],
                                             streak: String = "", session: ShareSession? = nil, to: String? = nil,
                                             links: AppLinks) -> SharePayload? {
        let given = answers.filter { $0.tracker != nil && !JSText.trim($0.text).isEmpty }
        guard !given.isEmpty else { return nil }
        let shown = given.filter { shareableAnswer($0) }
        var left = JSStringMap<Bool>()
        for a in given where !shareableAnswer(a) { left.set(nameOfTracker(a.tracker), true) }
        let title = truthy(JSText.trim(name)) ?? "Check-in"
        let head = dateLabel.isEmpty ? "\(title) done." : "\(title), \(dateLabel)."
        let lines = shown.map { "\(clip(nameOfTracker($0.tracker), 40)): \(clip($0.text, summaryAnswerMax))" }
        let tail = streak.isEmpty ? "" : "Check-in streak: \(clip(streak, 20))."
        let message = fitPostLines(head: head, lines: lines, tail: tail)

        let names = shown.map { nameOfTracker($0.tracker) }
        let og: [(String, String?)] = [("kind", "log"), ("title", title),
                                       ("subtitle", names.isEmpty ? nil : clip(names.joined(separator: " · "), 120)), ("handle", session?.handle)]
        let link = links.shareURL(og + [("to", truthy(to) ?? profileSharePath(session))], ref: refOf(session))
        let description = names.isEmpty ? tagline : "\(clip(names.joined(separator: ", "), 200)). \(tagline)"
        return SharePayload(kind: .log, message: message,
                            embed: RichText.externalEmbed(uri: link, title: "\(title) · \(appName)", description: description),
                            link: link, ogImageUrl: links.ogImageURL(og),
                            omitted: left.keys.isEmpty ? nil : left.keys, omittedAll: shown.isEmpty ? true : nil)
    }

    // MARK: - The plain invite to the app

    /// referralInvitePayload: "come and track with me": the invite, its card
    /// and a link carrying your referral code through `/s`, landing on
    /// `to` (Home). Nil without a session: there is no code to carry.
    public static func referralInvitePayload(session: ShareSession?, to: String = "/", links: AppLinks) -> SharePayload? {
        guard let ref = refOf(session) else { return nil }
        let handle = handleOf(session)
        let og: [(String, String?)] = [("kind", "referral"), ("title", "Join \(handle.map { "@\($0)" } ?? "me") on \(appName)"),
                                       ("subtitle", tagline), ("handle", handle)]
        let link = links.shareURL(og + [("to", to)], ref: ref)
        return SharePayload(kind: .invite, message: referralInviteText(), embed: inviteCardEmbed(link: link, handle: handle),
                            link: link, ogImageUrl: links.ogImageURL(og))
    }

    // MARK: - Helpers (shareBoard.js reads `clip` and the names too)

    /// `clip(s, n)`: whitespace collapsed and trimmed, then cut to `n` code
    /// points, ending in "…" (with what stood before it trimmed) when cut.
    static func clip(_ s: String?, _ n: Int) -> String {
        let text = JSText.trim(JSText.collapseWS(s ?? ""))
        guard text.unicodeScalars.count > n else { return text }
        return JSText.trimEnd(JSText.scalarPrefix(text, n > .min ? n - 1 : n)) + "…"
    }

    /// `nameOfTracker(t)`: the tracker's name, trimmed, else `A tracker`.
    static func nameOfTracker(_ t: TrackerRef?) -> String {
        truthy(JSText.trim(jsTruthyText(t?.value["name"]) ?? "")) ?? "A tracker"
    }

    /// JS truthiness of a string: nil for nil and for `""`.
    static func truthy(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        return s
    }

    /// The invite's body: shareText.js#challengeInviteMessage (`challenge`)
    /// and the legacy `challengeInviteText` (`league`). `name` and `unit`
    /// are nil exactly when the JS value is falsy; any text, `""` too, is
    /// written as it is.
    private static func inviteMessage(noun: String, name: String?, unit: String?, goalType: String?) -> String {
        let how = goalType == "streak" ? "the longest streak"
            : goalType == "limit" ? "staying under the cap"
            : unit.map { "the most \($0)" } ?? "the top spot"
        return "I started a \(noun) on \(appName): “\(name ?? "a \(noun)")”. Come compete for \(how)."
    }

    /// `/^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/` (with `[^/?#]+` for the last
    /// part when `lastStopsAtQuery`): the three parts of `at://a/b/c`, or nil.
    static func atURIParts(_ s: String, lastStopsAtQuery: Bool) -> (String, String, String)? {
        guard s.utf8.starts(with: "at://".utf8) else { return nil }
        let parts = s.unicodeScalars.dropFirst(5).split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty }) else { return nil }
        if lastStopsAtQuery, parts[2].contains(where: { $0 == "?" || $0 == "#" }) { return nil }
        let text = parts.map { String(String.UnicodeScalarView($0)) }
        return (text[0], text[1], text[2])
    }
}
