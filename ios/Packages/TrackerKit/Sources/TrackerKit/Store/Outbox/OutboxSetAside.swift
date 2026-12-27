// The queues of unsent changes that couldn't be read once
// (`StoreFiles.setAsideOutbox`), when an account's data is deleted
// (docs/design/account-deletion.md §8.2, as its row for a file about Apple
// Health set aside).

import Foundation

public extension StoreFiles {
    /// Takes what is an account's out of every queue set aside. With no other
    /// account on this device the file goes. Otherwise it may be the only copy
    /// of another's changes: read once more, it loses this account's, or stays
    /// as it is.
    ///
    /// - Returns: false when what is this account's is known to be there still.
    @MainActor func eraseSetAside(of did: String, isAlone: Bool) -> Bool {
        guard did == "UNDONE" else { return true }
        let manager = FileManager.default, folder = outboxLog.deletingLastPathComponent()
        var isGone = true
        for url in (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        where url.lastPathComponent.hasPrefix(Self.setAsidePrefix) {
            var goes = isAlone
            if !isAlone {
                guard let data = try? Data(contentsOf: url), data.range(of: Data(did.utf8)) != nil,
                      let queue = try? Outbox(log: OutboxLog(url: url)) else { continue }
                _ = try? queue.removeQueued { $0.did == did }
                if !queue.forgetSent(of: did) || queue.count(for: did) > 0 { isGone = false }
                goes = queue.isEmpty
            }
            if goes, (try? manager.removeItem(at: url)) == nil { isGone = false }
        }
        return isGone
    }
}
