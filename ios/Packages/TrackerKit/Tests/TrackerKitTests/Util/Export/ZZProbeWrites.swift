import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct ZZProbeWrites {
    private let now = PreviewAccount.now
    private func world() async throws -> (SocialWorld, RepoRecord) {
        let social = try await SocialWorld()
        await social.world.signIn()
        let a = try PreviewAccount()
        let run = try #require(a.trackers.first { $0.value["name"] == "Run" })
        social.store.trackers = [run]
        return (social, run)
    }
    private func say(_ name: String, _ r: RepoRecord?) { print("PROBE", name, (r.flatMap { try? TrackerJSON.encode(.object($0.value)) }).map { String(decoding: $0, as: UTF8.self) } ?? "nil") }

    @Test func made() async throws {
        for (win, name) in [("most", "Winter miles"), ("reach", "Fifty"), ("daily", "Daily runs")] {
            let (social, run) = try await world()
            let model = NewChallengeModel(social.cx)
            model.start()
            model.edit(.source(.tracker))
            model.edit(.tracker(run.uri))
            _ = model.submit(now: now)
            model.edit(.win(win))
            if win == "reach" { model.edit(.target("50")) }
            model.edit(.name(name))
            _ = model.submit(now: now)
            guard model.submit(now: now) == .create else { print("PROBE", win, "refused"); continue }
            await model.create()
            say(win, model.state.made)
            say(win + "-part", model.state.made.flatMap { social.store.participation(forChallenge: $0.uri) })
            model.stop()
        }
        for kind in ["amount", "count", "yesno", "time", "notes"] {
            let (social, _) = try await world()
            let model = NewChallengeModel(social.cx)
            model.edit(.source(.scratch))
            model.edit(.kind(kind))
            _ = model.submit(now: now)
            model.edit(.win("most"))
            model.edit(.name("New " + kind))
            _ = model.submit(now: now)
            guard model.submit(now: now) == .create else { print("PROBE", kind, "refused"); continue }
            await model.create()
            say(kind, model.state.made)
            say(kind + "-part", model.state.made.flatMap { social.store.participation(forChallenge: $0.uri) })
            for t in social.store.trackers { say(kind + "-tracker", t) }
        }
    }
}
