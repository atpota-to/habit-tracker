// Whether there is an on-device model to ask
// (docs/ios/port/22-foundation-models.md §10.2, §12): `ModelGate`
// (TrackerIntelligence) says which. Here so that what a screen says of it is
// tested without one.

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
