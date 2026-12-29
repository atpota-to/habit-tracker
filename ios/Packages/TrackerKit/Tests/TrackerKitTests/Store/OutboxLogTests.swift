// The outbox's file (docs/ios/port/02-store.md §3.5, vectors §5.3 rows 6 to
// 8): what a launch reads back, whatever the last one was doing.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct OutboxLogTests {
    typealias V = StoreVectors

    private func line(_ o: JSONObject) throws -> String {
        String(decoding: try TrackerJSON.encode(.object(o)), as: UTF8.self) + "\n"
    }

    private func put(_ op: OutboxOp) throws -> String { try line(["put": .object(op.json)]) }

    // MARK: Replay

    /// 6: a put, a put, a delete and half a line.
    @Test func replay() throws {
        let k1 = V.op("1", "entry", "k1", ["value": 1], ts: 1), k2 = V.op("2", "entry", "k2", ["value": 2], ts: 2)
        let torn = #"{"put":{"key":"did:plc:me::to.at"#
        let file = MemoryOutboxLog(try put(k1) + put(k2) + line(["del": .string(k1.key)]) + torn)
        file.failsWrites = true
        let outbox = try file.open()
        #expect(outbox.ops(for: V.me) == [k2], "read, whatever can be written")
        file.failsWrites = false
        let k3 = V.op("3", "entry", "k3", ts: 3)
        try outbox.add(k3)
        #expect(file.lines[3] == torn && file.lines.count == 5, "the next one never runs into it")
        try outbox.add(V.op("4", "entry", "k4", ts: 4))
        #expect(!file.text.contains("\n\n"))
        #expect(try file.open().ops(for: V.me).map(\.id) == ["2", "3", "4"])
    }

    /// The last line whole but for its line break: kept.
    @Test func onlyTheBreakIsMissing() throws {
        let k1 = V.op("1", "entry", "k1", ts: 1), k2 = V.op("2", "entry", "k2", ts: 2)
        let file = MemoryOutboxLog(String(try put(k1).dropLast()))
        let outbox = try file.open()
        #expect(outbox.ops(for: V.me) == [k1])
        try outbox.add(k2)
        #expect(try file.open().ops(for: V.me) == [k1, k2])
    }

    @Test func aLineItCantRead() throws {
        let k1 = V.op("1", "entry", "k1", ts: 1), k2 = V.op("2", "entry", "k2", ts: 2)
        let bad = ["not json", "[]", "{}", #"{"put":{"key":"x"}}"#, #"{"puts":[{"key":"x"}]}"#, #"{"del":5}"#, ""]
        let file = MemoryOutboxLog(try put(k1) + bad.joined(separator: "\n") + "\n" + put(k2))
        #expect(try file.open().ops(for: V.me) == [k1, k2], "skipped, never the whole log")
    }

    /// One for a space in the alpha's form, from an earlier build: no host has
    /// it any more, so it is dropped, alone, and never sent to the public repo.
    @Test func aSpaceOfTheAlphas() throws {
        let alpha = "at://did:plc:me/space/app.ethogram.personal/self"
        let entry = V.op("e", "entry", "r1", ts: 1), old = V.op("o", "entryPart", "r1", ["fields": []], space: alpha, ts: 2)
        let kept = V.op("k", "entryPart", "r2", ["fields": []], space: V.personal, ts: 3)
        let file = MemoryOutboxLog(try put(old) + line(["puts": [.object(entry.json), .object(old.json)]]) + put(kept))
        #expect(try file.open().ops(for: V.me) == [entry, kept])
        #expect(OutboxOp(json: old.json) == nil && OutboxOp(json: kept.json) == kept)
    }

    @Test func emptyFiles() throws {
        for text in [nil, "", "\n"] as [String?] {
            #expect(try MemoryOutboxLog(text).open().count(for: V.me) == 0)
        }
    }

    // MARK: A batch

    /// 7: an entry and its part are one line, so they are kept or lost
    /// together, wherever the write was cut.
    @Test func aBatchIsWholeOrNot() throws {
        let file = MemoryOutboxLog()
        let e = V.op("e", "entry", "r1", ["tracker": .string(V.uri("dataset", "ride"))], ts: 1)
        let p = V.op("p", "entryPart", "r1", ["fields": []], space: V.personal, ts: 2)
        try file.open().add([e, p])
        #expect(file.lines.count == 1)
        #expect(V.object(file.lines[0]) == ["puts": [.object(e.json), .object(p.json)]])
        let whole = try #require(file.data)
        #expect(whole.last == UInt8(ascii: "\n"))
        for cut in 0 ..< whole.count {
            let torn = MemoryOutboxLog()
            torn.data = whole.prefix(cut)
            let ops = try torn.open().ops(for: V.me)
            #expect(ops == (cut == whole.count - 1 ? [e, p] : []), "cut at \(cut)")
        }
        #expect(try file.open().ops(for: V.me) == [e, p])
    }

    // MARK: Every field

    /// 8, and C-210's `origin`: as they were, through the log and through
    /// compaction.
    @Test func roundTrip() throws {
        var op = V.op("p", "entryPart", "r1", V.object(#"{"fields":[{"key":"hr","value":160}],"n":1.5,"x":null}"#),
                      space: V.personal, ts: 1001)
        op.since = 1000
        op.versions = [
            PartVersion(tag: 0, type: .put, record: V.object(#"{"fields":[{"key":"hr","value":150}]}"#), host: true),
            PartVersion(tag: 1000, type: .put, record: op.record), PartVersion(tag: 1001, type: .delete),
        ]
        op.base = ["n": 1]
        op.origin = "health"
        let plain = V.delete("e", "entry", "r2", ts: 1002)
        let file = MemoryOutboxLog()
        let outbox = try file.open()
        try outbox.add([op, plain])
        #expect(try file.open().ops(for: V.me) == [op, plain])
        for i in 0 ..< 40 {
            try outbox.add(V.op("x\(i)", "entry", "r3", ts: 2000))
            try outbox.delete(key: V.op("", "entry", "r3").key)
        }
        #expect(file.replaces == 1)
        #expect(try file.open().ops(for: V.me) == [op, plain])

        #expect(V.object(file.lines[0])["put"]?.objectValue == op.json)
        #expect(Set(plain.json.keys) == ["key", "id", "did", "type", "collection", "rkey", "space", "ts"])
        #expect(plain.json["space"] == .null)
        #expect(op.json["versions"] == V.json("""
        [{"tag":0,"type":"put","record":{"fields":[{"key":"hr","value":150}]},"host":true},
         {"tag":1000,"type":"put","record":{"fields":[{"key":"hr","value":160}],"n":1.5,"x":null}},
         {"tag":1001,"type":"delete"}]
        """))
        #expect(try TrackerJSON.decoder.decode(OutboxOp.self, from: TrackerJSON.encoder.encode(op)) == op)
    }

    /// A record as deep as a host may send it is still there after a relaunch.
    @Test func aDeepRecord() throws {
        var deep: JSONValue = 1
        for _ in 0 ..< OrderedJSON.maxNesting - 2 { deep = [deep] }
        let file = MemoryOutboxLog()
        var op = V.op("a", "number", "t1", ts: 1)
        op.record = ["name": "Deep", "x": deep]
        let beside = V.op("b", "entry", "e1", ts: 2)
        try file.open().add([op, beside])
        #expect(try file.open().ops(for: V.me) == [op, beside])
    }

    /// An op the web stored before ids, `since` and `versions`.
    @Test func anOldOp() throws {
        let old = #"{"key":"k","did":"did:plc:me","type":"put","collection":"c","rkey":"r","record":{"a":1},"ts":5}"#
        let op = try #require(OutboxOp(json: V.object(old)))
        #expect(op.id.isEmpty && op.ts == 5 && op.space == nil && op.since == nil && op.versions == nil)
        #expect(OutboxOp(json: V.object(old.replacing("put", with: "patch"))) == nil)
    }

    // MARK: Compaction

    @Test func compaction() throws {
        let file = MemoryOutboxLog()
        let outbox = try file.open()
        let keep = V.op("keep", "entry", "kept", ts: 1)
        try outbox.add(keep)
        for i in 1 ... 65 { try outbox.add(V.op("t\(i)", "timer", "self", ts: 10 + i)) }
        #expect(file.lines.count == 66, "two live ops: up to 68 lines stay")
        try outbox.add(V.op("t66", "timer", "self", ts: 76))
        try outbox.add(V.op("t67", "timer", "self", ts: 77))
        #expect(file.lines.count == 68 && file.replaces == 0)
        try outbox.add(V.op("last", "timer", "self", ts: 78))
        #expect(file.lines.count == 2 && file.replaces == 1)
        #expect(outbox.ops(for: V.me).map(\.id) == ["keep", "last"])
        #expect(try file.open().ops(for: V.me).map(\.id) == ["keep", "last"])
    }

    /// A long log from the last launch is cut down as it is opened, and one
    /// that can't be is still right.
    @Test func compactionOnOpening() throws {
        let op = V.op("1", "entry", "k1", ts: 1)
        let long = try String(repeating: put(op), count: 100)
        let file = MemoryOutboxLog(long)
        #expect(try file.open().ops(for: V.me) == [op])
        #expect(file.lines.count == 1)
        let full = MemoryOutboxLog(long)
        full.failsWrites = true
        #expect(try full.open().ops(for: V.me) == [op])
        #expect(full.text == long)
    }

    // MARK: An account leaving

    /// Signed out of: what it sent is gone from the file at once, however short
    /// it is, and each write still on its way goes as it lands. What was never
    /// sent stays, and so does the other account's.
    @Test func whatAnAccountSentGoesWithIt() throws {
        let file = MemoryOutboxLog(), outbox = try file.open()
        let sent = V.op("sent", "entry", "e1", ["note": "zebra sent"], ts: 1), onItsWay = V.op("way", "entry", "e2", ["note": "zebra way"], ts: 2)
        let queued = V.op("queued", "entry", "e3", ["note": "still to send"], ts: 3)
        try outbox.add([sent, onItsWay, queued])
        try outbox.deleteIf(key: sent.key, matching: sent)
        #expect(file.text.contains("zebra sent"), "an account that is here keeps a short log as it is")
        outbox.forgetSent(of: V.me)
        #expect(!file.text.contains("zebra sent") && file.text.contains("zebra way") && file.lines.count == 2)
        try outbox.deleteIf(key: onItsWay.key, matching: onItsWay)
        #expect(!file.text.contains("zebra") && file.lines.count == 1)
        #expect(try file.open().ops(for: V.me) == [queued])

        // Back again: written anew only when it has grown long.
        outbox.isBack(V.me)
        let replaces = file.replaces
        try outbox.deleteIf(key: queued.key, matching: queued)
        #expect(file.replaces == replaces && file.lines.count == 2)
    }

    /// A phone with no room left: the next change tries again.
    @Test func aLogThatCouldNotBeWrittenAnew() throws {
        let file = MemoryOutboxLog(), outbox = try file.open()
        let sent = V.op("sent", "entry", "e1", ["note": "zebra sent"], ts: 1)
        try outbox.add(sent)
        try outbox.delete(key: sent.key)
        file.failsWrites = true
        outbox.forgetSent(of: V.me)
        #expect(file.text.contains("zebra sent"))
        file.failsWrites = false
        try outbox.add(V.op("next", "timer", "self", ts: 5))
        #expect(!file.text.contains("zebra") && file.lines.count == 1)
    }

    // MARK: On disk

    private func withFolder(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("outbox-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
    }

    /// Written over where it is, open or not, and on from its end.
    @Test func overwrittenOnDisk() throws {
        try withFolder { folder in
            let url = StoreFiles(root: folder).outboxLog
            let file = OutboxDiskFile(url: url)
            #expect(throws: (any Error).self) { try file.overwrite(with: Data("a".utf8)) }
            try file.append(Data("a line\n".utf8))
            try file.overwrite(with: Data("b\n".utf8))
            #expect(try OutboxDiskFile(url: url).read() == Data("b\n\n\n\n\n\n".utf8))
            try OutboxDiskFile(url: url).overwrite(with: Data())
            #expect(throws: (any Error).self) { try file.overwrite(with: Data("too long".utf8)) }
            try file.append(Data("c\n".utf8))
            #expect(try OutboxDiskFile(url: url).read() == Data("\n\n\n\n\n\n\nc\n".utf8))
        }
    }

    @Test func onDisk() throws {
        try withFolder { folder in
            let url = StoreFiles(root: folder).outboxLog
            let first = try Outbox(log: OutboxLog(url: url))
            #expect(!FileManager.default.fileExists(atPath: url.path), "no file until there is an op")
            let a = V.op("a", "entry", "e1", ["note": "é 🏃\nline"], ts: 1), b = V.op("b", "entry", "e2", ts: 2)
            try first.add(a)
            try first.add(b)
            try first.delete(key: b.key)
            #expect(try Data(contentsOf: url).count { $0 == UInt8(ascii: "\n") } == 3)
            for i in 0 ..< 70 { try first.add(V.op("t\(i)", "timer", "self", ts: 3)) }
            let second = try Outbox(log: OutboxLog(url: url))
            #expect(second.ops(for: V.me).map(\.id) == ["a", "t69"])
            #expect(second.op(forKey: a.key) == a)
            try first.add(b)
            #expect(try Outbox(log: OutboxLog(url: url)).ops(for: V.me).map(\.id) == ["a", "b", "t69"], "after compaction too")
        }
    }

    /// Killed at any byte of a log of every kind of line: what is left is the
    /// queue as it was after the last whole line, an entry's part never goes
    /// without a word of the entry, and the next op is kept.
    @Test func cutAnywhere() throws {
        try withFolder { folder in
            let url = StoreFiles(root: folder).outboxLog
            let outbox = try Outbox(log: OutboxLog(url: url))
            var states: [[OutboxOp]] = [[]]
            @MainActor func did(_ change: () throws -> Void) rethrows {
                try change()
                states.append(outbox.ops(for: V.me))
            }
            let a = V.op("a", "entry", "e1", ["note": "é 🏃\nline"], ts: 1), a2 = V.op("a2", "entry", "e1", ts: 4)
            try did { try outbox.add(a) }
            try did {
                try outbox.add([V.op("b", "entry", "e2", ts: 2), V.op("bp", "entryPart", "e2", space: V.personal, ts: 3)])
            }
            try did { try outbox.add(a2) }
            try outbox.deleteIf(key: a.key, matching: a)
            try did { try outbox.delete(key: a2.key) }
            // Two lines: the part's, then its entry's.
            let both = states[4]
            try outbox.removeQueued { _ in true }
            states += [both.filter { $0.id == "b" }, []]

            let whole = try Data(contentsOf: url), breaks = whole.indices.filter { whole[$0] == UInt8(ascii: "\n") }
            #expect(breaks.count == 6)
            let next = V.op("x", "entry", "x", ts: 9)
            for cut in 0 ... whole.count {
                try whole.prefix(cut).write(to: url)
                let want = states[breaks.count { $0 <= cut }]
                let reopened = try Outbox(log: OutboxLog(url: url))
                #expect(reopened.ops(for: V.me) == want, "cut at \(cut)")
                try reopened.add(next)
                #expect(try Outbox(log: OutboxLog(url: url)).ops(for: V.me) == want + [next], "cut at \(cut)")
            }
        }
    }

    @Test func aTornFileOnDisk() throws {
        try withFolder { folder in
            let url = StoreFiles(root: folder).outboxLog
            let a = V.op("a", "entry", "e1", ts: 1), b = V.op("b", "entry", "e2", ts: 2)
            try Outbox(log: OutboxLog(url: url)).add([a])
            let whole = try Data(contentsOf: url)
            try (whole + Data(#"{"puts":[{"#.utf8)).write(to: url)
            let outbox = try Outbox(log: OutboxLog(url: url))
            #expect(outbox.ops(for: V.me) == [a])
            try outbox.add(b)
            #expect(try Data(contentsOf: url).starts(with: whole))
            #expect(try Outbox(log: OutboxLog(url: url)).ops(for: V.me) == [a, b])
        }
    }

    /// A folder where the file should be: there, and unreadable.
    @Test func unreadableOnDisk() throws {
        try withFolder { folder in
            let url = StoreFiles(root: folder).outboxLog
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            #expect(throws: (any Error).self) { try Outbox(log: OutboxLog(url: url)) }
        }
    }
}
