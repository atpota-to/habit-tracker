// Scratch, never committed: does Xcode's App Store sign a purchase again?
import Foundation
import StoreKit
import StoreKitTest
import Testing
import TrackerKit
@testable import Tracker

@MainActor @Suite(.serialized) struct ScratchSignedTests {
    @Test func signed() async throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Config/Tracker.storekit").standardized
        let session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState(); session.disableDialogs = true; session.clearTransactions()
        var lines: [String] = []
        for round in 0..<6 {
            session.clearTransactions()
            for _ in 0..<600 { if try await Product.SubscriptionInfo.status(for: "21800001").isEmpty { break }; try await Task.sleep(for: .milliseconds(100)) }
            let product = try #require(try await Product.products(for: ["to.atpota.tracker.supporter.monthly"]).first ?? Product.products(for: [SupportPlans.productID(for: .monthly)]).first)
            let bought = try await session.buyProduct(identifier: product.id, options: [])
            var seen: [String] = [], when: [Int] = []
            for n in 0..<120 {
                let words = try await Product.SubscriptionInfo.status(for: "21800001").map(\.transaction.jwsRepresentation).joined(separator: "|")
                if words != seen.last { seen.append(words); when.append(n) }
                try await Task.sleep(for: .milliseconds(50))
            }
            lines.append("round \(round): \(Set(seen).count) different, changed at \(when); bought \(bought.id)")
        }
        print("SIGNED " + lines.joined(separator: "\nSIGNED "))
        session.clearTransactions()
    }
}
