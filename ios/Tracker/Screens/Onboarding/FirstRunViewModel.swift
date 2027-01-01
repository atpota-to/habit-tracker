// First run's work (docs/ios/port/11-screens-home-checkin.md §9;
// `src/screens/onboarding/FirstRun.jsx`): it keeps TrackerKit's
// `FirstRunState`, which holds the answers and decides what each step shows, up
// with the store, the device and the network; asks Bluesky for the profile;
// holds the picture picked and the invite; and writes it all at the end.
//
// It is one account's: the screen makes another for another account.

import Foundation
import Observation
import TrackerIntelligence
import TrackerKit
import UIKit

@MainActor @Observable final class FirstRunViewModel {
    /// A picture picked: what is sent, and as it shows.
    struct Picture {
        let file: PreparedJPEG
        let shown: UIImage?
    }

    var state: FirstRunState
    private(set) var picture: Picture?
    /// The invite's question, for the whole of this first run: an answer
    /// clears the store's, and is said where the question was.
    private(set) var invite: ReferralInviteModel?
    /// Whether your Bluesky follows and blocks count here (D-36).
    let graph: BskyGraphModel
    /// What the account's other apps suggest (D-45).
    @ObservationIgnored private let apps: AppSuggestionsModel
    /// The sheet that asks Apple Health for the picks it fills in.
    var healthSheet: HealthLinkModel?
    /// Apple Health is being asked whether it would show its own.
    private(set) var isAskingHealth = false
    /// What makes more of a typed idea; nil without a model to ask.
    @ObservationIgnored let shaping: IdeaShaping?
    /// What was asked, for the trackers Finish makes.
    @ObservationIgnored private var health: (receipt: HealthReceipt?, limitedFrom: String?) = (nil, nil)
    /// Finishing, or skipping.
    @ObservationIgnored private(set) var ending: Task<Void, Never>?

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let did: String?
    @ObservationIgnored private let checkinDevice: CheckinDeviceStore
    @ObservationIgnored private let onboarding: OnboardingState
    @ObservationIgnored private let router: AppRouter
    @ObservationIgnored private var asked: Ask?
    /// Counts the picks of a picture: only the last one is kept.
    @ObservationIgnored private var picks = 0

    init(_ cx: SocialContext, device: CheckinDeviceStore, onboarding: OnboardingState, router: AppRouter,
         intelligence: IntelligenceService? = nil) {
        self.cx = cx
        checkinDevice = device
        self.onboarding = onboarding
        self.router = router
        did = cx.store.did
        graph = BskyGraphModel(cx.store)
        apps = AppSuggestionsModel(cx.store)
        shaping = intelligence.map { IdeaShaping($0, device: DeviceTraits.word) }
        state = FirstRunState(Self.reading(cx, device), path: router.gatePath, store: cx.store.onboardingFacts)
        takeInvite()
    }

    // MARK: - Keeping up

    private static func reading(_ cx: SocialContext, _ device: CheckinDeviceStore) -> FirstRunState.Reading {
        let store = cx.store, me = cx.me()
        let devices = Dictionary(device.checkins.keys.map { ($0, device.settings(for: $0)) }) { $1 }
        return FirstRunState.Reading(
            trackers: store.trackers, checkins: store.checkins?.checkins, devices: .map(devices),
            defaultVisibility: store.defaultVisibility,
            hasProfile: EffectiveProfile.resolve(store.profile?.profile, session: me).hasCustom,
            sessionName: me?.displayName ?? "", sessionHandle: me?.handle ?? "", referrer: store.pendingReferrer,
            hasHealth: store.healthIsAvailable, room: store.room, spaces: cx.spaces.supported)
    }

    /// When Bluesky is worth asking, or asking again.
    private struct Ask: Equatable, Sendable { var ready: Bool, online: Bool }
    private struct Now: Sendable { var reading: FirstRunState.Reading, ask: Ask, suggested: [FirstRunIdea] }

