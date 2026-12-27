// TEMPORARY, never landed: what an atomic write is called while it goes on, in the app's own process.
import Foundation
import Synchronization
import Testing
import TrackerIntents
import TrackerKit
@testable import Tracker

@Suite(.serialized) struct AtomicNameProbeTests {
    private func names(_ dirs: [(String, URL)], during work: () throws -> Void) rethrows -> [String] {
        let manager = FileManager.default
        let before = Dictionary(uniqueKeysWithValues: dirs.map { ($0.0, Set((try? manager.contentsOfDirectory(atPath: $0.1.path(percentEncoded: false))) ?? [])) })
        let on = Atomic(true), seen = Mutex(Set<String>())
        let thread = Thread {
            while on.load(ordering: .relaxed) {
                for (label, dir) in dirs {
                    for n in (try? FileManager.default.contentsOfDirectory(atPath: dir.path(percentEncoded: false))) ?? [] where before[label]?.contains(n) != true {
                        seen.withLock { _ = $0.insert("\(label): \(n)") }
                    }
                }
            }
        }
        thread.start()
        try work()
        on.store(false, ordering: .relaxed)
        Thread.sleep(forTimeInterval: 0.2)
        return seen.withLock { $0.sorted() }
    }

    @Test func whatItIsCalled() throws {
        let data = Data(repeating: 65, count: 300 << 20), tmp = URL.temporaryDirectory
        let group = try #require(SharedContainer.url())
        let support = URL.applicationSupportDirectory.appending(path: "atomic-probe", directoryHint: .isDirectory)
        let shared = group.appending(path: "Library/Application Support/atomic-probe", directoryHint: .isDirectory)
        defer { for d in [support, shared] { try? FileManager.default.removeItem(at: d) } }
        for d in [support, shared] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
        var out: [String] = []
        for (label, d) in [("support", support), ("group", shared)] {
            let url = d.appending(path: "health-overlay.json")
            out.append("== \(label), protected"); out += try names([(label, d), ("tmp", tmp)]) { for _ in 0..<2 { try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) } }
            out.append("== \(label), atomic alone"); out += try names([(label, d), ("tmp", tmp)]) { for _ in 0..<2 { try data.write(to: url, options: .atomic) } }
        }
        // The Health store's own write, and the inbox's taking.
        out.append("== HealthDeviceFileStore"); out += try names([("support", support), ("tmp", tmp)]) { try HealthDeviceFileStore("health-device.json", in: support).write(data) }
        let inbox = shared.appending(path: "intents.jsonl")
        try (Data("mine\n".utf8) + data + Data("\n".utf8)).write(to: inbox)
        out.append("== inbox"); out += try names([("group", shared), ("tmp", tmp)]) { _ = try CoordinatedInboxFile(url: inbox).take { $0 == Data("mine".utf8) } }
        print("PROBE\n" + out.joined(separator: "\n"))
        try out.joined(separator: "\n").write(toFile: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/left-files-check/names.txt", atomically: false, encoding: .utf8)
    }
}
