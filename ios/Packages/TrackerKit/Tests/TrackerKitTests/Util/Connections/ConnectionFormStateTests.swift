// The reads "From another app" makes: `src/hooks/useConnectionForm.js`
// (docs/ios/port/12-screens-trackers.md §10.9, §13). The hook ran against this
// in Node 22 over random forms, reaches and late answers, with no difference.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ConnectionFormStateTests {
    static let posts = ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "count", "dateField": "createdAt"])
    static let likes = ConnectionConfig(raw: ["collection": "app.bsky.feed.like", "metric": "count", "dateField": "createdAt"])
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let now = Date(timeIntervalSince1970: 1_797_508_800)
    static func found(_ records: Int) -> ConnectionPreview { ConnectionPreview(records: records, entries: [], capped: false) }

    private func show(_ s: inout ConnectionFormState, _ c: ConnectionConfig?, scale: Int = 0, online: Bool = true,
                      enabled: Bool = true) -> [ConnectionFormState.Read] {
        s.show(c, scale: scale, connectedAt: nil, online: online, enabled: enabled)
    }
    private func preview(_ reads: [ConnectionFormState.Read]) -> ConnectionFormState.PreviewRead? {
        reads.compactMap { if case .preview(let p) = $0 { p } else { nil } }.first
    }
    private func repo(_ reads: [ConnectionFormState.Read]) -> Int? {
        reads.compactMap { if case .repo(let id) = $0 { id } else { nil } }.first
    }

    @Test func theRepoIsReadUntilItAnswers() throws {
        var state = ConnectionFormState()
        #expect(state.repo.status == .loading)
        let off = show(&state, nil, online: false)
        #expect(off.isEmpty && state.repo.status == .offline)
        let first = repo(show(&state, nil))
        #expect(first != nil && state.repo.status == .loading)
        state.repoAnswered(try #require(first), nil)
        #expect(state.repo.status == .failed)
        let again = repo(state.retryRepo())
        // The answer to the read before is dropped.
        state.repoAnswered(try #require(first), ["old"])
        #expect(state.repo.status == .loading)
        state.repoAnswered(try #require(again), ["app.bsky.feed.post"])
        #expect(state.repo.status == .ready && state.repo.collections == ["app.bsky.feed.post"])
        // Once it has worked it stands: offline, and back.
        let gone = show(&state, nil, online: false), back = show(&state, nil), asked = state.retryRepo()
        #expect(gone.isEmpty && back.isEmpty && asked.isEmpty && state.repo.status == .ready)
    }

    @Test func aSampleBelongsToItsCollection() {
        var state = ConnectionFormState()
        _ = show(&state, ConnectionConfig(raw: ["collection": "nope"]))
        let none = state.suggest()
        #expect(none.isEmpty && state.sample.status == .idle)
        _ = show(&state, Self.posts)
        let reads = state.suggest()
        #expect(reads == [.sample("app.bsky.feed.post")] && state.sample.status == .loading)
        _ = show(&state, Self.likes)
        #expect(state.sample.status == .idle && state.sample.collection == "app.bsky.feed.like")
        state.sampleAnswered("app.bsky.feed.post", SampleFields(count: 3))
        #expect(state.sample.status == .idle)
        _ = state.suggest()
        state.sampleAnswered("app.bsky.feed.like", SampleFields(count: 3))
        #expect(state.sample.status == .ready && state.sample.count == 3)
        // No count is a read that failed, not a collection with nothing in it.
        _ = state.suggest()
        state.sampleAnswered("app.bsky.feed.like", SampleFields())
        #expect(state.sample.status == .failed && state.sample.count == 0)
        _ = state.suggest()
        state.sampleAnswered("app.bsky.feed.like", nil)
        #expect(state.sample.status == .failed)
        _ = state.suggest()
        state.sampleAnswered("app.bsky.feed.like", SampleFields(count: 0))
        #expect(state.sample.status == .ready)
    }

    @Test func onlyTheLastPreviewLands() throws {
        var state = ConnectionFormState()
        let half = preview(show(&state, ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "sum"])))
        #expect(half == nil && state.preview.status == .idle)
        let firstResult = preview(show(&state, Self.posts))
        let first = try #require(firstResult)
        #expect(state.preview.status == .loading && state.isWanted(first) && first.scale == 0 && first.connectedAt == nil)
        // Drawn again as it was: nothing new to read.
        let same = show(&state, Self.posts)
        #expect(same.isEmpty && state.isWanted(first))
        let secondResult = preview(show(&state, Self.posts, scale: 1))
        let second = try #require(secondResult)
        #expect(!state.isWanted(first) && second.scale == 1)
        state.previewAnswered(first, Self.found(1), now: Self.now, cal: Self.cal)
        #expect(state.preview.status == .loading && state.preview.facts == nil)
        state.previewAnswered(second, Self.found(2), now: Self.now, cal: Self.cal)
        #expect(state.preview.status == .ready && state.preview.facts?.records == 2)

        // Counted again, the facts stay up; another connection's go.
        let thirdResult = preview(state.retryPreview())
        let third = try #require(thirdResult)
        #expect(state.preview.status == .loading && state.preview.facts?.records == 2)
        state.previewAnswered(third, nil, now: Self.now, cal: Self.cal)
        #expect(state.preview.status == .failed && state.preview.facts == nil)
        _ = show(&state, Self.likes)
        #expect(state.preview.status == .loading && state.preview.facts == nil)
    }

    @Test func offlineOrPutAwayNothingIsRead() throws {
        var state = ConnectionFormState()
        let firstResult = preview(show(&state, Self.posts))
        let first = try #require(firstResult)
        let off = show(&state, Self.posts, online: false)
        #expect(off.isEmpty && state.preview.status == .offline && !state.isWanted(first))
        let back = show(&state, Self.posts)
        #expect(preview(back) != nil && repo(back) != nil)
        let away = show(&state, Self.posts, enabled: false), retried = state.retryPreview()
        #expect(away.isEmpty && retried.isEmpty && state.preview.status == .idle)
        #expect(ConnectionFormState.previewDelay == .milliseconds(450))
    }
}