    /// Follows the store, this device and the network for as long as it is up.
    func keepUp() async {
        // Seeding the first tracker would otherwise take it away.
        onboarding.show()
        invite?.start()
        defer {
            invite?.stop()
            graph.stop()
            apps.stop()
        }
        for await now in Observations({ [cx, checkinDevice, apps] in
            Now(reading: Self.reading(cx, checkinDevice), ask: Ask(ready: cx.store.status == .ready, online: cx.sync.online),
                suggested: apps.suggestions)
        }) {
            state.update(now.reading)
            state.suggest(now.suggested)
            if now.ask.ready { apps.read(online: now.ask.online) }
            takeInvite()
            invite?.start()
            // Read while the ideas are picked, so its step has the answer.
            if now.ask.ready { graph.start() }
            if now.ask != asked {
                asked = now.ask
                look()
            }
        }
    }

    private func takeInvite() {
        guard invite == nil, let referrer = state.referrer else { return }
        invite = ReferralInviteModel(cx, referrer: referrer)
    }

    var isOnline: Bool { cx.sync.online }

    // MARK: - The ideas

    /// What an idea will be, under its name on its chip ("8 a day", "24 a
    /// year", "counts itself"; D-60), in the reader's units; nil for nothing
    /// to say.
    func note(_ idea: FirstRunIdea) -> String? {
        idea.note(system: cx.store.unitsViewer.system, locale: cx.clock.locale)
    }

    /// What a pick is about to be, under its name on the last step: its kind
    /// and its goal as the tracker will hold it, "A count · 8 times a day", "A
    /// workout · 100 km in all by 31 Dec" (a goal for the year is the share of
    /// it the rest of the year asks for), and for Books and Films where they
    /// are kept, since who can see those is not that step's menu's to say.
    func line(_ idea: FirstRunIdea) -> String {
        TrackerForm.ideaLine(idea.preset, now: cx.clock.now(), viewer: cx.store.unitsViewer, cal: cx.clock.cal, locale: cx.clock.locale)
    }

    /// The ones typed take the shape their words suggest while the page is up.
    func shapeTyped() {
        guard state.step == .ideas else { return }
        shaping?.shape(state.custom, clock: cx.clock, system: cx.store.unitsViewer.system) { [weak self] idea in
            guard let self, state.step == .ideas else { return }
            state.shape(idea)
        }
    }

    // MARK: - Apple Health

    var device: DeviceWord { cx.store.healthDeviceWord }

    /// Next on its step: asks Apple Health for what is ticked, then goes on.
    /// The trackers aren't made yet, so nothing is said of what came of it but
    /// that it can't be used, and then nothing is ticked; where it only didn't
    /// answer, the step stays for another try.
    func askHealth(_ engine: HealthEngine?, then goOn: @escaping @MainActor () -> Void) {
        let filled = state.filled
        guard !isAskingHealth else { return }
        guard let flow = HealthLinkFlow.firstRun(filled.map(\.preset), device: device) else { return goOn() }
        let tools = HealthTools(store: cx.store, spaces: cx.spaces, groups: cx.groups, toasts: cx.toasts, clock: cx.clock, engine: engine)
        let sheet = HealthLinkModel(flow, .firstRun(filled.map(\.idea.label)) { [weak self] receipt, outcome in
            guard let self else { return }
            switch outcome {
            case .linked(_, let limitedFrom):
                health = (receipt ?? health.receipt, limitedFrom)
                goOn()
            case .restricted, .unavailable:
                for one in filled { state.fill(one.idea, false) }
                cx.toasts.push(HealthWords.cannotUse(device), .error)
                goOn()
            case .failed:
                cx.toasts.push(HealthWords.didNotAnswer, .error)
            }
        }, tools: tools)
        isAskingHealth = true
        Task {
            await sheet.askFirst()
            isAskingHealth = false
            if !sheet.isClosed { healthSheet = sheet }
        }
    }

    /// Its figures stay on this device. Copying is chosen later, in its settings.
    private func link(_ preset: HealthPreset, to uri: String) {
        cx.store.applyHealth(
            HealthApply(
                choice: HealthChoice(preset: preset.id, read: true, save: false, destination: .device, copyPast: false),
                linkIn: HealthPolicy.linkLivesInRecord(preset.metric) ? .record : .device, receiptRequest: health.receipt,
                limitedFrom: health.limitedFrom),
            to: uri)
    }

    // MARK: - The profile

    /// Asks Bluesky for the account's profile, when there is something to ask.
    func look() {
        guard let did, let run = state.startLookup(ready: cx.store.status == .ready, online: isOnline) else { return }
        Task { [agent = cx.services.agent(did)] in
            state.looked(run, await FirstRunProfile.probeBskyProfile(agent, did: did))
        }
    }

