#if canImport(FoundationModels)

/// Whether the on-device model can answer, as a screen reads it (22 §10.2).
/// `ModelGate`, which works this out from the model's availability and the
/// locale, joins this file with the Foundation Models work.
public enum IntelligenceState: Sendable, Equatable {
    case ready, turnedOff, notThisDevice, preparing, languageUnsupported, unknown
}

#endif
