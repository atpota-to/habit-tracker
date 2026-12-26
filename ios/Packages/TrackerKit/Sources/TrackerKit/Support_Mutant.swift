import Foundation
public enum Mutant {
    static let names = (ProcessInfo.processInfo.environment["MUTANT"] ?? "").split(separator: "+").map(String.init)
    public static func on(_ one: String) -> Bool { names.contains(one) }
}