    var handle: String? { cx.me()?.handle }

    /// The account's picture on Bluesky.
    var blueskyPicture: URL? { cx.me()?.avatar.flatMap(URL.init(string:)) }

    /// A yes to the invite can still be given, or was: it is a public record.
    var inviteIsOpen: Bool {
        guard let invite else { return false }
        return switch invite.answer {
        case .some(.no), .some(.none), .some(.`self`): false
        case nil, .some(.yes), .some(.failed): true
        }
    }

    var privacyLine: String? { state.youPrivacy(invite: inviteIsOpen) }

    /// How the profile starts; another way in lets a picked picture go.
    func choose(_ how: ProfileStart) {
        state.choose(how)
        dropPicture()
    }

    func dropPicture() {
        picks += 1
        picture = nil
        state.setPicture(false)
    }

    /// Makes a picked picture small enough to send. One that can't be read is
    /// said, and the one before it stays.
    func pick(_ read: @escaping @MainActor () async throws -> PreparedJPEG) async {
        picks += 1
        let pick = picks
        do {
            let file = try await read()
            guard pick == picks else { return }
            picture = Picture(file: file, shown: UIImage(data: file.data))
            state.setPicture(true)
        } catch {
            if pick == picks { cx.toasts.push(error.localizedDescription, .error) }
        }
    }

    // MARK: - The check-ins

    /// The check-in Finish opens, with what its button says; nil with none
    /// planned.
    var first: FirstCheckin? {
        FirstRun.firstCheckin(state.plan, now: cx.clock.now(), cal: cx.clock.cal, counts: state.counts)
    }

    /// "They go in two areas: Training and Reading."
    var areasLine: String {
        let kept = state.ideas.map(\.id)
        return Areas.firstRunAreasLine(Areas.firstRunAreas(kept), kept: kept)
    }

    // MARK: - Leaving

    /// Skip was pressed: at once, or once "Skip setting up?" is answered.
    func skip() {
        if state.skip() { skipNow() }
    }

    /// The question's own Skip.
    func skipAnyway() {
        state.answerSkip()
        skipNow()
    }

    private func skipNow() {
        end(.skip) { [cx] in
            await cx.store.completeOnboarding()
            // Wherever it opened from is where it leaves.
            return {}
        }
    }

    /// "First check-in" (`opening` it), "Not now" and Done.
    func finish(opening first: FirstCheckin? = nil) {
        end(first == nil ? .home : .checkin) { [self] in
            let checkins = try await write(now: cx.clock.now())
            let landing = state.landing, checkin = first.flatMap { checkins[$0.id] }
            return { [router] in router.leaveFirstRun(to: landing, checkin: checkin) }
        }
    }

    /// The account changed under it: nothing more is written.
    private struct AccountChanged: Error {}
    /// A tracker the store refused.
    private struct NotMade: Error {}
    /// There is no private space to make a pick in: said already, or the pick is
    /// open again. Nothing was written.
    private struct NoPrivateSpace: Error {}

    private func end(_ way: FirstRunState.Way, _ work: @escaping @MainActor () async throws -> @MainActor () -> Void) {
        guard state.begin(way) else { return }
        ending = Task {
            do {
                let leave = try await work()
                try check()
                leave()
                onboarding.close()
            } catch is AccountChanged {
                // This one is over: the other account has its own.
            } catch is NoPrivateSpace {
                state.stopped()
            } catch {
                state.failed()
                cx.toasts.push(FirstRunState.failedWords, .error)
            }
        }
    }

    private func check() throws {
        if cx.store.did != did { throw AccountChanged() }
    }

    /// Writes what was answered, each thing once however often it is pressed.
    /// All but the picture is queued, so it finishes offline.
    ///
    /// - Returns: the check-ins, by which of the two each is.
    private func write(now: Date) async throws -> [IdeaSlot: String] {
        let space = try await privateSpace()
        if let profile = state.profileWrite {
            await ProfileDraftModel.commitOnboarding(cx, start: profile.start, words: profile.words, avatar: picture?.file,
                                                     bluesky: state.bluesky)
            try check()
        }
        await graph.commit()
        try check()
        try makeTrackers(in: space, now: now)
        makeAreas()
        let checkins = try await makeCheckins()
        await cx.store.completeOnboarding()
        return checkins
    }

