// Where each type's changes were read up to (docs/ios/port/20-healthkit.md
// §5.4, §8.4). One is written only once what came before it is where it
// belongs: an app stopped in between reads those changes again.

import Foundation
import HealthKit
import TrackerKit

@MainActor final class AnchorStore {
    private var table: HealthTable<Data>

    init(_ file: any HealthDeviceFile) { table = HealthTable(file) }

    /// nil for a type that was never read. Throws while the file can't be.
    func anchor(of type: HKSampleType) throws -> HKQueryAnchor? {
        try table.rows()[type.identifier].flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: $0) }
    }

    func set(_ anchor: HKQueryAnchor, of type: HKSampleType) throws {
        let data = try NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true)
        guard try table.rows()[type.identifier] != data else { return }
        try table.change { $0[type.identifier] = data }
    }

    /// A type is watched from now on, whether or not it is ever read: what is
    /// turned on for it has to be turned off again, by a later launch if need be.
    func watch(_ type: HKSampleType) throws {
        guard try table.rows()[type.identifier] == nil else { return }
        try table.change { $0[type.identifier] = Data() }
    }

    /// The identifiers of the types watched.
    func types() throws -> Set<String> { Set(try table.rows().keys) }

    /// A type linked again later starts afresh.
    func keep(only types: Set<String>) throws {
        guard try !self.types().isSubset(of: types) else { return }
        try table.change { $0 = $0.filter { types.contains($0.key) } }
    }

    /// Nothing is linked any more.
    func forget() throws { try table.forget() }
}
