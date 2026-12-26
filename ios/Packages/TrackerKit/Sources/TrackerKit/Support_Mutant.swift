import Foundation
enum Mutant {
    static let name = ProcessInfo.processInfo.environment["MUTANT"]
    static func on(_ one: String) -> Bool { name == one }
}
