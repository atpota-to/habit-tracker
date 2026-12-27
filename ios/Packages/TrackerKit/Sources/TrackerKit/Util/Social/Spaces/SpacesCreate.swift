// Making a private group, step by step (docs/ios/port/06-utils-social.md
// §2.26, §3.8; vectors §5.16; `src/utils/spacesCreate.js`).
//
// A GROUP IS SEVERAL WRITES IN A ROW: the space itself, then each person (you
// first), then its name. Any can fail, so a failure part way leaves a group
// that exists without everyone in it, or without its name. This runs the steps
// that are left and says exactly where it stopped, so New group can word it
// (`SpacesView.halfMadeWords`) and finish the rest later with the same draft.
//
// It writes only what it is handed: no store, no network of its own.

import Foundation

/// What to make.
public struct GroupPlan: Sendable, Hashable {
    /// Your DID.
    public var owner: String?
    public var members: [String]
    public var name: String

    public init(owner: String?, members: [String] = [], name: String) {
        self.owner = owner
        self.members = members
        self.name = name
    }
}

/// The step it stopped at.
public enum GroupStepFailure: String, Sendable, Codable { case space, members, name }

/// Where making a group got to; an earlier one is what to carry on from.
public struct GroupStepsResult: Sendable {
    /// nil only when the space itself wasn't made, or its answer was lost: list
    /// the spaces again to tell (`SpacesView.afterFailedCreate`).
    public var uri: String?
    /// nil: it is all made.
    public var failed: GroupStepFailure?
    /// Who isn't added yet, in order: you first when it stopped there.
    public var pending: [String]
    public var named: Bool
    public var error: (any Error)?

    public init(uri: String? = nil, failed: GroupStepFailure? = nil, pending: [String] = [], named: Bool = false,
                error: (any Error)? = nil) {
        self.uri = uri
        self.failed = failed
        self.pending = pending
        self.named = named
        self.error = error
    }
}

/// The three writes a group is made of.
public protocol GroupStepOps: Sendable {
    /// The new space's URI; nil when the answer had none.
    func createSpace() async throws -> String?
    func putMember(_ uri: String, _ did: String) async throws
    func writeName(_ uri: String) async throws
}

public enum SpacesCreate {
    /// Everyone a new group adds, in order: you, then each person once.
    public static func groupMembersToAdd(owner: String?, members: [String?]) -> [String] {
        var seen: Set<String> = [""]
        return ([owner] + members).compactMap { $0.flatMap { seen.insert($0).inserted ? $0 : nil } }
    }

    /// Runs the steps that are left, stopping at the first that fails.
    public static func runGroupSteps(_ plan: GroupPlan, resume: GroupStepsResult?, ops: some GroupStepOps) async -> GroupStepsResult {
        var out = GroupStepsResult(uri: resume?.uri.flatMap { $0.isEmpty ? nil : $0 },
                                   pending: resume?.pending ?? groupMembersToAdd(owner: plan.owner, members: plan.members),
                                   named: resume?.named ?? false)
        func stopped(_ at: GroupStepFailure, _ error: (any Error)? = nil) -> GroupStepsResult {
            var out = out
            out.failed = at
            out.error = error
            return out
        }

        if out.uri == nil {
            do {
                out.uri = try await ops.createSpace().flatMap { $0.isEmpty ? nil : $0 }
            } catch {
                return stopped(.space, error)
            }
        }
        guard let uri = out.uri else { return stopped(.space) }
        while let next = out.pending.first {
            do {
                try await ops.putMember(uri, next)
            } catch {
                return stopped(.members, error)
            }
            out.pending.removeFirst()
        }
        if !out.named, !JSText.trim(plan.name).isEmpty {
            do {
                try await ops.writeName(uri)
                out.named = true
            } catch {
                return stopped(.name, error)
            }
        }
        return out
    }
}
