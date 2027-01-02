// New group's form for a group of its own (`src/screens/groups/NewAtGroupForm.jsx`,
// `NewGroup.jsx`): an account on the app's group host, with a name, an address
// made from it until that is changed, what it is about, who can join and who
// can see it.
//
// Making it is one call to the host, with no half-made page to come back to: a
// second try after a lost answer finds the address taken.

import Foundation

/// The two New group makes: a group of its own, or a circle on your account.
public enum AtGroupKind: String, CaseIterable, Sendable, Hashable {
    case own, `private`

    public var title: String { self == .own ? AtGroupCopy.kindGroup : AtGroupCopy.kindPrivate }
    public var subtitle: String { self == .own ? AtGroupCopy.kindGroupSub : AtGroupCopy.kindPrivateSub }

    public static let legend = AtGroupCopy.kindAsk
}

public struct NewAtGroupState: Sendable, Hashable {
    /// What is sent to the host.
    public struct Plan: Sendable, Hashable {
        public var address: String
        public var domain: String
        public var name: String
        public var description: String
        public var joinPolicy: AtGroupJoinPolicy
        public var isPublic: Bool

        public var handle: String { "\(address).\(domain)" }

        public init(address: String, domain: String, name: String, description: String = "",
                    joinPolicy: AtGroupJoinPolicy = .approval, isPublic: Bool = true) {
            self.address = address
            self.domain = domain
            self.name = name
            self.description = description
            self.joinPolicy = joinPolicy
            self.isPublic = isPublic
        }
    }

    public enum Field: String, Sendable, Hashable { case name, address }

    public private(set) var name = ""
    public private(set) var address = ""
    public private(set) var description = ""
    public private(set) var joinPolicy = AtGroupJoinPolicy.approval
    /// Anyone may read its name and about.
    public private(set) var isPublic = true
    public private(set) var tried = false
    public private(set) var busy = false
    /// Why the host didn't make it; "" for none, and once anything is edited.
    public private(set) var refusal = ""
    /// The address was typed, so the name leaves it alone.
    private var touched = false
    /// The fields stay open while it is made: what it says then is what was sent.
    private var sent: Plan?
    private var done = false

    public init() {}

    // MARK: The fields

    public mutating func edit(name: String) {
        self.name = name
        if !touched { address = AtGroups.suggestAddress(name) }
        refusal = ""
    }

    public mutating func edit(address: String) {
        self.address = GoalText.jsLowerCase(address)
        touched = true
        refusal = ""
    }

    public mutating func edit(description: String) {
        self.description = description
        refusal = ""
    }

    public mutating func pick(_ policy: AtGroupJoinPolicy) {
        joinPolicy = policy
        refusal = ""
    }

    public mutating func setPublic(_ on: Bool) {
        isPublic = on
        refusal = ""
    }

    private var trimmedName: String { JSText.trim(name) }

    /// Leaving loses something: it asks first.
    public var hasDraft: Bool { !done && !(trimmedName.isEmpty && JSText.trim(description).isEmpty) }

    // MARK: Making it

    public enum Press: Sendable, Hashable {
        case ignored
        /// Marked; the field to go to.
        case fix(Field)
        /// Make it: `landed` hears how it went.
        case create(Plan)
    }

    /// `domain`: `domain(of:)` the host's.
    public mutating func create(domain: String, online: Bool) -> Press {
        guard !busy else { return .ignored }
        if let field = wrongField {
            tried = true
            return .fix(field)
        }
        guard online else { return .ignored }
        busy = true
        done = false
        let plan = Plan(address: JSText.trim(address), domain: domain, name: JSText.utf16Prefix(trimmedName, AtGrp.nameMax),
                        description: JSText.trim(description), joinPolicy: joinPolicy, isPublic: isPublic)
        sent = plan
        return .create(plan)
    }

    public enum Answer: Sendable, Hashable {
        case made(did: String)
        /// The host's refusal in words, and its code.
        case refused(String, code: String?)
        /// Someone else is signed in now: nothing to say.
        case stale
    }

    public enum Landing: Sendable, Hashable {
        case nothing
        /// The toast, and on to its page.
        case made(did: String, handle: String, toast: String)
        /// The foot says why, and the field that has to change, if it is one.
        case refused(Field?)
    }

    public mutating func landed(_ answer: Answer) -> Landing {
        busy = false
        switch answer {
        case .stale:
            return .nothing
        case .made(let did):
            done = true
            return .made(did: did, handle: sent?.handle ?? "", toast: "\(sent?.name ?? "") is made.")
        case .refused(let words, let code):
            refusal = words.isEmpty ? "Couldn’t start the group." : words
            switch code {
            case "HandleTaken", "InvalidHandle": return .refused(.address)
            case "NameNotAllowed": return .refused(.name)
            default: return .refused(nil)
            }
        }
    }

    // MARK: Words

    /// Over both, where there is a choice.
    public static let heading = AtGroupCopy.kindAsk
    /// Before the form, while its host is asked. The web shows the other form
    /// meanwhile, and for good where the host doesn't answer (C-294).
    public static let hostLoading = "Asking the group host"
    public static let hostFailed = ReadFailure(online: "Couldn’t reach the group host.", offline: "Making a group needs a connection.")
    public static let nameLabel = "Name"
    public static let addressLabel = "Address"
    public static let aboutLabel = "About it (optional)"
    public static let joinLegend = "Who can join"
    public static let publicLabel = "Anyone can see its name and about"
    public static let busyLabel = "Making it"
    /// A label under the host's domain is no longer than this.
    public static let addressMax = 63

    public var buttonLabel: String { trimmedName.isEmpty ? "Make the group" : "Make \(trimmedName)" }
    /// Its own name, where the web's asks with the other form's (C-294).
    public var leaveTitle: String { NewChallengeState.leaveTitle(trimmedName) }

    private var nameProblem: String? { trimmedName.isEmpty ? "Give the group a name." : nil }
    private var wrongField: Field? {
        nameProblem != nil ? .name : AtGroups.addressProblem(address) != nil ? .address : nil
    }

    /// The fields' errors, once Make was pressed.
    public var nameError: String? { tried ? nameProblem : nil }
    public var addressError: String? { tried ? AtGroups.addressProblem(address) : nil }

    /// Under Address; nil without a domain to put it under.
    public func addressHint(domain: String) -> String? {
        domain.isEmpty ? nil : "Its handle: \(address.isEmpty ? "name" : address).\(domain)"
    }

    /// Under the checkbox.
    public var publicNote: String {
        isPublic ? "Even people who aren’t in it, in any app." : "Only its members see them."
    }

    /// Where it lives, over what a space doesn't do (`SpaceCopy.notEncrypted`).
    public static func note(host: String?) -> String {
        guard let host, !host.isEmpty else { return "What’s in it is for its members." }
        return "It lives on \(host). What’s in it is for its members."
    }

    /// The line over the button; "" for none.
    public func why(online: Bool) -> String {
        if !online { return "You’re offline. Making a group needs a connection." }
        return refusal.isEmpty ? nameError ?? addressError ?? "" : refusal
    }

    /// The first of the host's domains, without a dot in front; "" for none.
    public static func domain(of domains: [String]) -> String {
        let first = domains.first ?? ""
        return first.utf8.first == UInt8(ascii: ".") ? String(first.unicodeScalars.dropFirst()) : first
    }
}
