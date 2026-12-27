// Whether the on-device model can be asked anything
// (docs/ios/port/22-foundation-models.md §2.2, §10.2). Everything built on it
// is hidden unless this says `.ready` (§12).

#if canImport(FoundationModels)
import Foundation
import FoundationModels

public enum IntelligenceState: String, Sendable, Equatable, CaseIterable {
    case ready
    /// Apple Intelligence is off in Settings.
    case turnedOff
    case notThisDevice
    /// Its model is still on the way, or was cleared to make room.
    case preparing
    case languageUnsupported
    case unknown
}

public enum ModelGate {
    public static func state(model: SystemLanguageModel = .default, locale: Locale = .current) -> IntelligenceState {
        state(model.availability, supportsLocale: model.supportsLocale(locale))
    }

    /// The same from what the system said.
    public static func state(_ availability: SystemLanguageModel.Availability, supportsLocale: Bool) -> IntelligenceState {
        switch availability {
        case .available:
            return supportsLocale ? .ready : .languageUnsupported
        case .unavailable(let reason):
            switch reason {
            case .appleIntelligenceNotEnabled: return .turnedOff
            case .deviceNotEligible: return .notThisDevice
            case .modelNotReady: return .preparing
            @unknown default: return .unknown
            }
        }
    }
}
#endif