    /// The space the picks kept in one are made in, before anything else is
    /// written; nil when no pick asks for it. It is made over the network, so
    /// offline with none yet Finish stops here: a pick is never made public
    /// instead.
    private func privateSpace() async throws -> String? {
        guard state.needsPrivateSpace else { return nil }
        if let held = cx.spaces.personal { return held }
        guard isOnline else {
            cx.toasts.push(FirstRunState.privateSpaceOffline, .error)
            throw NoPrivateSpace()
        }
        // One that can't be made is said there, unless spaces stopped working
        // here: then the pick is open again, and the foot asks for it.
        let made = await cx.spaces.ensurePersonalSpace()
        try check()
        guard let made else { throw NoPrivateSpace() }
        return made
    }

    private func makeTrackers(in space: String?, now: Date) throws {
        let ideas = state.ideas, filled = Dictionary(state.filled.map { ($0.idea.id, $0.preset) }) { $1 }
        let visibility = Dictionary(ideas.compactMap { idea in state.visibility(of: idea).map { (idea.id, $0) } }) { $1 }
        // A replay keeps what it has, and a retry what it made.
        let items = FirstRun.seedItems(ideas, visibility: visibility, skip: Set(state.uris.keys), space: space, now: now,
                                       system: cx.store.unitsViewer.system, cal: cx.clock.cal)
        for item in items {
            guard let made = cx.store.seedOnboarding(items: [item], groups: []).first else {
                // No room for the rest (D-43), and the store said so.
                if cx.store.room.isFull { break }
                throw NotMade()
            }
            guard let idea = ideas.first(where: { JSText.utf8Equal($0.id, item.id ?? "") }) else { continue }
            state.made(idea, uri: made.uri)
            if let preset = filled[idea.id] { link(preset, to: made.uri) }
        }
    }

    /// The areas two or more picks belong in: a new one, or the one of that
    /// name with what it doesn't hold yet.
    private func makeAreas() {
        let store = cx.store
        let writes = FirstRun.areaWrites(Areas.firstRunAreas(state.ideas.map(\.id)), uris: state.uris, folders: store.folders,
                                         partSpace: store.privatePartSpace)
        for write in writes where state.madeAreas[write.templateId] == nil {
            guard let area = write.into else {
                if let made = store.createArea(name: write.name, members: write.members, quiet: true) {
                    state.madeArea(write.templateId, uri: made.uri)
                }
                continue
            }
            // A private tracker waits for the area's private part to be read:
            // it is left out here, not refused out loud.
            let order = store.areaMembers(of: area).order, isReady = store.areaGate(for: area) == .ready
            let added = write.members.filter { !order.contains($0) && (isReady || !SpaceURI.isSpace($0)) }
            if !added.isEmpty { store.setAreaMembers(area, order + added) }
            state.madeArea(write.templateId, uri: area.uri)
        }
    }

    /// The check-ins, and this device's times for them: a new one gets its
    /// time, one that was there only a time that changed. A reminder it has on
    /// follows.
    private func makeCheckins() async throws -> [IdeaSlot: String] {
        let store = cx.store
        var ids: [IdeaSlot: String] = [:]
        let config = store.checkins?.checkins
        for write in FirstRun.checkinWrites(state.plan, uris: state.uris, config: config) {
            var id = write.id, had: CheckinDef?
            switch write.op {
            case .create:
                let made = await store.createCheckin(id: write.id, name: write.name, trackers: write.trackers,
                                                     schedule: CheckinSchedule(raw: ["kind": "times", "count": 1]))
                try check()
                guard let made, let its = made.id else { continue }
                id = its
            case .update:
                had = FirstRun.existingCheckin(config, write.planId)
                if write.added ?? 0 > 0 {
                    await store.updateCheckin(write.id, ["trackers": .set(.array(write.trackers.map(JSONValue.string)))])
                    try check()
                }
            }
            if let times = FirstRun.deviceTimesWrite(write, existing: had, current: checkinDevice.settings(for: id).times) {
                checkinDevice.setSettings(id, times: times)
            }
            ids[write.planId] = id
        }
        return ids
    }
}
