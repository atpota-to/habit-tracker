// SCRATCH (fin-data), never committed: the outbox's file on a volume that is full.
import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct ZZFinDisk {
    typealias V = StoreVectors
    @Test func full() throws {
        guard let root = ProcessInfo.processInfo.environment["FIN_DISK"] else { return }
        let files = StoreFiles(root: URL(fileURLWithPath: root).appendingPathComponent("store-\(UUID().uuidString)"))
        try files.prepare()
        func op(_ i: Int, _ rkey: String) -> OutboxOp {
            OutboxOp(id: "op\(i)", did: V.me, type: .put, collection: V.ns + ".entry", rkey: rkey, record: ["note": .string(String(repeating: "x", count: 700)), "n": .int(i)], ts: i)
        }
        let outbox = try Outbox(log: OutboxLog(url: files.outboxLog))
        for i in 1 ... 5 { try outbox.add(op(i, "e\(i)")) }
        #expect(outbox.isStored)
        let filler = URL(fileURLWithPath: root).appendingPathComponent("filler")
        FileManager.default.createFile(atPath: filler.path, contents: nil)
        let h = try FileHandle(forWritingTo: filler)
        for size in [1 << 20, 1 << 16, 4096, 512] { while (try? h.write(contentsOf: Data(count: size))) != nil {} }
        try h.close()
        var firstMiss: Int?
        for i in 6 ... 3000 { try outbox.add(op(i, "e\(i % 12)-\(i / 200)")); if !outbox.isStored, firstMiss == nil { firstMiss = i } }
        let live = outbox.ops(for: V.me)
        let onDisk = try Outbox(log: OutboxLog(url: files.outboxLog)).ops(for: V.me)
        print("FINDISK first not stored: \(firstMiss ?? -1); live \(live.count) newest \(live.last!.id); on disk \(onDisk.count) newest \(onDisk.last?.id ?? "-")")
        #expect(firstMiss != nil)
        do { try StoreFiles.replace(files.outboxLog.appendingPathExtension("x"), with: Data(count: 900)); print("FINDISK a new file of 900 bytes is taken") } catch { print("FINDISK a new file is refused") }
        // Sent while it is full, then nothing left to send.
        for op in live { try outbox.deleteIf(key: op.key, matching: op) }
        outbox.store()
        print("FINDISK all sent, stored \(outbox.isStored); a launch now finds \(try Outbox(log: OutboxLog(url: files.outboxLog)).ops(for: V.me).map(\.id))")
        try outbox.add(op(99, "e1"))
        try FileManager.default.removeItem(at: filler)
        #expect(outbox.store())
        #expect(try Outbox(log: OutboxLog(url: files.outboxLog)).ops(for: V.me).map(\.id) == ["op99"])
    }
}
