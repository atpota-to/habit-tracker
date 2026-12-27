// TEMPORARY, never landed: `-cut <place>` has the app end itself, as the system or a flat battery would, while it
// writes a large file through the app's own code.
#if DEBUG
import Foundation
import Synchronization
import TrackerIntents
import TrackerKit

enum CutProbe {
    nonisolated static func run(_ place: String) {
        let files = StoreFiles(container: SharedContainer.url()!), support = URL.applicationSupportDirectory
        let big = Data("zebra words ".utf8) + Data(repeating: 65, count: 300 << 20)
        func swift(_ url: URL) throws { try big.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        let (dir, work): (URL, () throws -> Void) = switch place {
        case "health": (support, { try HealthDeviceFileStore("health-overlay.json").write(big) })
        case "widgets": (files.widgetSnapshot.deletingLastPathComponent(), { try swift(files.widgetSnapshot) })
        case "snapshot": (files.snapshotsFolder, { try swift(files.snapshot(did: "did:plc:zebra")) })
        case "outbox": (files.outboxLog.deletingLastPathComponent(), { try swift(files.outboxLog) })
        case "export": (.temporaryDirectory.appending(path: "exports"), { _ = try ExportFile(name: "tracker-data.json", mime: "application/json", data: big).written() })
        default: (files.intentInbox.deletingLastPathComponent(), {
            try (Data("mine\n".utf8) + big + Data("\n".utf8)).write(to: files.intentInbox)
            armed.withLock { $0 = true }
            _ = try CoordinatedInboxFile(url: files.intentInbox).take { $0 == Data("mine".utf8) }
        })
        }
        if place != "inbox" { armed.withLock { $0 = true } }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        Thread {
            while true {
                guard armed.withLock({ $0 }) else { continue }
                for case let url as URL in FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)! where url.lastPathComponent.contains(".sb-") {
                    usleep(20_000)
                    kill(getpid(), SIGKILL)
                }
            }
        }.start()
        Thread { try? work(); exit(3) }.start()
        sleep(30)
    }

    nonisolated private static let armed = Mutex(false)
}
#endif
