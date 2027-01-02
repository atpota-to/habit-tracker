// A challenge's three sheets: `src/screens/challenge/JoinSheet.jsx`,
// `InviteSheet.jsx`, `Challenge.jsx#EditSheet`
// (docs/ios/port/13-screens-social-you.md §7.9 to §7.11, §20.1; the consent
// card docs/ios/port/25-health-opt-in.md §3.5).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ChallengeSheetsTests {
    typealias B = GroupsBench

    // MARK: Joining

    static let run = SocialBench.T("number", "run", ["name": "Run", "inputMethod": "value", "unit": "km"])
    static let long = SocialBench.T("number", "long", ["name": "Long runs", "inputMethod": "value", "unit": "km"])
    static func option(_ t: TrackerRef) -> JoinOption { JoinOption(value: t.uri, tracker: t, title: "Run", description: "Public") }
    static let model = JoinModel(options: [option(run), option(long)], defaultValue: run.uri, copyTitle: "A new tracker", copyDescription: "Set up for it",
                                 checkin: JoinCheckin(id: "evening", name: "Evening"))
    static let alone = JoinModel(options: [], defaultValue: JoinModel.copyValue, copyTitle: "A new tracker", copyDescription: "Set up for it",
                                 checkin: JoinCheckin(id: "evening", name: "Evening"))

    @Test func joiningWithYours() {
        var s = JoinChallengeState(Self.model)
        #expect(s.choice == Self.run.uri && s.ask && !s.offersCheckin(Self.model, inSpace: false), "the check-in is the copy's question")
        s.choose(Self.long.uri)
        let first = s.join(Self.model, inSpace: false), second = s.join(Self.model, inSpace: false)
        #expect(first == .bind(tracker: Self.long.uri, copiesHealth: false) && second == nil && s.busy, "one press, one join")
        s.done()
        let gone = JoinModel(options: [Self.option(Self.run)], defaultValue: Self.run.uri, copyTitle: "", copyDescription: "")
        let missing = s.join(gone, inSpace: false)
        #expect(missing == nil && !s.busy, "a tracker deleted under the sheet joins nothing")
    }

    @Test func joiningWithACopy() {
        var s = JoinChallengeState(Self.alone)
        #expect(s.choice == JoinModel.copyValue && s.offersCheckin(Self.alone, inSpace: false) && !s.offersCheckin(Self.alone, inSpace: true))
        var asked = s, unasked = s
        unasked.ask(false)
        let yes = asked.join(Self.alone, inSpace: false), no = unasked.join(Self.alone, inSpace: false), group = s.join(Self.alone, inSpace: true)
        #expect(yes == .copy(checkin: "evening") && no == .copy(checkin: nil) && group == .copy(checkin: nil))
        let bare = JoinModel(options: [], defaultValue: JoinModel.copyValue, copyTitle: "", copyDescription: "")
        #expect(!JoinChallengeState(bare).offersCheckin(bare, inSpace: false))
    }

    /// Apple Health's part (25 §3.5): the box is off until ticked, and Join
    /// waits for it.
    @Test func joiningWithAppleHealth() {
        let box = CheckboxWords(label: "Copy it in", description: "From October 1.")
        let cards: JoinChallengeState.Cards = [Self.run.uri: HealthJoinConsent.Card(checkbox: box, blocker: "Tick the box to join with Run")]
        var s = JoinChallengeState(Self.model, cards: cards)
        #expect(s.choice == Self.run.uri && s.consents.isEmpty && s.blocker(cards) == "Tick the box to join with Run")
        let blocked = s.join(Self.model, inSpace: false, cards: cards)
        #expect(blocked == nil && !s.busy)
        s.consent(Self.run.uri, true)
        #expect(s.blocker(cards).isEmpty)
        s.consent(Self.run.uri, false)
        #expect(!s.blocker(cards).isEmpty)
        s.choose(Self.long.uri, cards: cards)
        #expect(s.blocker(cards).isEmpty, "only the chosen card's box is asked for")
        s.choose(Self.run.uri, cards: cards)
        s.consent(Self.run.uri, true)
        let joined = s.join(Self.model, inSpace: false, cards: cards)
        #expect(joined == .bind(tracker: Self.run.uri, copiesHealth: true))
    }

    /// One Apple Health rules out can't be picked, and never starts picked.
    @Test func ruledOutByAppleHealth() {
        let no = HealthJoinConsent.Card(disabledReason: "Join on the device that reads it.")
        var s = JoinChallengeState(Self.model, cards: [Self.run.uri: no])
        #expect(s.choice == Self.long.uri)
        s.choose(Self.run.uri, cards: [Self.run.uri: no])
        #expect(s.choice == Self.long.uri)
        #expect(JoinChallengeState(Self.model, cards: [Self.run.uri: no, Self.long.uri: no]).choice == JoinModel.copyValue)
        // Ruled out while the sheet is up: nothing is written.
        var open = JoinChallengeState(Self.model)
        let late = open.join(Self.model, inSpace: false, cards: [Self.run.uri: no])
        #expect(late == nil && !open.busy)
    }

    @Test func joinWords() {
        typealias J = JoinChallengeState
        #expect(J.title(B.autumn.challenge) == "Join Autumn kilometres" && J.title(ChallengeValue(raw: [:])) == "Join this challenge")
        #expect(J.joinedToast(B.autumn.challenge, with: Self.run) == "You joined Autumn kilometres. Run counts for it.")
        #expect(J.joinedToast(B.autumn.challenge, with: nil) == "You joined Autumn kilometres with a new tracker.")
        #expect(J.joinedToast(ChallengeValue(raw: [:]), with: SocialBench.T("number", "x", JSONObject())) == "You joined the challenge. Your tracker counts for it.")
        #expect(J.copyColor("moss", copy: Self.run) == "moss" && J.copyColor("", copy: Self.run) == nil && J.copyColor("grey", copy: Self.run) == nil)
        #expect(J.copyColor("moss", copy: SocialBench.with(Self.run, ["color": "slate"])) == nil, "its own stays")
    }

    // MARK: Inviting

    static let mira = PickedPerson(did: "did:plc:mira", handle: "mira.test", displayName: "Mira Okafor")
    static let sam = PickedPerson(did: "did:plc:sam", handle: "sam.test")
    static let inGroup = B.with(B.autumn, [:], uri: "\(B.GROUP)/\(B.ME)/\(B.NS).challenge/c1")

    @Test func inviting() {
        var s = InvitePeopleState(B.autumn, mine: true)
        let offline = s.send(online: false), nobody = s.send(online: true)
        #expect(offline == .toast("Sharing to Bluesky needs a connection.") && nobody == .search && !s.busy)
        s.pick([Self.mira, Self.sam])
        let post = s.send(online: true), again = s.send(online: true)
        let mentions = [Mention(did: "did:plc:mira", handle: "mira.test"), Mention(did: "did:plc:sam", handle: "sam.test")]
        #expect(post == .post(allowlist: nil, mentions: mentions) && again == .ignored, "open to everyone, so nobody is added to a list")
        s.done()
        #expect(!s.busy)
        #expect(s.title(B.autumn.challenge) == "Invite people to Autumn kilometres" && s.button == "Write the post" && s.busyLabel == "Opening the post")
        #expect(s.line == "Mention them in a post on Bluesky with a link to the challenge." && s.pickerLabel == "Who to invite")
        #expect(s.pickHint == "Pick someone to invite first." && s.privacy == "The post is public on Bluesky, like any post.")
    }

    /// Invite only: the owner's invite adds them to who it counts, first;
    /// anyone else's can't.
    @Test func inviteOnly() {
        let closed = B.with(B.autumn, ["allowlist": ["did:plc:mira", "did:plc:me"]])
        var owner = InvitePeopleState(closed, mine: true, people: [Self.mira, Self.sam])
        let added = owner.send(online: true)
        guard case .post(let list, _) = added else { Issue.record("\(added)"); return }
        #expect(list == ["did:plc:mira", "did:plc:me", "did:plc:sam"] && !owner.closed)
        var same = InvitePeopleState(closed, mine: true, people: [Self.mira])
        guard case .post(nil, _) = same.send(online: true) else { Issue.record("nothing to save"); return }
        var other = InvitePeopleState(closed, mine: false, people: [Self.sam])
        guard case .post(nil, _) = other.send(online: true) else { Issue.record("not theirs to add to"); return }
        #expect(other.closed && other.line == "Mention them in a post on Bluesky with a link to it. It counts only the people its maker invites, so they can’t count unless its maker adds them.")
    }

    @Test func addingToAGroup() {
        var s = InvitePeopleState(Self.inGroup, mine: true)
        #expect(s.inSpace && !s.closed && s.title(B.autumn.challenge) == "Add people to the circle" && s.button == "Add them" && s.busyLabel == "Adding")
        #expect(s.line == "They can see the circle’s challenges and join them." && s.pickerLabel == "Who to add" && s.pickHint == "Pick someone to add first.")
        #expect(s.privacy == NewGroupState.membersNote)
        let offline = s.send(online: false)
        #expect(offline == .toast("Adding people needs a connection."))
        s.pick([Self.mira, Self.sam])
        let add = s.send(online: true)
        #expect(add == .add(space: B.GROUP, ["did:plc:mira", "did:plc:sam"]))
        #expect(s.addedToast([]).isEmpty && s.addedToast(["did:plc:sam"]) == "@sam.test is in the circle now.", "the one who went in, whoever was picked first")
        #expect(s.addedToast(["did:plc:mira", "did:plc:sam"]) == "2 people are in the circle now.")
    }

    // MARK: The owner's edit

    static func edit(_ c: ChallengeRef, others: Int? = 0) -> (state: EditChallengeState, model: EditModel) {
        let model = ChallengeEdit.editModel(c, now: B.NOW, others: others, cal: B.cal, viewer: B.metric)
        return (EditChallengeState(c, model: model), model)
    }

    @Test func editing() {
        var (s, model) = Self.edit(B.november)
        #expect(s.draft == ChallengeEditDraft(name: "100 km in November", about: "Most km in October.", start: "2026-11-01", end: "2026-11-30", target: "100"))
        let untouched = s.save(B.november, model: model, viewer: B.metric, locale: B.gb)
        #expect(untouched == .save(ChallengeEditFields(name: "100 km in November")), "only the name goes, as it was")
        s.done()
        s.edit(.name, " ")
        let nameless = s.save(B.november, model: model, viewer: B.metric, locale: B.gb)
        #expect(nameless == .fix(.name) && s.error(.name) == "Give it a name." && s.error(.end) == nil && !s.busy)
        s.edit(.name, "120 km")
        #expect(s.error(.name) == "Give it a name.", "marked until the next Save")
        s.edit(.target, "0")
        let zero = s.save(B.november, model: model, viewer: B.metric, locale: B.gb)
        #expect(zero == .fix(.target) && s.error(.target) == "Give it a target above 0.")
        s.edit(.target, "120")
        s.edit(.about, "Canal loop counts.")
        s.edit(.start, "2026-11-02")
        s.edit(.end, "2026-12-02")
        guard case .save(let fields) = s.save(B.november, model: model, viewer: B.metric, locale: B.gb) else { Issue.record("not saved"); return }
        #expect(fields.name == "120 km" && fields.description == .set("Canal loop counts.") && fields.goal?.raw["targetValue"] == 1200)
        #expect(fields.startDate == Groups.dayIso("2026-11-02") && fields.endDate == Groups.dayIso("2026-12-02") && s.busy)
        let twice = s.save(B.november, model: model, viewer: B.metric, locale: B.gb)
        #expect(twice == .ignored)
        #expect(EditChallengeState.savedToast(fields) == "120 km is saved." && EditChallengeState.title(B.november.challenge) == "Edit 100 km in November")
        #expect(EditChallengeState.title(ChallengeValue(raw: [:])) == "Edit the challenge")
    }

    /// A race to the most has no target, and a bare record opens empty.
    @Test func editingABareOne() {
        #expect(Self.edit(B.autumn).state.draft.target?.isEmpty == true)
        #expect(Self.edit(B.challenge(["substrate": "number"], uri: B.autumn.uri)).state.draft == ChallengeEditDraft(name: "", about: "", start: "", end: "", target: ""))
        let locked = Self.edit(B.november, others: 3).model.target
        #expect(EditChallengeState.targetHint(locked!, hasCopy: true) == EditLock.joined.rawValue)
        let open = Self.edit(B.november).model.target!
        #expect(EditChallengeState.targetHint(open, hasCopy: true) == "Your copy takes the new target too." && EditChallengeState.targetHint(open, hasCopy: false).isEmpty)
    }
}
