// OverlayQueue (docs/ios/port/11-screens-home-checkin.md §2.8;
// scripts/check-shell.mjs `overlays · …`). Not ported (C-186): `findOverlay`,
// the busy flags and the lazy imports. The composer registry is 02's
// `ComposeRequests`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct OverlayQueueTests {
    @Test func whenTheComposerWaits() {
        #expect(OverlayQueue.holdsCompose(route: "/check-in/evening", openCount: 0))
        #expect(OverlayQueue.holdsCompose(route: "/check-in/evening/", openCount: 0))
        #expect(!OverlayQueue.holdsCompose(route: "/check-in/evening/done", openCount: 0))
        for route in ["/", "/trackers/new", "/check-in", "/check-in/", "/check-ins/evening", "", nil] {
            #expect(!OverlayQueue.holdsCompose(route: route, openCount: 0), "\(route ?? "nil")")
        }
        #expect(OverlayQueue.holdsCompose(route: "/", openCount: 1))
    }

    @Test func heldRequestsComeOutOldestFirst() throws {
        var stack = OverlayQueue.Stack<String>()
        stack.hold("a")
        stack.hold("b")
        #expect(stack.held.count == 2 && stack.open.isEmpty)
        #expect(stack.held.allSatisfy { $0.kind == .compose })
        let released = stack.release()
        let first = try #require(released)
        #expect(stack.open.first?.payload == "a")
        #expect(stack.holdsCompose(route: "/"), "another overlay holds the next")
        stack.close(first)
        #expect(stack.open.isEmpty && !stack.holdsCompose(route: "/"))
        stack.release()
        #expect(stack.open.first?.payload == "b")
        stack.closeAll()
        let nothing = stack.release()
        #expect(nothing == nil)
        let opened = stack.open(.compose, payload: "now")
        #expect(stack.open.map(\.id) == [opened])
        stack.close("nope")
        #expect(stack.open.count == 1)
    }

    /// Ids are `ov{n}` from one count, held ones included, and never reused.
    @Test func ids() {
        var stack = OverlayQueue.Stack<Int>()
        var ids = [stack.open(.log, payload: 1), stack.hold(2)]
        stack.closeAll()
        #expect(stack.open.isEmpty && stack.held.isEmpty)
        ids += [stack.open(.import, payload: 3), stack.open(.library, payload: 4)]
        #expect(ids == ["ov1", "ov2", "ov3", "ov4"])
        #expect(stack.open.map(\.kind) == [.import, .library])
        #expect(stack.open.map(\.payload) == [3, 4])
    }

    /// Every kind acts as the account, so none draws signed out.
    @Test func signedOut() {
        #expect(OverlayQueue.needsAccount == [.compose, .log, .add, .report, .moderate, .import, .accounts, .library, .who])
        #expect(OverlayQueue.needsAccount.map(\.rawValue).sorted() == ["accounts", "add", "compose", "import", "library", "log", "moderate", "report", "who"])
        #expect(Set(OverlayQueue.needsAccount) == Set(OverlayQueue.Kind.allCases))
        var stack = OverlayQueue.Stack<Int>()
        for (i, kind) in OverlayQueue.Kind.allCases.enumerated() { stack.open(kind, payload: i) }
        stack.hold(9)
        stack.closeSignedOut()
        #expect(stack.open.isEmpty && stack.held.isEmpty)
        #expect(!stack.holdsCompose(route: "/"))
        #expect(AccountsIntent(rawValue: "add") == .add)
    }
}
